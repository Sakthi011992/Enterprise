import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_dialogs.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';

/// The limits a Super Admin overrides from the drawer (design: "Screen limit").
const _overridableLimits = ['users', 'screens', 'outlets'];

/// Detail of the selected tenant (`PlatformTenantsScreen`): plan, billing cycle, add-ons, feature and limit
/// overrides, beta flags, the read-only support access level, Suspend / Reactivate and "Ask to view as tenant".
class TenantDetailPanel extends ConsumerWidget {
  const TenantDetailPanel({super.key, required this.tenantId});

  final String tenantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.pltL10n;
    final detail = ref.watch(platformTenantDetailProvider(tenantId));
    final data = detail.valueOrNull;
    if (data == null) {
      return AppCard(
        key: const ValueKey('plt-detail'),
        child: detail.hasError
            ? ErrorState(
                message: pltErrorMessage(l, detail.error!),
                onRetry: () => ref.invalidate(platformTenantDetailProvider(tenantId)),
              )
            : const PltLoading(),
      );
    }
    // A new object after every save: the form starts again from what the server holds.
    return _DetailForm(key: ObjectKey(data), detail: data);
  }
}

class _DetailForm extends ConsumerStatefulWidget {
  const _DetailForm({super.key, required this.detail});

  final TenantDetail detail;

  @override
  ConsumerState<_DetailForm> createState() => _DetailFormState();
}

class _DetailFormState extends ConsumerState<_DetailForm> {
  late String _plan;
  late String _cycle;
  String _effective = 'NOW';
  late Set<String> _addons;
  late List<TenantFeatureOverride> _overrides;
  late Map<String, bool?> _flags;
  late bool _beta;
  final Map<String, TextEditingController> _limits = {};
  final _reason = TextEditingController();
  String? _newFeature;
  bool _busy = false;

  TenantDetail get _d => widget.detail;

  @override
  void initState() {
    super.initState();
    _plan = _d.row.planKey;
    _cycle = _d.cycle;
    _addons = {for (final a in _d.addons) a.key};
    _overrides = List<TenantFeatureOverride>.of(_d.featureOverrides);
    _flags = {for (final f in _d.flags) f.flagKey: f.enabled};
    _beta = _d.beta;
    for (final key in _overridableLimits) {
      TenantLimitOverride? existing;
      for (final o in _d.limitOverrides) {
        if (o.key == key) existing = o;
      }
      _limits[key] = TextEditingController(text: existing?.value?.toString() ?? '');
    }
  }

  @override
  void dispose() {
    for (final c in _limits.values) {
      c.dispose();
    }
    _reason.dispose();
    super.dispose();
  }

  bool get _planChanged {
    final original = {for (final a in _d.addons) a.key};
    return _plan != _d.row.planKey ||
        _cycle != _d.cycle ||
        _addons.length != original.length ||
        !_addons.containsAll(original);
  }

  void _refresh() {
    ref.invalidate(platformTenantDetailProvider(_d.id));
    ref.invalidate(platformTenantsProvider);
  }

  Future<void> _run(Future<void> Function() action, String doneMessage) async {
    final l = context.pltL10n;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      showAppToast(context, doneMessage);
      _refresh();
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, pltErrorMessage(l, e));
    }
  }

  Future<void> _applyPlan() => _run(
        () => ref.read(platformTenantsRepositoryProvider).changeSubscription(
              _d.id,
              SubscriptionChange(
                planKey: _plan,
                cycle: _cycle,
                addons: [for (final k in _addons) TenantAddon(key: k)],
                effective: _effective,
              ),
            ),
        context.pltL10n.plt_toast_plan_saved,
      );

  Future<void> _save() async {
    final l = context.pltL10n;
    final limits = <TenantLimitOverride>[];
    for (final o in _d.limitOverrides) {
      if (!_overridableLimits.contains(o.key)) limits.add(o);
    }
    for (final key in _overridableLimits) {
      final text = _limits[key]!.text.trim();
      if (text.isEmpty) continue;
      final n = int.tryParse(text);
      if (n == null || n < 0) {
        showAppToast(context, l.plt_err_limit_number);
        return;
      }
      limits.add(TenantLimitOverride(key: key, value: n));
    }
    final reason = _reason.text.trim();
    if ((_overrides.isNotEmpty || limits.isNotEmpty) && reason.isEmpty) {
      showAppToast(context, l.plt_err_reason);
      return;
    }
    await _run(() async {
      final repo = ref.read(platformTenantsRepositoryProvider);
      await repo.saveOverrides(_d.id, features: _overrides, limits: limits, reason: reason);
      await repo.saveFlags(_d.id, flags: _flags, beta: _beta);
    }, l.plt_toast_overrides_saved);
  }

  Future<void> _suspend() async {
    final l = context.pltL10n;
    final reason = await showPltReasonDialog(
      context,
      title: l.plt_suspend_title(_d.name),
      message: l.plt_suspend_message,
      confirmLabel: l.plt_suspend,
      destructive: true,
    );
    if (reason == null || !mounted) return;
    await _run(() => ref.read(platformTenantsRepositoryProvider).suspend(_d.id, reason), l.plt_toast_suspended);
  }

  Future<void> _reactivate() => _run(
        () => ref.read(platformTenantsRepositoryProvider).reactivate(_d.id),
        context.pltL10n.plt_toast_reactivated,
      );

  Future<void> _askViewAs() async {
    final l = context.pltL10n;
    final reason = await showPltReasonDialog(
      context,
      title: l.plt_view_as_title(_d.name),
      message: l.plt_view_as_message,
      confirmLabel: l.plt_view_as_send,
    );
    if (reason == null || !mounted) return;
    await _run(
      () async {
        await ref.read(platformSupportRepositoryProvider).requestSession(SessionRequest(
              tenantId: _d.id,
              reason: reason,
              scope: const ['LOGS', 'VIEW_AS'],
              minutes: 30,
            ));
      },
      l.plt_toast_view_as_sent,
    );
  }

  String _featureName(PlatformCatalog? catalog, String key) {
    if (catalog != null) {
      for (final f in catalog.features) {
        if (f.key == key) return f.name;
      }
    }
    return key;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final isSuper = ref.watch(platformSessionProvider).isSuperAdmin;
    final catalog = ref.watch(platformCatalogProvider).valueOrNull;
    final row = _d.row;
    final gap = SizedBox(height: t.spacing.md);

    final planItems = <AppSelectItem<String>>[
      if (catalog != null) for (final p in catalog.plans) AppSelectItem(p.key, p.name),
    ];
    if (!planItems.any((i) => i.value == _plan)) planItems.add(AppSelectItem(_plan, row.planName));

    PlanDef? planDef;
    if (catalog != null) {
      for (final p in catalog.plans) {
        if (p.key == _plan) planDef = p;
      }
    }

    final overrideable = <AppSelectItem<String>>[
      if (catalog != null)
        for (final f in catalog.features)
          if (!f.core && !_overrides.any((o) => o.featureKey == f.key)) AppSelectItem(f.key, f.name),
    ];
    if (_newFeature != null && !overrideable.any((i) => i.value == _newFeature)) _newFeature = null;

    return AppCard(
      key: const ValueKey('plt-detail'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(_d.name, key: const ValueKey('plt-detail-name'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: t.color.content.primary)),
              StatusBadge(label: pltStatusLabel(l, row), tone: pltStatusTone(row.status)),
            ],
          ),
          PltMuted(_since(l)),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppSelect<String>(
                  key: const ValueKey('plt-detail-plan'),
                  label: l.plt_detail_plan,
                  value: _plan,
                  items: planItems,
                  onChanged: isSuper ? (v) => setState(() => _plan = v ?? _plan) : (_) {},
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: AppSelect<String>(
                  key: const ValueKey('plt-detail-cycle'),
                  label: l.plt_detail_billing,
                  value: _cycle,
                  items: [
                    AppSelectItem('MONTHLY', l.plt_cycle_monthly),
                    AppSelectItem('YEARLY', l.plt_cycle_yearly),
                  ],
                  onChanged: isSuper ? (v) => setState(() => _cycle = v ?? _cycle) : (_) {},
                ),
              ),
            ],
          ),
          if (_d.renewsOn != null) PltMuted(l.plt_renews_on(pltDate(_d.renewsOn))),
          gap,
          PltHeading(l.plt_addons_heading),
          if (catalog != null)
            for (final a in catalog.addons)
              PltSwitchRow(
                key: ValueKey('plt-addon-${a.key}'),
                label: a.name,
                value: _addons.contains(a.key),
                onChanged: isSuper
                    ? (v) => setState(() {
                          if (v) {
                            _addons.add(a.key);
                          } else {
                            _addons.remove(a.key);
                          }
                        })
                    : null,
              ),
          if (isSuper && _planChanged) ...[
            gap,
            AppSelect<String>(
              key: const ValueKey('plt-detail-effective'),
              label: l.plt_effective,
              value: _effective,
              items: [
                AppSelectItem('NOW', l.plt_effective_now),
                AppSelectItem('RENEWAL', l.plt_effective_renewal),
              ],
              onChanged: (v) => setState(() => _effective = v ?? _effective),
            ),
            SizedBox(height: t.spacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                key: const ValueKey('plt-apply-plan'),
                label: l.plt_apply_plan,
                variant: AppButtonVariant.primary,
                onPressed: _busy ? null : _applyPlan,
              ),
            ),
          ],
          gap,
          PltHeading(l.plt_overrides_heading),
          if (_overrides.isEmpty) PltMuted(l.plt_overrides_none),
          for (var i = 0; i < _overrides.length; i++)
            PltSwitchRow(
              key: ValueKey('plt-override-${_overrides[i].featureKey}'),
              label: _featureName(catalog, _overrides[i].featureKey),
              sublabel: _overrides[i].until == null ? null : l.plt_override_until(pltDate(_overrides[i].until)),
              value: _overrides[i].enabled,
              onChanged: isSuper
                  ? (v) => setState(() => _overrides[i] = _overrides[i].withEnabled(v))
                  : null,
            ),
          if (isSuper && overrideable.isNotEmpty) ...[
            SizedBox(height: t.spacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: AppSelect<String>(
                    key: const ValueKey('plt-new-override'),
                    label: l.plt_add_override,
                    value: _newFeature,
                    items: overrideable,
                    onChanged: (v) => setState(() => _newFeature = v),
                  ),
                ),
                SizedBox(width: t.spacing.sm),
                AppButton(
                  key: const ValueKey('plt-add-override'),
                  label: l.plt_add,
                  onPressed: _newFeature == null
                      ? null
                      : () => setState(() {
                            _overrides.add(TenantFeatureOverride(featureKey: _newFeature!, enabled: true));
                            _newFeature = null;
                          }),
                ),
              ],
            ),
          ],
          gap,
          PltHeading(l.plt_limits_heading),
          SizedBox(height: t.spacing.sm),
          for (final key in _overridableLimits)
            Padding(
              padding: EdgeInsets.only(bottom: t.spacing.sm),
              child: AppTextField(
                key: ValueKey('plt-limit-$key'),
                label: pltLimitLabel(l, key),
                controller: _limits[key],
                keyboardType: TextInputType.number,
                helperText: _planLimitHint(l, planDef, key),
              ),
            ),
          AppTextField(
            key: const ValueKey('plt-overrides-reason'),
            label: l.plt_overrides_reason,
            controller: _reason,
          ),
          gap,
          PltHeading(l.plt_flags_heading),
          PltSwitchRow(
            key: const ValueKey('plt-beta'),
            label: l.plt_beta_tenant,
            value: _beta,
            onChanged: isSuper ? (v) => setState(() => _beta = v) : null,
          ),
          for (final f in _d.flags)
            PltSwitchRow(
              key: ValueKey('plt-flag-${f.flagKey}'),
              label: f.description == null || f.description!.isEmpty ? f.flagKey : '${f.flagKey} · ${f.description}',
              sublabel: _flags[f.flagKey] == null ? l.plt_flag_follows_rollout : null,
              value: _flags[f.flagKey] ?? false,
              onChanged: isSuper ? (v) => setState(() => _flags[f.flagKey] = v) : null,
            ),
          gap,
          Container(
            key: const ValueKey('plt-support-access'),
            padding: EdgeInsets.all(t.spacing.md - 4),
            decoration: BoxDecoration(color: t.color.background.surface, borderRadius: BorderRadius.circular(t.radius.md)),
            child: Text(l.plt_support_access(pltConsentLabel(l, _d.consentLevel))),
          ),
          gap,
          const Divider(height: 1),
          SizedBox(height: t.spacing.md),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 8,
            spacing: 8,
            children: [
              if (isSuper)
                row.status == TenantStatuses.suspended
                    ? AppButton(
                        key: const ValueKey('plt-reactivate'),
                        label: l.plt_reactivate,
                        onPressed: _busy ? null : _reactivate,
                      )
                    : AppButton(
                        key: const ValueKey('plt-suspend'),
                        label: l.plt_suspend,
                        variant: AppButtonVariant.danger,
                        onPressed: _busy ? null : _suspend,
                      ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    key: const ValueKey('plt-view-as'),
                    label: l.plt_ask_view_as,
                    onPressed: _busy ? null : _askViewAs,
                  ),
                  if (isSuper)
                    AppButton(
                      key: const ValueKey('plt-save-overrides'),
                      label: l.plt_save_overrides,
                      variant: AppButtonVariant.primary,
                      loading: _busy,
                      onPressed: _busy ? null : _save,
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _since(AppLocalizations l) {
    final since = _d.since;
    final status = pltStatusLabel(l, _d.row);
    return since == null ? status : l.plt_since(status, pltDate(since));
  }

  String? _planLimitHint(AppLocalizations l, PlanDef? plan, String key) {
    if (plan == null || !plan.limits.containsKey(key)) return null;
    final v = plan.limits[key];
    return v == null ? l.plt_plan_limit_unlimited : l.plt_plan_limit(v);
  }
}
