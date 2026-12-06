import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../data/supply_repository.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

String _plain(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

// --- accept -----------------------------------------------------------------

/// Opens "Accept" for a submitted [indent] (with lines). The supplier may trim
/// each quantity, down to 0. Resolves to the accepted indent.
Future<Indent?> showAcceptDialog(BuildContext context, Indent indent) =>
    showDialog<Indent>(context: context, builder: (_) => _AcceptDialog(indent: indent));

class _AcceptDialog extends ConsumerStatefulWidget {
  const _AcceptDialog({required this.indent});

  final Indent indent;

  @override
  ConsumerState<_AcceptDialog> createState() => _AcceptDialogState();
}

class _AcceptDialogState extends ConsumerState<_AcceptDialog> {
  late final Map<String, TextEditingController> _qty = {
    for (final l in widget.indent.lines) l.id: TextEditingController(text: _plain(l.requestedNum)),
  };
  bool _checked = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _problem(IndentLine line) {
    if (!_checked) return null;
    final l = context.supL10n;
    final q = parseQty(_qty[line.id]!.text);
    if (q == null || q < 0) return l.sup_err_number;
    if (q > line.requestedNum) return l.sup_err_over_requested;
    return null;
  }

  Future<void> _confirm() async {
    final l = context.supL10n;
    setState(() {
      _checked = true;
      _error = null;
    });
    if (widget.indent.lines.any((x) => _problem(x) != null)) return;
    setState(() => _busy = true);
    try {
      final done = await ref.read(supplyRepositoryProvider).accept(widget.indent.id, [
        for (final line in widget.indent.lines)
          (lineId: line.id, qtyApproved: qtyWire(parseQty(_qty[line.id]!.text)!)),
      ]);
      if (mounted) Navigator.of(context).pop(done);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 600,
      title: l.sup_accept_title(widget.indent.number),
      subtitle: l.sup_accept_hint(widget.indent.toOutletName),
      actions: [
        AppButton(
          key: const ValueKey('sup-acc-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('sup-acc-confirm'),
          label: l.sup_accept,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _confirm,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in widget.indent.lines) ...[
            Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              [
                l.sup_requested_qty(supQty(line.requestedNum, line.unit)),
                if (line.onHandFrom != null) l.sup_on_hand_qty(supQtyText(line.onHandFrom, line.unit)),
              ].join(' · '),
              style: TextStyle(color: t.color.content.secondary),
            ),
            SizedBox(height: t.spacing.xs),
            AppTextField(
              key: ValueKey('sup-acc-qty-${line.id}'),
              label: l.sup_approve_qty(supUnitLabel(line.unit)),
              controller: _qty[line.id],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              errorText: _problem(line),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.md),
          ],
          SupErrorLine(_error),
        ],
      ),
    );
  }
}

// --- reject -----------------------------------------------------------------

/// Opens "Reject" with a required reason. Resolves to the rejected indent.
Future<Indent?> showRejectDialog(BuildContext context, Indent indent) =>
    showDialog<Indent>(context: context, builder: (_) => _RejectDialog(indent: indent));

class _RejectDialog extends ConsumerStatefulWidget {
  const _RejectDialog({required this.indent});

  final Indent indent;

  @override
  ConsumerState<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends ConsumerState<_RejectDialog> {
  final _reason = TextEditingController();
  bool _checked = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final l = context.supL10n;
    setState(() {
      _checked = true;
      _error = null;
    });
    if (_reason.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final done = await ref.read(supplyRepositoryProvider).reject(widget.indent.id, _reason.text.trim());
      if (mounted) Navigator.of(context).pop(done);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    return PosDialogFrame(
      title: l.sup_reject_title(widget.indent.number),
      actions: [
        AppButton(
          key: const ValueKey('sup-rej-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('sup-rej-confirm'),
          label: l.sup_reject,
          variant: AppButtonVariant.danger,
          loading: _busy,
          onPressed: _busy ? null : _confirm,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('sup-rej-reason'),
            label: l.sup_reject_reason,
            controller: _reason,
            errorText: _checked && _reason.text.trim().isEmpty ? l.sup_err_reason_required : null,
            onChanged: (_) => setState(() {}),
          ),
          SupErrorLine(_error),
        ],
      ),
    );
  }
}

// --- dispatch ---------------------------------------------------------------

/// Opens "Dispatch" for an accepted [indent] (with lines). Resolves to the
/// dispatched indent.
Future<Indent?> showDispatchDialog(BuildContext context, Indent indent) =>
    showDialog<Indent>(context: context, builder: (_) => _DispatchDialog(indent: indent));

class _DispatchDialog extends ConsumerStatefulWidget {
  const _DispatchDialog({required this.indent});

  final Indent indent;

  @override
  ConsumerState<_DispatchDialog> createState() => _DispatchDialogState();
}

class _DispatchDialogState extends ConsumerState<_DispatchDialog> {
  String? _locationId;
  final _note = TextEditingController();
  late final Map<String, TextEditingController> _qty = {
    for (final l in widget.indent.lines)
      l.id: TextEditingController(text: _plain(l.qtyApproved == null ? l.requestedNum : l.approvedNum)),
  };
  bool _checked = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _effectiveLocation(List<SupLocation> locations) {
    if (_locationId != null && locations.any((x) => x.id == _locationId)) return _locationId;
    return locations.isEmpty ? null : locations.first.id;
  }

  num _limit(IndentLine line) => line.qtyApproved == null ? line.requestedNum : line.approvedNum;

  String? _problem(IndentLine line) {
    if (!_checked) return null;
    final l = context.supL10n;
    final q = parseQty(_qty[line.id]!.text);
    if (q == null || q < 0) return l.sup_err_number;
    if (q > _limit(line)) return l.sup_err_over_approved;
    return null;
  }

  Future<void> _confirm(String? locationId) async {
    final l = context.supL10n;
    setState(() {
      _checked = true;
      _error = null;
    });
    if (locationId == null) {
      setState(() => _error = l.sup_err_pick_location);
      return;
    }
    if (widget.indent.lines.any((x) => _problem(x) != null)) return;
    final lines = [
      for (final line in widget.indent.lines) (lineId: line.id, qty: qtyWire(parseQty(_qty[line.id]!.text)!)),
    ];
    if (lines.every((x) => (num.tryParse(x.qty) ?? 0) == 0)) {
      setState(() => _error = l.sup_err_nothing_to_send);
      return;
    }
    setState(() => _busy = true);
    try {
      final done = await ref.read(supplyRepositoryProvider).dispatch(
            widget.indent.id,
            fromLocationId: locationId,
            lines: lines,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(done);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final locations = ref.watch(supLocationsProvider).valueOrNull ?? const <SupLocation>[];
    final locationId = _effectiveLocation(locations);
    final items = locationId == null
        ? const <SupStockItem>[]
        : ref.watch(supStockItemsProvider(locationId)).valueOrNull ?? const <SupStockItem>[];
    final onHand = {for (final s in items) s.id: s.onHandNum};
    return PosDialogFrame(
      width: 600,
      title: l.sup_dispatch_title(widget.indent.number),
      subtitle: l.sup_dispatch_hint(widget.indent.toOutletName),
      actions: [
        AppButton(
          key: const ValueKey('sup-dsp-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('sup-dsp-confirm'),
          label: l.sup_dispatch,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : () => _confirm(locationId),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('sup-dsp-location'),
            label: l.sup_dispatch_from,
            value: locationId,
            items: [for (final x in locations) AppSelectItem(x.id, x.name)],
            onChanged: (v) => setState(() => _locationId = v),
          ),
          SizedBox(height: t.spacing.md),
          for (final line in widget.indent.lines) ...[
            Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            Builder(builder: (context) {
              final have = onHand[line.stockItemId];
              final q = parseQty(_qty[line.id]!.text) ?? 0;
              final short = have != null && q > have;
              return Text(
                [
                  l.sup_approved_qty(supQty(_limit(line), line.unit)),
                  if (have != null) l.sup_on_hand_qty(supQty(have, line.unit)),
                ].join(' · '),
                key: ValueKey('sup-dsp-onhand-${line.id}'),
                style: TextStyle(color: short ? t.color.content.danger : t.color.content.secondary),
              );
            }),
            SizedBox(height: t.spacing.xs),
            AppTextField(
              key: ValueKey('sup-dsp-qty-${line.id}'),
              label: l.sup_dispatch_qty(supUnitLabel(line.unit)),
              controller: _qty[line.id],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              errorText: _problem(line),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.md),
          ],
          AppTextField(key: const ValueKey('sup-dsp-note'), label: l.sup_note_optional, controller: _note),
          SupErrorLine(_error),
        ],
      ),
    );
  }
}
