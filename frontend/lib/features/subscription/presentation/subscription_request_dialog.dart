import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/subscription_models.dart';
import '../data/subscription_providers.dart';
import '../data/subscription_repository.dart';
import 'subscription_format.dart';

/// Asks the platform for a plan change or an add-on (`POST /subscription/requests`).
/// Resolves to true when the request was sent. With [kind] `ADD_ADDON` and no
/// [addonKey], the dialog offers the add-ons in [addons] that are not active yet.
Future<bool> showSubRequestDialog(
  BuildContext context, {
  required String kind,
  String? planKey,
  String? planName,
  String? addonKey,
  String? cycle,
  List<AddonRow> addons = const [],
}) async {
  final sent = await showDialog<bool>(
    context: context,
    builder: (_) => _RequestDialog(
      kind: kind,
      planKey: planKey,
      planName: planName,
      addonKey: addonKey,
      cycle: cycle,
      addons: [
        for (final a in addons)
          if (!a.active) a,
      ],
    ),
  );
  return sent ?? false;
}

class _RequestDialog extends ConsumerStatefulWidget {
  const _RequestDialog({
    required this.kind,
    required this.addons,
    this.planKey,
    this.planName,
    this.addonKey,
    this.cycle,
  });

  final String kind;
  final String? planKey;
  final String? planName;
  final String? addonKey;
  final String? cycle;
  final List<AddonRow> addons;

  @override
  ConsumerState<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends ConsumerState<_RequestDialog> {
  final _note = TextEditingController();
  late String? _addon = widget.addonKey ?? (widget.addons.isEmpty ? null : widget.addons.first.key);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _needsAddon => widget.kind == PlanRequestKinds.addAddon && widget.addonKey == null;

  Future<void> _send() async {
    final l = context.subL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(subscriptionRepositoryProvider).request(PlanRequestInput(
            kind: widget.kind,
            planKey: widget.planKey,
            addonKey: _addon,
            cycle: widget.cycle,
            note: _note.text,
          ));
      ref.invalidate(subscriptionViewProvider);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = subErrorMessage(l, e);
        });
      }
    }
  }

  String _title(AppLocalizations l) {
    final plan = widget.planName ?? widget.planKey ?? '';
    switch (widget.kind) {
      case PlanRequestKinds.downgrade:
        return l.sub_request_title_downgrade(plan);
      case PlanRequestKinds.addAddon:
        return l.sub_request_title_addon;
      case PlanRequestKinds.removeAddon:
        return l.sub_request_title_remove_addon;
      case PlanRequestKinds.changeCycle:
        return l.sub_request_title_cycle;
      default:
        return widget.planKey == 'enterprise' ? l.sub_request_title_sales : l.sub_request_title_upgrade(plan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    return AlertDialog(
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      title: Text(_title(l)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.kind == PlanRequestKinds.downgrade ? l.sub_request_hint_downgrade : l.sub_request_hint),
            SizedBox(height: t.spacing.md),
            if (_needsAddon) ...[
              if (widget.addons.isEmpty)
                Text(l.sub_request_no_addons)
              else
                AppSelect<String>(
                  key: const ValueKey('sub-request-addon'),
                  label: l.sub_request_addon_label,
                  value: _addon,
                  items: [
                    for (final a in widget.addons)
                      AppSelectItem<String>(a.key, a.price == null ? a.name : '${a.name} · ${subMoney(a.price)}'),
                  ],
                  onChanged: (v) => setState(() => _addon = v),
                ),
              SizedBox(height: t.spacing.md),
            ],
            AppTextField(
              key: const ValueKey('sub-request-note'),
              label: l.sub_request_note_label,
              controller: _note,
            ),
            if (_error != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(key: const ValueKey('sub-request-error'), message: _error!),
            ],
          ],
        ),
      ),
      actions: [
        AppButton(
          key: const ValueKey('sub-request-cancel'),
          label: l.sub_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('sub-request-send'),
          label: l.sub_request_send,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: (_busy || (_needsAddon && _addon == null)) ? null : _send,
        ),
      ],
    );
  }
}
