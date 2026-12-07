import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';

/// Accept: how many minutes the kitchen needs. Resolves to the minutes, or null when closed.
Future<int?> showAcceptDialog(BuildContext context, {required int defaultMinutes}) =>
    showDialog<int>(context: context, builder: (_) => _AcceptDialog(defaultMinutes: defaultMinutes));

class _AcceptDialog extends StatefulWidget {
  const _AcceptDialog({required this.defaultMinutes});

  final int defaultMinutes;

  @override
  State<_AcceptDialog> createState() => _AcceptDialogState();
}

class _AcceptDialogState extends State<_AcceptDialog> {
  late final _minutes = TextEditingController(text: '${widget.defaultMinutes}');
  String? _error;

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  void _confirm() {
    final v = wholeIn(_minutes.text, 1, 240);
    if (v == null) {
      setState(() => _error = context.onlL10n.onl_accept_minutes_error);
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 420,
      title: l.onl_accept_title,
      subtitle: l.onl_accept_hint,
      actions: [
        AppButton(
          key: const ValueKey('onl-accept-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('onl-accept-confirm'),
          label: l.onl_accept,
          variant: AppButtonVariant.primary,
          onPressed: _confirm,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (final m in const [10, 15, 20, 25, 30, 40])
                PosChoiceChip(
                  key: ValueKey('onl-accept-chip-$m'),
                  label: l.onl_minutes_short(m),
                  selected: _minutes.text.trim() == '$m',
                  onTap: () => setState(() {
                    _minutes.text = '$m';
                    _error = null;
                  }),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('onl-accept-minutes'),
            label: l.onl_prep_minutes,
            controller: _minutes,
            keyboardType: TextInputType.number,
            errorText: _error,
            onChanged: (_) => setState(() => _error = null),
          ),
        ],
      ),
    );
  }
}

/// Reject or cancel: pick a reason code, add an optional note. Resolves to the pick, or null when closed.
Future<({String code, String? message})?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String keyPrefix = 'onl-reason',
}) =>
    showDialog<({String code, String? message})>(
      context: context,
      builder: (_) => _ReasonDialog(title: title, confirmLabel: confirmLabel, keyPrefix: keyPrefix),
    );

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.confirmLabel, required this.keyPrefix});

  final String title;
  final String confirmLabel;
  final String keyPrefix;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  String? _code;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final p = widget.keyPrefix;
    return PosDialogFrame(
      width: 520,
      title: widget.title,
      subtitle: l.onl_reason_hint,
      actions: [
        AppButton(
          key: ValueKey('$p-cancel'),
          label: l.onl_close,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: ValueKey('$p-confirm'),
          label: widget.confirmLabel,
          variant: AppButtonVariant.danger,
          onPressed: _code == null
              ? null
              : () {
                  final note = _note.text.trim();
                  Navigator.of(context).pop((code: _code!, message: note.isEmpty ? null : note));
                },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (final code in onlineCancelReasons)
                PosChoiceChip(
                  key: ValueKey('$p-$code'),
                  label: onlReasonLabel(l, code),
                  selected: _code == code,
                  onTap: () => setState(() => _code = code),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(key: ValueKey('$p-note'), label: l.onl_reason_note, controller: _note),
        ],
      ),
    );
  }
}

/// Dispatch: our own rider's name and phone. Resolves to the details, or null when closed.
/// With [needsRider] false (platform rider) it only asks to confirm.
Future<({String? name, String? phone})?> showDispatchDialog(BuildContext context, {required bool needsRider}) =>
    showDialog<({String? name, String? phone})>(context: context, builder: (_) => _DispatchDialog(needsRider: needsRider));

class _DispatchDialog extends StatefulWidget {
  const _DispatchDialog({required this.needsRider});

  final bool needsRider;

  @override
  State<_DispatchDialog> createState() => _DispatchDialogState();
}

class _DispatchDialogState extends State<_DispatchDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _checked = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!widget.needsRider) {
      Navigator.of(context).pop((name: null, phone: null));
      return;
    }
    setState(() => _checked = true);
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) return;
    Navigator.of(context).pop((name: _name.text.trim(), phone: _phone.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 440,
      title: l.onl_dispatch_title,
      subtitle: widget.needsRider ? l.onl_dispatch_hint_self : l.onl_dispatch_hint_partner,
      actions: [
        AppButton(
          key: const ValueKey('onl-dispatch-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('onl-dispatch-confirm'),
          label: widget.needsRider ? l.onl_dispatch : l.onl_handed_over,
          variant: AppButtonVariant.primary,
          onPressed: _confirm,
        ),
      ],
      child: widget.needsRider
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  key: const ValueKey('onl-dispatch-name'),
                  label: l.onl_rider_name,
                  controller: _name,
                  errorText: _checked && _name.text.trim().isEmpty ? l.onl_err_rider_required : null,
                  onChanged: (_) => setState(() {}),
                ),
                SizedBox(height: t.spacing.md),
                AppTextField(
                  key: const ValueKey('onl-dispatch-phone'),
                  label: l.onl_rider_phone,
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  errorText: _checked && _phone.text.trim().isEmpty ? l.onl_err_rider_required : null,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Complete an own order: how was the money collected. Resolves to `CASH` or `UPI`, or null when closed.
Future<String?> showTenderDialog(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _TenderDialog());

class _TenderDialog extends StatefulWidget {
  const _TenderDialog();

  @override
  State<_TenderDialog> createState() => _TenderDialogState();
}

class _TenderDialogState extends State<_TenderDialog> {
  String? _tender;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 420,
      title: l.onl_complete_title,
      subtitle: l.onl_complete_hint,
      actions: [
        AppButton(
          key: const ValueKey('onl-tender-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('onl-tender-confirm'),
          label: l.onl_complete,
          variant: AppButtonVariant.primary,
          onPressed: _tender == null ? null : () => Navigator.of(context).pop(_tender),
        ),
      ],
      child: Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        children: [
          PosChoiceChip(
            key: const ValueKey('onl-tender-cash'),
            label: l.onl_tender_cash,
            selected: _tender == 'CASH',
            onTap: () => setState(() => _tender = 'CASH'),
          ),
          PosChoiceChip(
            key: const ValueKey('onl-tender-upi'),
            label: l.onl_tender_upi,
            selected: _tender == 'UPI',
            onTap: () => setState(() => _tender = 'UPI'),
          ),
        ],
      ),
    );
  }
}

/// Map an unmatched line to a product. Resolves to the pick, or null when closed.
Future<({String productId, String? variantId})?> showMapItemDialog(BuildContext context, {required OnlineLine line}) =>
    showDialog<({String productId, String? variantId})>(context: context, builder: (_) => _MapItemDialog(line: line));

class _MapItemDialog extends ConsumerStatefulWidget {
  const _MapItemDialog({required this.line});

  final OnlineLine line;

  @override
  ConsumerState<_MapItemDialog> createState() => _MapItemDialogState();
}

class _MapItemDialogState extends ConsumerState<_MapItemDialog> {
  String _search = '';
  String? _productId;
  String? _variantId;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final products = ref.watch(onlineProductsProvider);
    final all = products.valueOrNull ?? const <OnlineProductRef>[];
    final q = _search.trim().toLowerCase();
    final shown = [for (final p in all) if (q.isEmpty || p.name.toLowerCase().contains(q)) p];
    OnlineProductRef? picked;
    for (final p in all) {
      if (p.id == _productId) picked = p;
    }
    return PosDialogFrame(
      width: 520,
      title: l.onl_map_title,
      subtitle: l.onl_map_hint(widget.line.name),
      actions: [
        AppButton(
          key: const ValueKey('onl-map-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('onl-map-confirm'),
          label: l.onl_map_confirm,
          variant: AppButtonVariant.primary,
          onPressed: _productId == null ? null : () => Navigator.of(context).pop((productId: _productId!, variantId: _variantId)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('onl-map-search'),
            label: l.onl_map_search,
            onChanged: (v) => setState(() => _search = v),
          ),
          SizedBox(height: t.spacing.sm),
          if (products.isLoading && !products.hasValue)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in shown)
                    Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        key: ValueKey('onl-map-product-${p.id}'),
                        dense: true,
                        selected: p.id == _productId,
                        title: Text(p.name),
                        onTap: () => setState(() {
                          _productId = p.id;
                          _variantId = null;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          if (picked != null && picked.variants.isNotEmpty) ...[
            SizedBox(height: t.spacing.sm),
            AppSelect<String>(
              key: const ValueKey('onl-map-variant'),
              label: l.onl_map_variant,
              value: _variantId,
              items: [for (final v in picked.variants) AppSelectItem(v.id, v.name)],
              onChanged: (v) => setState(() => _variantId = v),
            ),
          ],
        ],
      ),
    );
  }
}

/// Simulate a platform order (Mock channels only). Resolves to the input, or null when closed.
Future<SimulateOrderInput?> showSimulateDialog(BuildContext context, {required List<OnlineChannel> channels}) =>
    showDialog<SimulateOrderInput>(context: context, builder: (_) => _SimulateDialog(channels: channels));

class _SimulateDialog extends StatefulWidget {
  const _SimulateDialog({required this.channels});

  final List<OnlineChannel> channels;

  @override
  State<_SimulateDialog> createState() => _SimulateDialogState();
}

class _SimulateDialogState extends State<_SimulateDialog> {
  late String _channelId = widget.channels.first.id;
  bool _unknown = false;
  String _deliveredBy = OnlineDeliveredByKinds.partner;
  final _instructions = TextEditingController();

  @override
  void dispose() {
    _instructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 480,
      title: l.onl_sim_title,
      subtitle: l.onl_sim_hint,
      actions: [
        AppButton(
          key: const ValueKey('onl-sim-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('onl-sim-confirm'),
          label: l.onl_sim_send,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(SimulateOrderInput(
            channelId: _channelId,
            items: _unknown ? const <({String ref, int qty, String? price})>[(ref: 'UNKNOWN-ITEM', qty: 1, price: '150.00')] : null,
            instructions: _instructions.text.trim(),
            deliveredBy: _deliveredBy,
          )),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('onl-sim-channel'),
            label: l.onl_sim_channel,
            value: _channelId,
            items: [for (final c in widget.channels) AppSelectItem(c.id, onlKindLabel(l, c.kind))],
            onChanged: (v) => setState(() => _channelId = v ?? _channelId),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('onl-sim-delivered-by'),
            label: l.onl_sim_delivered_by,
            value: _deliveredBy,
            items: [
              AppSelectItem(OnlineDeliveredByKinds.partner, l.onl_delivered_partner),
              AppSelectItem(OnlineDeliveredByKinds.self, l.onl_delivered_self),
            ],
            onChanged: (v) => setState(() => _deliveredBy = v ?? _deliveredBy),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(key: const ValueKey('onl-sim-instructions'), label: l.onl_sim_instructions, controller: _instructions),
          SizedBox(height: t.spacing.sm),
          CheckboxListTile(
            key: const ValueKey('onl-sim-unknown'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l.onl_sim_unknown_item),
            value: _unknown,
            onChanged: (v) => setState(() => _unknown = v ?? false),
          ),
        ],
      ),
    );
  }
}
