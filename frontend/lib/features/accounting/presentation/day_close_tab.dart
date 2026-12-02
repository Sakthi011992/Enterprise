import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../data/accounting_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';
import 'expenses_tab.dart';

/// Width at which the "Close the day" panel sits beside the Z table.
const _splitMinWidth = 900.0;
const _drawerWidth = 380.0;

/// Day close tab: the Z-report table, the expenses of the week, and the
/// "Close the day" panel with the denomination count, the reason for a
/// difference, the manager PIN and Lock day & print (board `Accounting`).
class DayCloseTab extends ConsumerStatefulWidget {
  const DayCloseTab({super.key});

  @override
  ConsumerState<DayCloseTab> createState() => _DayCloseTabState();
}

class _DayCloseTabState extends ConsumerState<DayCloseTab> {
  /// Date being closed (`YYYY-MM-DD`); null is today's business date.
  String? _date;

  final Map<int, TextEditingController> _notes = {
    for (final f in denominationFaces) f: TextEditingController(),
  };
  final _coins = TextEditingController();
  final _note = TextEditingController();
  final _pin = TextEditingController();
  final _nextFloat = TextEditingController();
  String? _chip;
  bool _floatSeeded = false;
  bool _busy = false;
  String? _error;
  // Ledger warnings returned by the lock (for example UNBALANCED_TO_SUSPENSE).
  List<String> _lockWarnings = const [];

  String get _key => _date ?? 'today';

  @override
  void initState() {
    super.initState();
    _restoreCount();
    final cached = ref.read(zPreviewProvider(_date)).valueOrNull;
    if (cached != null) _seedFloat(cached);
  }

  @override
  void dispose() {
    for (final c in _notes.values) {
      c.dispose();
    }
    _coins.dispose();
    _note.dispose();
    _pin.dispose();
    _nextFloat.dispose();
    super.dispose();
  }

  DayCount get _count => DayCount(
        notes: {for (final f in denominationFaces) f: parseNoteCount(_notes[f]!.text)},
        coins: parseCoins(_coins.text),
      );

  void _restoreCount() {
    final saved = ref.read(savedCountProvider(_key));
    for (final f in denominationFaces) {
      final n = saved?.notesOf(f) ?? 0;
      _notes[f]!.text = n == 0 ? '' : '$n';
    }
    final coins = saved?.coins ?? 0;
    _coins.text = coins == 0 ? '' : _plain(coins);
  }

  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _seedFloat(ZPreview p) {
    if (_floatSeeded) return;
    _floatSeeded = true;
    _nextFloat.text = _plain(moneyNum(p.openingFloat));
  }

  Future<void> _pickDate(DateTime today) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: wireToDate(_date) ?? today,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = dateToWire(picked);
      _chip = null;
      _note.clear();
      _pin.clear();
      _error = null;
      _floatSeeded = false;
      _nextFloat.clear();
      _restoreCount();
    });
    final cached = ref.read(zPreviewProvider(_date)).valueOrNull;
    if (cached != null) _seedFloat(cached);
  }

  void _saveCount() {
    ref.read(savedCountProvider(_key).notifier).state = _count;
    showAppToast(context, context.accL10n.acc_dc_count_saved);
  }

  Future<void> _lock(ZPreview p, AccountingBasics basics) async {
    final l = context.accL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.acc_lock_confirm_title(accDayTitle(p.date)),
      message: l.acc_lock_confirm_body,
      confirmLabel: l.acc_lock_confirm_action,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final locked = await ref.read(accountingRepositoryProvider).zLock(ZLockInput(
            date: p.date.isEmpty ? dateToWire(ref.read(accountingClockProvider)()) : p.date,
            denominations: _count.toWire(),
            differenceReason: buildDifferenceReason(_chip, _note.text),
            managerPin: _pin.text.trim(),
            nextOpeningFloat: wire2(parseRupeeInput(_nextFloat.text)),
          ));
      ref.read(savedCountProvider(_key).notifier).state = null;
      ref.invalidate(zPreviewProvider);
      ref.invalidate(expensesProvider);
      if (!mounted) return;
      _pin.clear();
      setState(() => _lockWarnings = locked.warnings);
      showAppToast(context, l.acc_lock_done);
    } catch (e) {
      if (!mounted) return;
      final err = accErrorMessage(l, e);
      setState(() => _error = err);
      _pin.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    ref.listen<AsyncValue<ZPreview>>(zPreviewProvider(_date), (_, next) {
      final p = next.valueOrNull;
      if (p != null) _seedFloat(p);
    });
    final preview = ref.watch(zPreviewProvider(_date));
    final basics = ref.watch(accountingBasicsProvider).valueOrNull ?? const AccountingBasics();
    final today = ref.watch(accountingClockProvider)();
    // Read here: `ref.watch` belongs in build, not in the LayoutBuilder callback.
    final canLock = can(ref, Perm.reportsView, AccessLevel.edit);

    return preview.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: accErrorMessage(l, e),
        onRetry: () => ref.invalidate(zPreviewProvider(_date)),
      ),
      data: (p) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _splitMinWidth;
          final zCard = _zCard(p, today);
          final drawer = _drawer(p, basics, canLock);
          const expenses = ExpensesPanel(embedded: true);
          return SingleChildScrollView(
            padding: EdgeInsets.all(t.spacing.md),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [zCard, SizedBox(height: t.spacing.md), expenses],
                        ),
                      ),
                      SizedBox(width: t.spacing.md),
                      SizedBox(width: _drawerWidth, child: drawer),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      zCard,
                      SizedBox(height: t.spacing.md),
                      drawer,
                      SizedBox(height: t.spacing.md),
                      expenses,
                    ],
                  ),
          );
        },
      ),
    );
  }

  // --- Z table ----------------------------------------------------------------

  /// Counted cash: the drawer count while it is open and being counted,
  /// otherwise what the server holds.
  double? _cashCounted(ZPreview p) {
    if (!p.locked && !_count.isEmpty) return _count.total;
    final c = p.cashRow?.counted;
    return c == null ? null : moneyNum(c);
  }

  Widget _zCard(ZPreview p, DateTime today) {
    final l = context.accL10n;
    final t = context.tokens;
    final cashCounted = _cashCounted(p);
    final cashExpected = p.cashExpected;
    double? totalCounted;
    for (final r in p.rows) {
      final v = r.method == ZMethods.cash ? cashCounted : (r.counted == null ? null : moneyNum(r.counted));
      if (v != null) totalCounted = (totalCounted ?? 0) + v;
    }

    TableRow row(ZRow r) {
      final isCash = r.method == ZMethods.cash;
      final counted = isCash ? cashCounted : (r.counted == null ? null : moneyNum(r.counted));
      final double? diff = isCash
          ? (cashCounted == null ? null : cashDifference(cashCounted, cashExpected))
          : (r.difference == null ? null : moneyNum(r.difference));
      final onCredit = r.method == ZMethods.houseAccount;
      final danger = diff != null && diff != 0;
      return TableRow(
        key: ValueKey('acc-z-row-${r.method}'),
        children: [
          _cell(accMethodLabel(l, r.method)),
          _cell(accWire(r.expected)),
          _cell(counted == null ? '—' : accRupees(counted), key: isCash ? const ValueKey('acc-z-cash-counted') : null),
          _cell(
            onCredit ? l.acc_z_on_credit : (diff == null ? '—' : accRupees(diff)),
            key: isCash ? const ValueKey('acc-z-cash-diff') : null,
            color: danger ? t.color.content.danger : null,
          ),
        ],
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: t.spacing.sm,
            runSpacing: t.spacing.xs,
            children: [
              Text(
                l.acc_z_title(accDayTitle(p.date)),
                key: const ValueKey('acc-z-title'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: t.spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  KeyedSubtree(
                    key: const ValueKey('acc-z-status'),
                    child: StatusBadge(
                      label: p.locked ? l.acc_z_locked : l.acc_z_not_closed,
                      tone: p.locked ? StatusTone.success : StatusTone.warning,
                    ),
                  ),
                  AppButton(
                    key: const ValueKey('acc-z-date'),
                    label: l.acc_dc_change_date,
                    icon: Icons.calendar_today_outlined,
                    variant: AppButtonVariant.ghost,
                    onPressed: () => _pickDate(DateTime(today.year, today.month, today.day)),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          Table(
            key: const ValueKey('acc-z-table'),
            columnWidths: const {
              0: FlexColumnWidth(2.2),
              1: FlexColumnWidth(1.6),
              2: FlexColumnWidth(1.6),
              3: FlexColumnWidth(1.4),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(color: t.color.border.subtle, width: t.borderWidth.hairline),
            ),
            children: [
              TableRow(children: [
                _cell(l.acc_z_col_method, head: true),
                _cell(l.acc_z_col_expected, head: true),
                _cell(l.acc_z_col_counted, head: true),
                _cell(l.acc_z_col_difference, head: true),
              ]),
              for (final r in p.rows) row(r),
              TableRow(
                key: const ValueKey('acc-z-row-total'),
                children: [
                  _cell(l.acc_z_total, bold: true),
                  _cell(accRupees(p.totalExpected), bold: true, key: const ValueKey('acc-z-total-expected')),
                  _cell(totalCounted == null ? '—' : accRupees(totalCounted),
                      bold: true, key: const ValueKey('acc-z-total-counted')),
                  _cell(''),
                ],
              ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Wrap(
            spacing: t.spacing.lg,
            runSpacing: t.spacing.xs,
            children: [
              _muted(l.acc_z_voids(accWire(p.voids.amount), p.voids.count), 'acc-z-voids'),
              _muted(l.acc_z_discounts(accWire(p.discounts.amount), p.discounts.count), 'acc-z-discounts'),
              _muted(l.acc_z_comps(accWire(p.comps.amount), p.comps.count), 'acc-z-comps'),
              _muted(l.acc_z_refunds(accWire(p.refunds.amount), p.refunds.count), 'acc-z-refunds'),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Wrap(
            spacing: t.spacing.lg,
            runSpacing: t.spacing.xs,
            children: [
              _muted(l.acc_z_paid_ins(accWire(p.paidIns)), 'acc-z-paid-ins'),
              _muted(l.acc_z_paid_outs(accWire(p.paidOuts)), 'acc-z-paid-outs'),
              _muted(l.acc_z_drawer_expenses(accWire(p.drawerExpenses)), 'acc-z-drawer-expenses'),
            ],
          ),
          for (final w in p.warnings) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: w, tone: StatusTone.warning),
          ],
        ],
      ),
    );
  }

  Widget _muted(String text, String key) => Text(
        text,
        key: ValueKey(key),
        style: TextStyle(color: context.tokens.color.content.secondary, fontSize: 13),
      );

  Widget _cell(String text, {bool head = false, bool bold = false, Color? color, Key? key}) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.sm, horizontal: t.spacing.xs),
      child: Text(
        text,
        key: key,
        style: TextStyle(
          fontSize: head ? 12 : 14,
          fontWeight: (head || bold) ? FontWeight.w600 : FontWeight.w400,
          color: color ?? (head ? t.color.content.secondary : t.color.content.primary),
        ),
      ),
    );
  }

  // --- Close the day panel --------------------------------------------------------

  Widget _drawer(ZPreview p, AccountingBasics basics, bool canLock) {
    final l = context.accL10n;
    final t = context.tokens;

    if (p.locked) {
      final cash = p.cashRow;
      return AppCard(
        key: const ValueKey('acc-close-panel'),
        title: l.acc_dc_locked_title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InlineAlert(
              key: const ValueKey('acc-dc-locked-note'),
              message: l.acc_dc_locked_body,
              tone: StatusTone.info,
            ),
            SizedBox(height: t.spacing.md),
            AccKeyValue(
              label: l.acc_dc_counted,
              value: accWire(cash?.counted),
              strong: true,
              valueKey: const ValueKey('acc-dc-locked-counted'),
            ),
            AccKeyValue(label: l.acc_dc_difference, value: accWire(cash?.difference)),
            AccKeyValue(label: l.acc_dc_opening_float, value: accWire(p.openingFloat)),
            for (final w in _lockWarnings) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(
                key: const ValueKey('acc-lock-warning'),
                message: accWarningMessage(l, w),
                tone: StatusTone.warning,
              ),
            ],
          ],
        ),
      );
    }

    final count = _count;
    final diff = cashDifference(count.total, p.cashExpected);
    final needsReason = reasonRequired(diff, basics.cashDifferenceTolerance);
    final block = lockBlock(
      count: count,
      difference: diff,
      tolerance: basics.cashDifferenceTolerance,
      chip: _chip,
      note: _note.text,
      pin: _pin.text,
      pinRequired: basics.lockRequiresPin,
    );
    final canPress = canLock && block == LockBlock.none && !_busy;

    return AppCard(
      key: const ValueKey('acc-close-panel'),
      title: l.acc_dc_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.acc_dc_intro, style: TextStyle(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.md),
          _denominationGrid(count),
          Divider(height: t.spacing.lg),
          AccKeyValue(
            label: l.acc_dc_counted,
            value: accRupees(count.total),
            strong: true,
            valueKey: const ValueKey('acc-dc-counted'),
          ),
          AccKeyValue(
            label: l.acc_dc_difference,
            value: count.isEmpty ? '—' : accRupees(diff),
            valueKey: const ValueKey('acc-dc-difference'),
          ),
          AccKeyValue(
            label: l.acc_dc_opening_float,
            value: l.acc_dc_carried(accWire(p.openingFloat)),
            valueKey: const ValueKey('acc-dc-opening-float'),
          ),
          if (!count.isEmpty && diff != 0) ...[
            SizedBox(height: t.spacing.md),
            Text(
              l.acc_dc_reason_label(accRupees(diff)),
              key: const ValueKey('acc-dc-reason-label'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (!needsReason)
              Text(
                l.acc_dc_reason_optional(accRupees(basics.cashDifferenceTolerance)),
                style: TextStyle(color: t.color.content.secondary, fontSize: 12),
              ),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                for (var i = 0; i < ZReasons.all.length; i++)
                  PosChoiceChip(
                    key: ValueKey('acc-reason-$i'),
                    label: accReasonLabel(l, ZReasons.all[i]),
                    selected: _chip == ZReasons.all[i],
                    minHeight: 44,
                    onTap: () => setState(() => _chip = _chip == ZReasons.all[i] ? null : ZReasons.all[i]),
                  ),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            AppTextField(
              key: const ValueKey('acc-reason-note'),
              label: _chip == ZReasons.other ? l.acc_dc_note_required : l.acc_dc_note_optional,
              controller: _note,
              onChanged: (_) => setState(() {}),
            ),
          ],
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-next-float'),
            label: l.acc_dc_next_float,
            controller: _nextFloat,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          if (basics.lockRequiresPin) ...[
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('acc-pin'),
              label: l.acc_dc_pin,
              hint: l.acc_dc_pin_hint,
              controller: _pin,
              obscure: true,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (_error != null) AccErrorLine(_error),
          if (!canLock) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: l.acc_dc_view_only, tone: StatusTone.info),
          ] else if (block != LockBlock.none && !count.isEmpty) ...[
            SizedBox(height: t.spacing.sm),
            Text(
              switch (block) {
                LockBlock.reasonMissing => l.acc_dc_need_reason,
                LockBlock.noteMissing => l.acc_dc_need_note,
                LockBlock.pinMissing => l.acc_dc_need_pin,
                _ => '',
              },
              key: const ValueKey('acc-dc-block'),
              style: TextStyle(color: t.color.content.secondary, fontSize: 12),
            ),
          ],
          SizedBox(height: t.spacing.md),
          if (canLock)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                AppButton(
                  key: const ValueKey('acc-save-count'),
                  label: l.acc_dc_save_count,
                  onPressed: count.isEmpty || _busy ? null : _saveCount,
                ),
                AppButton(
                  key: const ValueKey('acc-lock'),
                  label: l.acc_dc_lock,
                  variant: AppButtonVariant.primary,
                  loading: _busy,
                  onPressed: canPress ? () => _lock(p, basics) : null,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _denominationGrid(DayCount count) {
    final l = context.accL10n;
    final t = context.tokens;
    final head = TextStyle(color: t.color.content.secondary, fontSize: 13);
    Widget field(String key, String semantic, TextEditingController c, {bool decimal = false}) => Semantics(
          label: semantic,
          textField: true,
          child: TextField(
            key: ValueKey(key),
            controller: c,
            keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: t.spacing.sm + 2, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(t.radius.md)),
            ),
          ),
        );
    Widget line(String label, Widget input, String amount, String amountKey) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(flex: 3, child: Text(label)),
              SizedBox(width: t.spacing.sm),
              Expanded(flex: 4, child: input),
              SizedBox(width: t.spacing.sm),
              Expanded(
                flex: 4,
                child: Text(amount, key: ValueKey(amountKey), textAlign: TextAlign.end),
              ),
            ],
          ),
        );
    return Column(
      children: [
        Row(
          children: [
            Expanded(flex: 3, child: Text(l.acc_dc_col_note, style: head)),
            SizedBox(width: t.spacing.sm),
            Expanded(flex: 4, child: Text(l.acc_dc_col_count, style: head)),
            SizedBox(width: t.spacing.sm),
            Expanded(flex: 4, child: Text(l.acc_dc_col_amount, style: head, textAlign: TextAlign.end)),
          ],
        ),
        for (final f in denominationFaces)
          line(
            formatRupees(f),
            field('acc-den-$f', l.acc_dc_notes_semantic(f), _notes[f]!),
            accRupees(count.amountOf(f)),
            'acc-den-$f-amount',
          ),
        line(
          l.acc_dc_coins,
          field('acc-den-coins', l.acc_dc_coins_semantic, _coins, decimal: true),
          accRupees(count.coins),
          'acc-den-coins-amount',
        ),
      ],
    );
  }
}
