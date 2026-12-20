import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/inventory_models.dart';
import '../data/inventory_repository.dart';
import '../data/json_read.dart';
import '../data/offline_count_queue.dart';
import '../data/stock_format.dart';
import '../domain/count_rules.dart';
import 'inventory_messages.dart';
import 'widgets/stock_item_panel.dart' show kPegMl;

/// Stock count: a blind count, one item at a time, with a 64 dp keypad,
/// bottles + pegs for liquor, the item list beside it on wide screens, an
/// outlier check, Save and pause, and Review and finish when online. Every change is stored on the
/// phone first (see [OfflineCountQueue]), so counting works without a network.
class StockCountScreen extends ConsumerStatefulWidget {
  const StockCountScreen({super.key, this.initialCountId});

  /// Opens this count directly, for example from the stock counts tab.
  final String? initialCountId;

  @override
  ConsumerState<StockCountScreen> createState() => _StockCountScreenState();
}

/// Editable state of one count line.
class _Draft {
  _Draft(this.line) : open = TextEditingController();

  final CountLine line;
  final TextEditingController open;
  int bottles = 0;

  /// What the keypad has typed for packs and pegs (pegs are 30 ml).
  String bottlesText = '';
  String pegsText = '';
  bool counted = false;
  String? note;
  bool confirmed = false;

  num get value => parseStockInput(bottles, num.tryParse(open.text.trim()) ?? 0, line.packSize);

  void dispose() => open.dispose();
}

class _StockCountScreenState extends ConsumerState<StockCountScreen> {
  static const _flushDelay = Duration(milliseconds: 800);

  String? _locationId;
  CountView? _count;
  Map<String, _Draft> _drafts = {};
  Set<String> _pending = {};
  bool _loading = false;
  bool _busy = false;
  bool _offline = false;
  String? _error;

  /// Item being counted, and the keypad field: 0 packs, 1 open part or pegs.
  String? _currentId;
  int _field = 0;
  Timer? _flushTimer;

  @override
  void initState() {
    super.initState();
    if (widget.initialCountId != null) _openById(widget.initialCountId!);
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    for (final d in _drafts.values) {
      d.dispose();
    }
    super.dispose();
  }

  // --- loading --------------------------------------------------------------

  Future<void> _openById(String id) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final view = await ref.read(inventoryRepositoryProvider).count(id);
      await _apply(view);
    } catch (e) {
      _fail(e);
    }
  }

  /// Picks the location; continues an open count there, or leaves "Start count".
  Future<void> _pickLocation(String locationId) async {
    setState(() {
      _locationId = locationId;
      _count = null;
      _error = null;
      _loading = true;
    });
    try {
      final open = await ref
          .read(inventoryRepositoryProvider)
          .counts(status: CountStatus.open, locationId: locationId);
      if (open.isNotEmpty) {
        final view = await ref.read(inventoryRepositoryProvider).count(open.first.id);
        await _apply(view);
      } else {
        if (mounted) setState(() => _loading = false);
      }
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _start() async {
    final locationId = _locationId;
    if (locationId == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final view = await ref.read(inventoryRepositoryProvider).startCount(locationId);
      await _apply(view);
    } on ApiError catch (e) {
      final existing = e.stringDetail('countId');
      if (e.code == 'COUNT_ALREADY_OPEN' && existing != null) {
        await _openById(existing);
      } else {
        _fail(e);
      }
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Loads a view and merges the phone's saved lines over the server values.
  Future<void> _apply(CountView view) async {
    final queue = await ref.read(offlineCountQueueProvider.future);
    final pendingLines = {for (final p in queue.linesFor(view.id)) p.stockItemId: p};
    for (final d in _drafts.values) {
      d.dispose();
    }
    final drafts = <String, _Draft>{};
    for (final line in view.lines) {
      final d = _Draft(line);
      final pending = pendingLines[line.stockItemId];
      final qtyText = pending != null ? pending.countedQty : line.countedQty;
      if (qtyText != null) {
        final v = num.tryParse(qtyText) ?? 0;
        if (line.packSize > 1) {
          final packs = (v / line.packSize).floor();
          d.bottles = packs;
          d.bottlesText = '$packs';
          d.open.text = _text(v - packs * line.packSize);
          d.pegsText = '${((v - packs * line.packSize) / kPegMl).floor()}';
        } else {
          d.open.text = _text(v);
        }
        d.counted = true;
      }
      d.note = pending?.note ?? line.note;
      d.confirmed = pending?.confirmedOutlier ?? line.confirmedOutlier;
      drafts[line.stockItemId] = d;
    }
    if (!mounted) return;
    setState(() {
      _count = view;
      // Opened by id (a link or "Start count"): show its location in the picker.
      _locationId ??= view.summary.location?.id;
      _drafts = drafts;
      _pending = pendingLines.keys.toSet();
      _loading = false;
      _busy = false;
    });
    _flushSoon(view.id);
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _busy = false;
      _error = inventoryErrorText(e);
      if (ApiError.from(e).isNetwork) _offline = true;
    });
  }

  static String _text(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(3);

  // --- saving ----------------------------------------------------------------

  /// Stores one line on the phone, then sends soon. Nothing waits on the network.
  Future<void> _persist(_Draft d) async {
    final count = _count;
    if (count == null) return;
    final queue = await ref.read(offlineCountQueueProvider.future);
    await queue.save(
      countId: count.id,
      stockItemId: d.line.stockItemId,
      countedQty: d.counted ? wireQty(d.value) : null,
      note: d.note,
      confirmedOutlier: d.confirmed,
    );
    if (!mounted) return;
    setState(() {
      _pending = {for (final p in queue.linesFor(count.id)) p.stockItemId};
    });
    _flushSoon(count.id);
  }

  void _flushSoon(String countId) {
    _flushTimer?.cancel();
    _flushTimer = Timer(_flushDelay, () => _flushNow(countId));
  }

  /// Sends saved lines for this count. Updates the offline state and the
  /// pending set from what is still on the phone.
  Future<CountFlushResult> _flushNow(String countId) async {
    final queue = await ref.read(offlineCountQueueProvider.future);
    final result = await queue.flush(countId: countId);
    if (mounted) {
      setState(() {
        _offline = result.offline;
        _pending = {for (final p in queue.linesFor(countId)) p.stockItemId};
      });
    }
    return result;
  }

  void _edited(_Draft d, {bool valueChanged = true}) {
    setState(() {
      d.counted = true;
      if (valueChanged) d.confirmed = false;
    });
    _persist(d);
  }

  Future<void> _addNote(_Draft d) async {
    final controller = TextEditingController(text: d.note ?? '');
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Note for ${d.line.name}'),
        content: AppTextField(label: 'Note', controller: controller, autofocus: true),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          AppButton(
            label: 'Save note',
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note == null || !mounted) return;
    d.note = note.isEmpty ? null : note;
    setState(() {});
    _persist(d);
  }

  Future<void> _saveAndExit() async {
    final count = _count;
    if (count != null) await _flushNow(count.id);
    if (mounted) context.go('/inventory');
  }

  /// Sends the saved lines, then submits. Submit needs the server.
  Future<void> _submit() async {
    final count = _count;
    if (count == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final flushed = await _flushNow(count.id);
      if (flushed.offline) {
        setState(() => _error = "You're offline. Submit when you reconnect.");
        return;
      }
      if (_pending.isNotEmpty) {
        setState(() => _error =
            'Some counts are still saved on this phone. Keep counting until they sync.');
        return;
      }
      final view = await ref.read(inventoryRepositoryProvider).submitCount(count.id);
      if (!mounted) return;
      setState(() {
        _count = view;
        _offline = false;
      });
      showAppToast(context, 'Count submitted. A manager can post it.');
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _post() async {
    final count = _count;
    if (count == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Post this count?',
      message: 'Stock will be adjusted to match what was counted. The difference is '
          'recorded in the variance report.',
      confirmLabel: 'Post count',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final view = await ref.read(inventoryRepositoryProvider).postCount(count.id);
      if (!mounted) return;
      setState(() => _count = view);
      showAppToast(context, 'Count posted');
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final canEdit = can(ref, Perm.stockCount, AccessLevel.edit);
    final canPost = can(ref, Perm.stockCount, AccessLevel.approve);
    final locations = ref.watch(inventoryLocationsProvider).valueOrNull ?? const <LocationView>[];
    final rows = _locationId == null
        ? const <StockItemRow>[]
        : ref
                .watch(stockItemsProvider((locationId: _locationId, status: null, liquor: false)))
                .valueOrNull ??
            const <StockItemRow>[];
    final rowById = {for (final r in rows) r.id: r};
    final pendingCount = ref.watch(offlineCountPendingProvider).valueOrNull ?? 0;
    final count = _count;
    final open = count?.status == CountStatus.open;
    final lines = count?.lines ?? const <CountLine>[];
    final counted = [for (final d in _drafts.values) if (d.counted) d].length;

    final narrow = MediaQuery.sizeOf(context).width < 600;
    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        body: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: 'Stock count',
                breadcrumb: 'Menu & stock',
                actions: [
                  if (count != null && open && canEdit)
                    AppButton(
                      label: narrow ? 'Pause' : 'Save and pause',
                      icon: Icons.pause_circle_outline,
                      onPressed: _busy ? null : _saveAndExit,
                    ),
                  if (count != null && open && canEdit)
                    AppButton(
                      label: narrow ? 'Finish' : 'Review and finish',
                      variant: AppButtonVariant.primary,
                      icon: Icons.cloud_upload_outlined,
                      loading: _busy,
                      onPressed: _offline || _busy ? null : _submit,
                    ),
                  if (count != null && count.status == CountStatus.submitted && canPost)
                    AppButton(
                      label: 'Post count',
                      variant: AppButtonVariant.primary,
                      loading: _busy,
                      onPressed: _busy ? null : _post,
                    ),
                ],
              ),
              SizedBox(height: t.spacing.sm),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: t.spacing.md,
                runSpacing: t.spacing.sm,
                children: [
                  SizedBox(
                    width: 280,
                    child: AppSelect<String>(
                      label: 'Location',
                      value: _locationId,
                      items: [for (final l in locations) AppSelectItem(l.id, l.name)],
                      onChanged: _busy
                          ? (_) {}
                          : (v) {
                              if (v != null) _pickLocation(v);
                            },
                    ),
                  ),
                  if (count != null)
                    Text(
                      'Blind count · $counted of ${lines.length} counted',
                      key: const ValueKey('count-progress-text'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  if (count != null && count.status != CountStatus.open)
                    StatusBadge(label: _statusText(count.status), tone: StatusTone.info),
                ],
              ),
              if (count != null && lines.isNotEmpty) ...[
                SizedBox(height: t.spacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(t.radius.pill),
                  child: LinearProgressIndicator(
                    value: counted / lines.length,
                    minHeight: 6,
                    backgroundColor: context.ext.neutralSubtle,
                  ),
                ),
              ],
              SizedBox(height: t.spacing.sm),
              if (_offline)
                AppBanner(
                  tone: StatusTone.warning,
                  message: pendingCount > 0
                      ? "You're offline. $pendingCount counts are saved on this phone and will sync when you reconnect. Keep counting."
                      : "You're offline. Counts you save will sync when you reconnect. Keep counting.",
                ),
              if (_error != null) ...[
                SizedBox(height: t.spacing.sm),
                InlineAlert(message: _error!),
              ],
              SizedBox(height: t.spacing.sm),
              Expanded(child: _body(context, count, lines, rowById, canEdit && open, locations)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    CountView? count,
    List<CountLine> lines,
    Map<String, StockItemRow> rowById,
    bool editable,
    List<LocationView> locations,
  ) {
    if (_loading) return DelayedSkeleton(child: SkeletonList());
    if (count == null) {
      if (_locationId != null && !_busy) {
        return EmptyState(
          title: 'No count open here',
          message: 'Start a count to check every item at this location against the shelf.',
          icon: Icons.fact_check_outlined,
          actionLabel: 'Start count',
          onAction: _start,
        );
      }
      return const EmptyState(
        title: 'Pick a location',
        message: 'Choose the location you are counting. Your count is saved on this phone as you type.',
        icon: Icons.place_outlined,
      );
    }
    final ordered = [for (final l in lines) if (_drafts[l.stockItemId] != null) _drafts[l.stockItemId]!];
    if (ordered.isEmpty) {
      return const EmptyState(
        title: 'Nothing to count here',
        message: 'This location has no stock items yet.',
        icon: Icons.inventory_2_outlined,
      );
    }
    final current = _drafts[_currentId] ?? ordered.firstWhere((d) => !d.counted, orElse: () => ordered.first);
    final index = ordered.indexOf(current);
    var locationName = '';
    for (final l in locations) {
      if (l.id == _locationId) locationName = l.name;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final t = context.tokens;
        final wide = constraints.maxWidth >= 900;
        final pane = _itemPane(
          context,
          current,
          rowById[current.line.stockItemId],
          editable,
          index,
          ordered,
          locationName,
          showListButton: !wide,
        );
        if (!wide) return pane;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _countList(context, ordered, current, null)),
            SizedBox(width: t.spacing.md),
            SizedBox(width: KeypadTokens.maxWidth + t.spacing.md * 2, child: pane),
          ],
        );
      },
    );
  }

  /// Every line with its state; tap to count it.
  Widget _countList(BuildContext context, List<_Draft> ordered, _Draft current, VoidCallback? afterPick) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: context.pos.cardBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(t.radius.lg),
        child: ListView.separated(
          itemCount: ordered.length,
          separatorBuilder: (_, __) => Divider(height: 1, color: context.pos.cardBorder),
          itemBuilder: (context, i) {
            final d = ordered[i];
            final isCurrent = identical(d, current);
            final line = d.line;
            final String trailing;
            if (_pending.contains(line.stockItemId) && d.counted) {
              trailing = 'Saved offline';
            } else if (d.counted) {
              trailing = _shortQty(d);
            } else {
              trailing = isCurrent ? 'Counting' : '—';
            }
            return Material(
              color: isCurrent ? context.ext.accentSubtle : Colors.transparent,
              child: InkWell(
                key: ValueKey('count-row-${line.stockItemId}'),
                onTap: () {
                  setState(() {
                    _currentId = line.stockItemId;
                    _field = 0;
                  });
                  afterPick?.call();
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: BackOfficeTokens.rowHeight),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                    child: Row(children: [
                      Icon(
                        d.counted
                            ? Icons.check_circle
                            : (isCurrent ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                        size: 20,
                        color: d.counted
                            ? context.ext.onSuccessSubtle
                            : (isCurrent ? context.ext.onAccentSubtle : t.color.content.muted),
                        semanticLabel: d.counted ? 'Counted' : 'Not counted',
                      ),
                      SizedBox(width: t.spacing.sm),
                      Expanded(
                        child: Text(line.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      Text(trailing,
                          style: text.bodyMedium?.copyWith(
                            fontFeatures: kTabularFigures,
                            fontWeight: d.counted ? FontWeight.w600 : null,
                            color: d.counted ? null : t.color.content.secondary,
                          )),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static bool _usesPegs(CountLine l) => l.baseUnit == BaseUnits.ml && l.packSize > 1;

  static String _unitName(String baseUnit) => switch (baseUnit) {
        BaseUnits.g => 'g',
        BaseUnits.ml => 'ml',
        _ => 'pc',
      };

  String _shortQty(_Draft d) {
    final l = d.line;
    if (l.packSize <= 1) return '${_text(d.value)} ${_unitName(l.baseUnit)}';
    final open = num.tryParse(d.open.text.trim()) ?? 0;
    final loose = _usesPegs(l) ? '${(open / kPegMl).floor()} pegs' : '${_text(open)} ${_unitName(l.baseUnit)}';
    if (d.bottles == 0) return loose;
    if (open == 0) return '${d.bottles} ${l.packName}';
    return '${d.bottles} ${l.packName} + $loose';
  }

  /// Text shown for the field the keypad types into.
  String _fieldText(_Draft d, int field) {
    final l = d.line;
    if (l.packSize > 1 && field == 0) return d.bottlesText;
    if (_usesPegs(l)) return d.pegsText;
    return d.open.text;
  }

  void _padKey(_Draft d, String key) {
    final l = d.line;
    final field = l.packSize > 1 ? _field : 1;
    if (field == 0) {
      if (key == '.') return;
      d.bottlesText = applyPadKey(d.bottlesText, key, maxLength: 5);
      d.bottles = int.tryParse(d.bottlesText) ?? 0;
    } else if (_usesPegs(l)) {
      if (key == '.') return;
      d.pegsText = applyPadKey(d.pegsText, key, maxLength: 4);
      d.open.text = _text((num.tryParse(d.pegsText) ?? 0) * kPegMl);
    } else {
      d.open.text = applyPadKey(d.open.text, key);
    }
    _edited(d);
  }

  void _step(List<_Draft> ordered, int index, int delta) {
    final d = ordered[index];
    if (delta > 0 && !d.counted) _edited(d); // An untouched item counts as zero.
    final next = (index + delta).clamp(0, ordered.length - 1);
    setState(() {
      _currentId = ordered[next].line.stockItemId;
      _field = 0;
    });
  }

  Widget _itemPane(
    BuildContext context,
    _Draft d,
    StockItemRow? row,
    bool editable,
    int index,
    List<_Draft> ordered,
    String locationName, {
    required bool showListButton,
  }) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final line = d.line;
    final twoFields = line.packSize > 1;
    final expectedQty = num.tryParse(line.expectedQty ?? '') ?? row?.onHandQty;
    final outlier = d.counted && expectedQty != null && isCountOutlier(expectedQty, d.value);
    final percent = outlier ? countDifferencePercent(expectedQty, d.value) : null;
    final showWarning = outlier && !d.confirmed;
    final secondLabel = _usesPegs(line) ? 'Pegs ($kPegMl ml)' : 'Open (${_unitName(line.baseUnit)})';
    final last = index == ordered.length - 1;

    Widget big(String value, String label, bool active) => Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            value.isEmpty ? '0' : value,
            style: text.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: kTabularFigures,
              color: active ? null : t.color.content.secondary,
            ),
          ),
          Text(label.toUpperCase(), style: text.labelSmall?.copyWith(color: t.color.content.secondary)),
        ]);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: context.pos.cardBorder),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'ITEM ${index + 1} OF ${ordered.length}${locationName.isEmpty ? '' : ' · ${locationName.toUpperCase()}'}',
                    style: text.labelSmall?.copyWith(color: t.color.content.secondary),
                  ),
                  Text(line.name,
                      key: const ValueKey('count-current-name'),
                      style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                ]),
              ),
              if (showListButton)
                AppIconButton(
                  key: const ValueKey('count-all-items'),
                  icon: Icons.format_list_bulleted,
                  tooltip: 'All items',
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: context.pos.card,
                    builder: (sheet) => FractionallySizedBox(
                      heightFactor: 0.8,
                      child: _countList(sheet, ordered, d, () => Navigator.pop(sheet)),
                    ),
                  ),
                ),
              if (editable)
                AppIconButton(
                  key: const ValueKey('count-note'),
                  icon: d.note == null ? Icons.note_add_outlined : Icons.sticky_note_2_outlined,
                  tooltip: d.note == null ? 'Add note' : 'Edit note',
                  onPressed: () => _addNote(d),
                ),
            ]),
            SizedBox(height: t.spacing.md),
            if (twoFields) ...[
              AppSegmentedBar(segments: [
                AppSegment(
                  key: const ValueKey('count-field-packs'),
                  label: '${line.packName[0].toUpperCase()}${line.packName.substring(1)}s',
                  selected: _field == 0,
                  onTap: () => setState(() => _field = 0),
                ),
                AppSegment(
                  key: const ValueKey('count-field-open'),
                  label: secondLabel,
                  selected: _field == 1,
                  onTap: () => setState(() => _field = 1),
                ),
              ]),
              SizedBox(height: t.spacing.md),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                big(_fieldText(d, 0), line.packName, _field == 0),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                  child: Text('+', style: text.headlineMedium?.copyWith(color: t.color.content.secondary)),
                ),
                big(_fieldText(d, 1), _usesPegs(line) ? 'pegs' : _unitName(line.baseUnit), _field == 1),
              ]),
            ] else
              Center(child: big(_fieldText(d, 1), _unitName(line.baseUnit), true)),
            if (d.note != null && d.note!.isNotEmpty) ...[
              SizedBox(height: t.spacing.xs),
              Text('Note: ${d.note}', textAlign: TextAlign.center, style: text.bodySmall),
            ],
            if (showWarning) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(
                tone: StatusTone.warning,
                message: 'This is ${(percent ?? 0).abs().round()}% '
                    '${(percent ?? 0) < 0 ? 'lower' : 'higher'} than the system expects. Count again, or confirm.',
                actionLabel: editable ? 'Count is correct' : null,
                onAction: editable
                    ? () {
                        d.confirmed = true;
                        _edited(d, valueChanged: false);
                      }
                    : null,
              ),
            ],
            SizedBox(height: t.spacing.md),
            Center(child: AppNumberPad(enabled: editable, decimal: !twoFields || !_usesPegs(line) && _field == 1, onKey: (k) => _padKey(d, k))),
            SizedBox(height: t.spacing.md),
            Row(children: [
              Expanded(
                flex: 2,
                child: AppButton(
                  key: const ValueKey('count-back'),
                  label: 'Back',
                  icon: Icons.arrow_back,
                  size: AppControlSize.lg,
                  onPressed: index == 0 ? null : () => _step(ordered, index, -1),
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                flex: 3,
                child: AppButton(
                  key: const ValueKey('count-next'),
                  label: last ? 'Done' : 'Next item',
                  icon: last ? Icons.check : Icons.arrow_forward,
                  variant: AppButtonVariant.primary,
                  size: AppControlSize.lg,
                  onPressed: !editable
                      ? null
                      : () {
                          if (last) {
                            if (!d.counted) _edited(d);
                            showAppToast(context, 'All items counted. Review and finish when ready.');
                          } else {
                            _step(ordered, index, 1);
                          }
                        },
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  static String _statusText(String status) => switch (status) {
        CountStatus.submitted => 'Submitted',
        CountStatus.posted => 'Posted',
        CountStatus.cancelled => 'Cancelled',
        _ => 'Open',
      };
}
