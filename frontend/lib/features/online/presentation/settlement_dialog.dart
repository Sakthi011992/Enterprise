import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';

/// Opens the settlement form for a new settlement, or for [editing] a draft. Resolves to the saved
/// settlement, or null when closed.
Future<OnlineSettlement?> showSettlementDialog(
  BuildContext context, {
  required List<OnlineChannel> channels,
  OnlineSettlement? editing,
}) =>
    showDialog<OnlineSettlement>(context: context, builder: (_) => SettlementDialog(channels: channels, editing: editing));

/// Channel and period, then "Preview orders" (what the platform should pay), then the amounts from
/// the payout statement. The difference shows live and must be 0.00 for a clean settlement.
class SettlementDialog extends ConsumerStatefulWidget {
  const SettlementDialog({super.key, required this.channels, this.editing});

  final List<OnlineChannel> channels;
  final OnlineSettlement? editing;

  @override
  ConsumerState<SettlementDialog> createState() => _SettlementDialogState();
}

class _SettlementDialogState extends ConsumerState<SettlementDialog> {
  late String _channelId;
  late final TextEditingController _from;
  late final TextEditingController _to;
  late final TextEditingController _payoutDate;
  late final TextEditingController _reference;
  late final TextEditingController _commission;
  late final TextEditingController _commissionGst;
  late final TextEditingController _tds;
  late final TextEditingController _other;
  late final TextEditingController _otherNote;
  late final TextEditingController _adjustments;
  late final TextEditingController _payout;
  SettlementPreview? _preview;
  bool _checked = false;
  bool _busy = false;
  String? _error;

  OnlineSettlement? get _edit => widget.editing;

  @override
  void initState() {
    super.initState();
    final s = _edit;
    final now = ref.read(onlineClockProvider)();
    final week = weekOf(now);
    _channelId = s?.channelId ?? widget.channels.first.id;
    _from = TextEditingController(text: s?.periodFrom ?? dayWire(week.from));
    _to = TextEditingController(text: s?.periodTo ?? dayWire(week.to));
    _payoutDate = TextEditingController(text: s?.payoutDate ?? dayWire(now));
    _reference = TextEditingController(text: s?.reference ?? '');
    String amount(String? v) => v == null || paiseOrZero(v) == 0 ? '' : paiseText(paiseOrZero(v));
    _commission = TextEditingController(text: amount(s?.commission));
    _commissionGst = TextEditingController(text: amount(s?.commissionGst));
    _tds = TextEditingController(text: amount(s?.tds));
    _other = TextEditingController(text: amount(s?.otherDeductions));
    _otherNote = TextEditingController(text: s?.otherNote ?? '');
    _adjustments = TextEditingController(text: amount(s?.adjustments));
    _payout = TextEditingController(text: s == null ? '' : paiseText(paiseOrZero(s.payout)));
    if (s != null) _preview = SettlementPreview(ordersCount: s.ordersCount, expected: s.expected);
  }

  @override
  void dispose() {
    for (final c in [_from, _to, _payoutDate, _reference, _commission, _commissionGst, _tds, _other, _otherNote, _adjustments, _payout]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _dateError(TextEditingController c) {
    if (!_checked) return null;
    return parseDay(c.text) == null ? context.onlL10n.onl_st_err_date : null;
  }

  bool get _periodOk {
    final a = parseDay(_from.text);
    final b = parseDay(_to.text);
    return a != null && b != null && !b.isBefore(a);
  }

  /// Live difference in paise, or null while the amounts can't be read.
  int? get _differencePaise {
    final p = _preview;
    if (p == null) return null;
    final fields = [_commission, _commissionGst, _tds, _other, _adjustments];
    if (fields.any((c) => !isAmount(c.text)) || paise(_payout.text) == null) return null;
    return settlementDifferencePaise(
      expected: paiseOrZero(p.expected),
      commission: paiseOrZero(_commission.text),
      commissionGst: paiseOrZero(_commissionGst.text),
      tds: paiseOrZero(_tds.text),
      otherDeductions: paiseOrZero(_other.text),
      adjustments: paiseOrZero(_adjustments.text),
      payout: paiseOrZero(_payout.text),
    );
  }

  void _resetPreview() {
    if (_preview != null && _edit == null) setState(() => _preview = null);
  }

  Future<void> _runPreview() async {
    final l = context.onlL10n;
    setState(() {
      _checked = true;
      _error = null;
    });
    if (!_periodOk) {
      setState(() => _error = l.onl_st_err_period);
      return;
    }
    setState(() => _busy = true);
    try {
      final p = await ref.read(onlineRepositoryProvider).previewSettlement(
            channelId: _channelId,
            periodFrom: _from.text.trim(),
            periodTo: _to.text.trim(),
          );
      if (mounted) setState(() => _preview = p);
    } catch (e) {
      if (mounted) setState(() => _error = onlErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _amountError(TextEditingController c, {bool required = false, bool negativeOk = false}) {
    if (!_checked) return null;
    final text = c.text;
    if (text.trim().isEmpty) return required ? context.onlL10n.onl_set_err_amount : null;
    final p = paise(text);
    if (p == null || (!negativeOk && p < 0)) return context.onlL10n.onl_set_err_amount;
    return null;
  }

  Future<void> _save() async {
    final l = context.onlL10n;
    setState(() {
      _checked = true;
      _error = null;
    });
    final bad = [
      _amountError(_commission),
      _amountError(_commissionGst),
      _amountError(_tds),
      _amountError(_other),
      _amountError(_adjustments, negativeOk: true),
      _amountError(_payout, required: true),
      _dateError(_payoutDate),
    ].any((e) => e != null);
    if (bad || !_periodOk) {
      if (!_periodOk) setState(() => _error = l.onl_st_err_period);
      return;
    }
    String amt(TextEditingController c) => paiseText(paiseOrZero(c.text));
    final input = SettlementInput(
      channelId: _channelId,
      periodFrom: _from.text.trim(),
      periodTo: _to.text.trim(),
      payoutDate: _payoutDate.text.trim(),
      reference: _reference.text.trim(),
      commission: amt(_commission),
      commissionGst: amt(_commissionGst),
      tds: amt(_tds),
      otherDeductions: amt(_other),
      otherNote: _otherNote.text.trim(),
      adjustments: amt(_adjustments),
      payout: amt(_payout),
    );
    setState(() => _busy = true);
    try {
      final repo = ref.read(onlineRepositoryProvider);
      final saved = _edit == null ? await repo.createSettlement(input) : await repo.updateSettlement(_edit!.id, input);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) setState(() => _error = onlErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _amount(String key, String label, TextEditingController c, {bool required = false, bool negativeOk = false, String? helper}) {
    return SizedBox(
      width: 190,
      child: AppTextField(
        key: ValueKey('onl-st-$key'),
        label: label,
        controller: c,
        helperText: helper,
        errorText: _amountError(c, required: required, negativeOk: negativeOk),
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        prefix: const Padding(padding: EdgeInsets.only(left: 12), child: Text('₹')),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final preview = _preview;
    final diff = _differencePaise;
    final clean = diff == 0;

    return PosDialogFrame(
      width: 680,
      title: _edit == null ? l.onl_st_new_title : l.onl_st_edit_title(_edit!.number),
      subtitle: l.onl_st_hint,
      actions: [
        AppButton(
          key: const ValueKey('onl-st-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('onl-st-save'),
          label: l.onl_st_save_draft,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy || preview == null ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            InlineAlert(key: const ValueKey('onl-st-error'), message: _error!),
            SizedBox(height: t.spacing.sm),
          ],
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            children: [
              SizedBox(
                width: 190,
                child: AppSelect<String>(
                  key: const ValueKey('onl-st-channel'),
                  label: l.onl_st_channel,
                  value: _channelId,
                  items: [for (final c in widget.channels) AppSelectItem(c.id, onlKindLabel(l, c.kind))],
                  onChanged: _edit != null
                      ? (_) {}
                      : (v) {
                          setState(() => _channelId = v ?? _channelId);
                          _resetPreview();
                        },
                ),
              ),
              SizedBox(
                width: 190,
                child: AppTextField(
                  key: const ValueKey('onl-st-from'),
                  label: l.onl_st_from,
                  controller: _from,
                  hint: 'yyyy-mm-dd',
                  errorText: _dateError(_from),
                  onChanged: (_) {
                    setState(() {});
                    _resetPreview();
                  },
                ),
              ),
              SizedBox(
                width: 190,
                child: AppTextField(
                  key: const ValueKey('onl-st-to'),
                  label: l.onl_st_to,
                  controller: _to,
                  hint: 'yyyy-mm-dd',
                  errorText: _dateError(_to),
                  onChanged: (_) {
                    setState(() {});
                    _resetPreview();
                  },
                ),
              ),
              SizedBox(
                width: 190,
                child: AppTextField(
                  key: const ValueKey('onl-st-payout-date'),
                  label: l.onl_st_payout_date,
                  controller: _payoutDate,
                  hint: 'yyyy-mm-dd',
                  errorText: _dateError(_payoutDate),
                ),
              ),
              SizedBox(
                width: 190,
                child: AppTextField(key: const ValueKey('onl-st-reference'), label: l.onl_st_reference, controller: _reference, helperText: l.onl_st_reference_hint),
              ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('onl-st-preview'),
              label: l.onl_st_preview,
              icon: Icons.fact_check_outlined,
              loading: _busy && preview == null,
              onPressed: _busy || _edit != null ? null : _runPreview,
            ),
          ),
          if (preview != null) ...[
            SizedBox(height: t.spacing.md),
            Container(
              key: const ValueKey('onl-st-preview-card'),
              padding: EdgeInsets.all(t.spacing.md),
              decoration: BoxDecoration(
                color: context.ext.subtleFill,
                borderRadius: BorderRadius.circular(t.radius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.onl_st_expected(preview.ordersCount, formatWire(preview.expected, alwaysPaise: true)),
                    key: const ValueKey('onl-st-expected'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final o in preview.orders)
                    Padding(
                      padding: EdgeInsets.only(top: t.spacing.xs),
                      child: Row(
                        children: [
                          Expanded(child: Text('${o.displayNumber}${o.completedAt == null ? '' : ' · ${onlClock(o.completedAt!)}'}')),
                          Text(formatWire(o.total, alwaysPaise: true)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            Text(l.onl_st_amounts, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.md,
              runSpacing: t.spacing.md,
              children: [
                _amount('commission', l.onl_st_commission, _commission),
                _amount('commission-gst', l.onl_st_commission_gst, _commissionGst),
                _amount('tds', l.onl_st_tds, _tds),
                _amount('other', l.onl_st_other, _other),
                SizedBox(
                  width: 190,
                  child: AppTextField(key: const ValueKey('onl-st-other-note'), label: l.onl_st_other_note, controller: _otherNote),
                ),
                _amount('adjustments', l.onl_st_adjustments, _adjustments, negativeOk: true, helper: l.onl_st_adjustments_hint),
                _amount('payout', l.onl_st_payout, _payout, required: true),
              ],
            ),
            SizedBox(height: t.spacing.md),
            Row(
              children: [
                Expanded(child: Text(l.onl_st_difference, style: Theme.of(context).textTheme.titleSmall)),
                Text(
                  diff == null ? '–' : paiseText(diff),
                  key: const ValueKey('onl-st-difference'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: clean ? context.ext.statusGreen : t.color.content.danger,
                      ),
                ),
              ],
            ),
            if (diff != null && !clean)
              Padding(
                padding: EdgeInsets.only(top: t.spacing.xs),
                child: Text(l.onl_st_difference_hint, key: const ValueKey('onl-st-difference-hint'), style: TextStyle(color: t.color.content.secondary)),
              ),
          ],
        ],
      ),
    );
  }
}
