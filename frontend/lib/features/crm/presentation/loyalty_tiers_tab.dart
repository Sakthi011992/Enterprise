import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/crm_models.dart';
import '../data/crm_providers.dart';
import '../data/crm_repository.dart';
import '../domain/crm_rules.dart';
import 'crm_l10n.dart';
import 'crm_widgets.dart';

/// The Loyalty tiers tab: earn and redeem rules plus the tier ladder
/// (`CrmConfigValue`, PLAN 2.2). Editing needs EDIT on `crm.loyalty`.
class LoyaltyTiersTab extends ConsumerStatefulWidget {
  const LoyaltyTiersTab({super.key});

  @override
  ConsumerState<LoyaltyTiersTab> createState() => _LoyaltyTiersTabState();
}

class _TierRow {
  _TierRow(CrmLoyaltyTier t)
      : key = t.key,
        name = TextEditingController(text: t.name),
        spend = TextEditingController(text: _plain(t.minLifetimeSpend)),
        multiplier = TextEditingController(text: _plain(t.multiplier));

  final String key;
  final TextEditingController name;
  final TextEditingController spend;
  final TextEditingController multiplier;

  void dispose() {
    name.dispose();
    spend.dispose();
    multiplier.dispose();
  }
}

String _plain(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

class _LoyaltyTiersTabState extends ConsumerState<LoyaltyTiersTab> {
  CrmConfig? _draftFor;
  bool _enabled = true;
  bool _liquor = false;
  final _earn = TextEditingController();
  final _pointValue = TextEditingController();
  final _minRedeem = TextEditingController();
  final _maxPercent = TextEditingController();
  final _lapsed = TextEditingController();
  final List<_TierRow> _tiers = [];
  bool _touched = false;
  bool _saving = false;
  String? _serverError;

  @override
  void dispose() {
    for (final c in [_earn, _pointValue, _minRedeem, _maxPercent, _lapsed]) {
      c.dispose();
    }
    for (final t in _tiers) {
      t.dispose();
    }
    super.dispose();
  }

  /// Fills the form from [cfg] the first time, and again after a save.
  void _ensureDraft(CrmConfig cfg) {
    if (identical(_draftFor, cfg)) return;
    _draftFor = cfg;
    _enabled = cfg.enabled;
    _liquor = cfg.earnOnLiquor;
    _earn.text = _plain(cfg.earnPointsPer100);
    _pointValue.text = _plain(cfg.pointValue);
    _minRedeem.text = '${cfg.minRedeemPoints}';
    _maxPercent.text = _plain(cfg.maxRedeemPercent);
    _lapsed.text = '${cfg.lapsedDays}';
    for (final t in _tiers) {
      t.dispose();
    }
    _tiers
      ..clear()
      ..addAll(cfg.tiers.map(_TierRow.new));
  }

  num? _inRange(TextEditingController c, num min, num max) {
    final v = parseNumber(c.text);
    return v == null || v < min || v > max ? null : v;
  }

  int? _wholeAtLeast(TextEditingController c, int min) {
    final v = int.tryParse(c.text.trim());
    return v == null || v < min ? null : v;
  }

  List<CrmLoyaltyTierDraft> _tierDrafts() => [
        for (final t in _tiers)
          CrmLoyaltyTierDraft(
            key: t.key,
            name: t.name.text,
            minLifetimeSpend: parseNumber(t.spend.text) ?? -1,
            multiplier: parseNumber(t.multiplier.text) ?? 0,
          ),
      ];

  bool get _valid =>
      _inRange(_earn, 0, 100) != null &&
      _inRange(_pointValue, 0.01, 10) != null &&
      _wholeAtLeast(_minRedeem, 0) != null &&
      _inRange(_maxPercent, 1, 100) != null &&
      _wholeAtLeast(_lapsed, 1) != null &&
      validateTiers(_tierDrafts()) == null;

  void _changed() => setState(() {
        _touched = true;
        _serverError = null;
      });

  Future<void> _save() async {
    setState(() => _touched = true);
    if (!_valid) return;
    final l = context.crmL10n;
    final cfg = CrmConfig(
      enabled: _enabled,
      earnPointsPer100: _inRange(_earn, 0, 100)!,
      earnOnLiquor: _liquor,
      pointValue: _inRange(_pointValue, 0.01, 10)!,
      minRedeemPoints: _wholeAtLeast(_minRedeem, 0)!,
      maxRedeemPercent: _inRange(_maxPercent, 1, 100)!,
      lapsedDays: _wholeAtLeast(_lapsed, 1)!,
      tiers: [
        for (final t in _tiers)
          CrmLoyaltyTier(
            key: t.key,
            name: t.name.text.trim(),
            minLifetimeSpend: parseNumber(t.spend.text)!,
            multiplier: parseNumber(t.multiplier.text)!,
          ),
      ],
    );
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      await ref.read(crmRepositoryProvider).saveConfig(cfg);
      if (!mounted) return;
      ref.invalidate(crmConfigProvider);
      setState(() => _saving = false);
      showAppToast(context, l.crm_tiers_saved_toast);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _serverError = crmErrorMessage(l, e);
      });
    }
  }

  String? _numError(bool ok) {
    if (!_touched || ok) return null;
    return context.crmL10n.crm_err_field_invalid;
  }

  String? _tierError(TierError? e) {
    if (!_touched || e == null) return null;
    final l = context.crmL10n;
    return switch (e) {
      TierError.empty => l.crm_tiers_err_empty,
      TierError.nameMissing => l.crm_tiers_err_name,
      TierError.firstNotZero => l.crm_tiers_err_first,
      TierError.notAscending => l.crm_tiers_err_ascending,
      TierError.duplicateKey => l.crm_tiers_err_duplicate,
      TierError.multiplierRange => l.crm_tiers_err_multiplier,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.crmLoyalty, AccessLevel.edit);
    final config = ref.watch(crmConfigProvider);
    return config.when(
      loading: () => const DelayedSkeleton(child: SkeletonList()),
      error: (e, _) => ErrorState(
        message: crmErrorMessage(l, e),
        onRetry: () => ref.invalidate(crmConfigProvider),
      ),
      data: (cfg) {
        _ensureDraft(cfg);
        final tierError = _tierError(validateTiers(_tierDrafts()));
        return SingleChildScrollView(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!canEdit) ...[
                InlineAlert(message: l.crm_tiers_view_only, tone: StatusTone.info),
                SizedBox(height: t.spacing.md),
              ],
              AbsorbPointer(
                absorbing: !canEdit,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      title: l.crm_rules_title,
                      child: _rules(context),
                    ),
                    SizedBox(height: t.spacing.md),
                    AppCard(
                      title: l.crm_tiers_title,
                      child: _tiersList(context, tierError),
                    ),
                  ],
                ),
              ),
              if (_serverError != null) ...[
                SizedBox(height: t.spacing.md),
                InlineAlert(message: _serverError!),
              ],
              if (canEdit) ...[
                SizedBox(height: t.spacing.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton(
                    key: const ValueKey('crm-tiers-save'),
                    label: l.crm_save,
                    variant: AppButtonVariant.primary,
                    loading: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _rules(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    Widget field(String key, String label, TextEditingController c, bool ok, {String? helper}) => SizedBox(
          width: 230,
          child: AppTextField(
            key: ValueKey(key),
            label: label,
            controller: c,
            helperText: helper,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorText: _numError(ok),
            onChanged: (_) => _changed(),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CrmCheckRow(
          key: const ValueKey('crm-rule-enabled'),
          label: l.crm_rule_enabled,
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.md,
          runSpacing: t.spacing.md,
          children: [
            field('crm-rule-earn', l.crm_rule_earn, _earn, _inRange(_earn, 0, 100) != null,
                helper: l.crm_rule_earn_hint),
            field('crm-rule-point-value', l.crm_rule_point_value, _pointValue,
                _inRange(_pointValue, 0.01, 10) != null,
                helper: l.crm_rule_point_value_hint),
            field('crm-rule-min-redeem', l.crm_rule_min_redeem, _minRedeem,
                _wholeAtLeast(_minRedeem, 0) != null),
            field('crm-rule-max-percent', l.crm_rule_max_percent, _maxPercent,
                _inRange(_maxPercent, 1, 100) != null,
                helper: l.crm_rule_max_percent_hint),
            field('crm-rule-lapsed', l.crm_rule_lapsed_days, _lapsed, _wholeAtLeast(_lapsed, 1) != null,
                helper: l.crm_rule_lapsed_hint),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        CrmCheckRow(
          key: const ValueKey('crm-rule-liquor'),
          label: l.crm_rule_liquor,
          hint: l.crm_rule_liquor_hint,
          value: _liquor,
          onChanged: (v) => setState(() => _liquor = v),
        ),
      ],
    );
  }

  Widget _tiersList(BuildContext context, String? tierError) {
    final l = context.crmL10n;
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.crm_tiers_hint, style: TextStyle(color: t.color.content.secondary)),
        SizedBox(height: t.spacing.md),
        for (var i = 0; i < _tiers.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: t.spacing.sm),
            child: Wrap(
              spacing: t.spacing.md,
              runSpacing: t.spacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 200,
                  child: AppTextField(
                    key: ValueKey('crm-tier-name-$i'),
                    label: l.crm_tier_name,
                    controller: _tiers[i].name,
                    onChanged: (_) => _changed(),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: AppTextField(
                    key: ValueKey('crm-tier-spend-$i'),
                    label: l.crm_tier_from_spend,
                    controller: _tiers[i].spend,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _changed(),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: AppTextField(
                    key: ValueKey('crm-tier-mult-$i'),
                    label: l.crm_tier_multiplier,
                    controller: _tiers[i].multiplier,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _changed(),
                  ),
                ),
                if (i > 0)
                  AppIconButton(
                    key: ValueKey('crm-tier-remove-$i'),
                    icon: Icons.delete_outline,
                    tooltip: l.crm_tier_remove,
                    onPressed: () => setState(() {
                      _tiers.removeAt(i).dispose();
                      _touched = true;
                    }),
                  ),
              ],
            ),
          ),
        if (tierError != null) InlineAlert(key: const ValueKey('crm-tiers-error'), message: tierError),
        SizedBox(height: t.spacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            key: const ValueKey('crm-tier-add'),
            label: l.crm_tier_add,
            icon: Icons.add,
            onPressed: () => setState(() {
              final key = nextTierKey(_tiers.map((r) => r.key));
              final last = _tiers.isEmpty ? 0 : (parseNumber(_tiers.last.spend.text) ?? 0);
              _tiers.add(_TierRow(CrmLoyaltyTier(
                key: key,
                name: l.crm_tier_new_name,
                minLifetimeSpend: last + 50000,
                multiplier: 1,
              )));
              _touched = true;
            }),
          ),
        ),
      ],
    );
  }
}
