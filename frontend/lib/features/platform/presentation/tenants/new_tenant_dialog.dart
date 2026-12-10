import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';

/// Plans offered when the catalog could not be read.
const _fallbackPlans = [
  ('starter', 'Starter'),
  ('growth', 'Growth'),
  ('pro', 'Pro'),
  ('enterprise', 'Enterprise'),
];

/// Opens the New tenant dialog. Resolves to the created tenant, or null when closed without creating.
Future<NewTenantResult?> showNewTenantDialog(BuildContext context) =>
    showDialog<NewTenantResult>(context: context, builder: (_) => const NewTenantDialog());

/// Name, city, plan, trial or paid, first admin and first outlet (PLAN 2.4 `POST /platform/tenants`). Shows the
/// invite link when the tenant is created.
class NewTenantDialog extends ConsumerStatefulWidget {
  const NewTenantDialog({super.key});

  @override
  ConsumerState<NewTenantDialog> createState() => _NewTenantDialogState();
}

class _NewTenantDialogState extends ConsumerState<NewTenantDialog> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController(text: '33');
  final _gstin = TextEditingController();
  final _trial = TextEditingController(text: '14');
  final _adminName = TextEditingController();
  final _adminUser = TextEditingController();
  final _adminEmail = TextEditingController();
  final _adminPhone = TextEditingController();
  final _outletName = TextEditingController();
  final _outletCode = TextEditingController();
  final _timezone = TextEditingController(text: 'Asia/Kolkata');

  String _plan = 'growth';
  String _cycle = 'MONTHLY';
  bool _submitted = false;
  bool _busy = false;
  String? _error;
  NewTenantResult? _created;

  List<TextEditingController> get _all => [
        _name, _city, _state, _gstin, _trial, _adminName, _adminUser, _adminEmail, _adminPhone, _outletName, _outletCode, _timezone,
      ];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  bool _blank(TextEditingController c) => c.text.trim().isEmpty;

  /// Trial days when the field holds a whole number from 0 to 90, else null.
  int? get _trialDays {
    final n = int.tryParse(_trial.text.trim());
    return (n != null && n >= 0 && n <= 90) ? n : null;
  }

  bool get _valid =>
      !_blank(_name) &&
      !_blank(_city) &&
      !_blank(_state) &&
      !_blank(_adminName) &&
      !_blank(_adminUser) &&
      !_blank(_outletName) &&
      !_blank(_outletCode) &&
      !_blank(_timezone) &&
      _trialDays != null;

  String? _required(TextEditingController c, String message) => _submitted && _blank(c) ? message : null;

  Future<void> _create() async {
    final l = context.pltL10n;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_valid) return;
    setState(() => _busy = true);
    String? optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    try {
      final result = await ref.read(platformTenantsRepositoryProvider).createTenant(NewTenantInput(
            name: _name.text.trim(),
            city: _city.text.trim(),
            stateCode: _state.text.trim(),
            gstin: optional(_gstin),
            planKey: _plan,
            cycle: _cycle,
            trialDays: _trialDays ?? 0,
            adminName: _adminName.text.trim(),
            adminUsername: _adminUser.text.trim(),
            adminEmail: optional(_adminEmail),
            adminPhone: optional(_adminPhone),
            outletName: _outletName.text.trim(),
            outletCode: _outletCode.text.trim(),
            timezone: _timezone.text.trim(),
          ));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _created = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pltErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final created = _created;
    if (created != null) {
      return PltDialog(
        title: l.plt_nt_created_title,
        actions: [
          AppButton(
            key: const ValueKey('plt-nt-done'),
            label: l.plt_close,
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(context).pop(created),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.plt_nt_created_body(_name.text.trim())),
            const SizedBox(height: 12),
            PltMuted(l.plt_nt_invite_label),
            SelectableText(created.inviteUrl, key: const ValueKey('plt-nt-invite')),
            const SizedBox(height: 8),
            PltMuted(l.plt_nt_invite_hint),
          ],
        ),
      );
    }
    final t = context.tokens;
    final catalog = ref.watch(platformCatalogProvider).valueOrNull;
    final options = catalog == null || catalog.plans.isEmpty
        ? [for (final p in _fallbackPlans) AppSelectItem<String>(p.$1, p.$2)]
        : [for (final p in catalog.plans) AppSelectItem<String>(p.key, p.name)];
    if (!options.any((o) => o.value == _plan)) _plan = options.first.value;
    final gap = SizedBox(height: t.spacing.md);
    return PltDialog(
      title: l.plt_nt_title,
      width: 560,
      actions: [
        AppButton(
          key: const ValueKey('plt-nt-cancel'),
          label: l.plt_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('plt-nt-create'),
          label: l.plt_nt_create,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _create,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(key: const ValueKey('plt-nt-name'), label: l.plt_nt_name, controller: _name, errorText: _required(_name, l.plt_err_required), onChanged: (_) => setState(() {})),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: AppTextField(key: const ValueKey('plt-nt-city'), label: l.plt_nt_city, controller: _city, errorText: _required(_city, l.plt_err_required), onChanged: (_) => setState(() {}))),
              SizedBox(width: t.spacing.sm),
              Expanded(child: AppTextField(key: const ValueKey('plt-nt-state'), label: l.plt_nt_state, controller: _state, errorText: _required(_state, l.plt_err_required), onChanged: (_) => setState(() {}))),
            ],
          ),
          gap,
          AppTextField(key: const ValueKey('plt-nt-gstin'), label: l.plt_nt_gstin, controller: _gstin),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppSelect<String>(
                  key: const ValueKey('plt-nt-plan'),
                  label: l.plt_nt_plan,
                  value: _plan,
                  items: options,
                  onChanged: (v) => setState(() => _plan = v ?? _plan),
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: AppSelect<String>(
                  key: const ValueKey('plt-nt-cycle'),
                  label: l.plt_nt_cycle,
                  value: _cycle,
                  items: [
                    AppSelectItem('MONTHLY', l.plt_cycle_monthly),
                    AppSelectItem('YEARLY', l.plt_cycle_yearly),
                  ],
                  onChanged: (v) => setState(() => _cycle = v ?? _cycle),
                ),
              ),
            ],
          ),
          gap,
          AppTextField(
            key: const ValueKey('plt-nt-trial'),
            label: l.plt_nt_trial_days,
            helperText: l.plt_nt_trial_hint,
            controller: _trial,
            keyboardType: TextInputType.number,
            errorText: _submitted && _trialDays == null ? l.plt_err_trial_days : null,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          PltHeading(l.plt_nt_admin_heading),
          SizedBox(height: t.spacing.sm),
          AppTextField(key: const ValueKey('plt-nt-admin-name'), label: l.plt_nt_admin_name, controller: _adminName, errorText: _required(_adminName, l.plt_err_required), onChanged: (_) => setState(() {})),
          gap,
          AppTextField(key: const ValueKey('plt-nt-admin-username'), label: l.plt_nt_admin_username, controller: _adminUser, errorText: _required(_adminUser, l.plt_err_required), onChanged: (_) => setState(() {})),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: AppTextField(key: const ValueKey('plt-nt-admin-email'), label: l.plt_nt_admin_email, controller: _adminEmail, keyboardType: TextInputType.emailAddress)),
              SizedBox(width: t.spacing.sm),
              Expanded(child: AppTextField(key: const ValueKey('plt-nt-admin-phone'), label: l.plt_nt_admin_phone, controller: _adminPhone, keyboardType: TextInputType.phone)),
            ],
          ),
          gap,
          PltHeading(l.plt_nt_outlet_heading),
          SizedBox(height: t.spacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: AppTextField(key: const ValueKey('plt-nt-outlet-name'), label: l.plt_nt_outlet_name, controller: _outletName, errorText: _required(_outletName, l.plt_err_required), onChanged: (_) => setState(() {}))),
              SizedBox(width: t.spacing.sm),
              Expanded(child: AppTextField(key: const ValueKey('plt-nt-outlet-code'), label: l.plt_nt_outlet_code, controller: _outletCode, errorText: _required(_outletCode, l.plt_err_required), onChanged: (_) => setState(() {}))),
            ],
          ),
          gap,
          AppTextField(key: const ValueKey('plt-nt-timezone'), label: l.plt_nt_timezone, controller: _timezone, errorText: _required(_timezone, l.plt_err_required), onChanged: (_) => setState(() {})),
          if (_error != null) ...[
            gap,
            InlineAlert(key: const ValueKey('plt-nt-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}
