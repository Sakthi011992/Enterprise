import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';
import 'flag_rollout_card.dart';

/// `/platform/plans`: the plan x feature/limit matrix with prices, add-ons, Publish with a confirm, version
/// history and the feature rollout card. Only a Super Admin edits; Support reads.
class PlatformPlansScreen extends ConsumerStatefulWidget {
  const PlatformPlansScreen({super.key});

  @override
  ConsumerState<PlatformPlansScreen> createState() => _PlatformPlansScreenState();
}

class _PlatformPlansScreenState extends ConsumerState<PlatformPlansScreen> {
  /// Plans edited since the last publish, by key.
  final Map<String, PlanDef> _edited = {};
  final Map<String, TextEditingController> _fields = {};
  final Map<String, TextEditingController> _addonFields = {};
  final List<TextEditingController> _stale = [];
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _stale) {
      c.dispose();
    }
    for (final c in _fields.values) {
      c.dispose();
    }
    for (final c in _addonFields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _resetEdits() {
    _edited.clear();
    // Not disposed here: the fields still on screen hold them until the next build. The widget disposes
    // the controllers of the map it owns at the end.
    _stale.addAll(_fields.values);
    _fields.clear();
  }

  TextEditingController _field(String id, String initial) =>
      _fields.putIfAbsent(id, () => TextEditingController(text: initial));

  PlanDef _current(PlanDef base) => _edited[base.key] ?? base;

  void _edit(PlanDef base, PlanDef Function(PlanDef) change) {
    setState(() => _edited[base.key] = change(_current(base)));
  }

  Future<void> _publish() async {
    final l = context.pltL10n;
    final names = [for (final p in _edited.values) p.name].join(', ');
    final ok = await showConfirmDialog(
      context,
      title: l.plt_publish_title,
      message: l.plt_publish_message(names),
      confirmLabel: l.plt_publish_confirm,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(platformPlansRepositoryProvider);
      var last = 0;
      for (final p in _edited.values.toList()) {
        await repo.saveDraft(p);
        last = await repo.publish(p.key);
      }
      if (!mounted) return;
      _resetEdits();
      ref.invalidate(platformCatalogProvider);
      setState(() => _busy = false);
      showAppToast(context, l.plt_toast_published(last));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, pltErrorMessage(l, e));
    }
  }

  Future<void> _history(List<PlanDef> plans) async {
    await showDialog<void>(context: context, builder: (_) => _HistoryDialog(plans: plans));
  }

  Future<void> _saveAddon(AddonDef a) async {
    final l = context.pltL10n;
    final m = num.tryParse(_addonFields['${a.key}-m']?.text.trim() ?? '');
    final y = num.tryParse(_addonFields['${a.key}-y']?.text.trim() ?? '');
    if (m == null || y == null || m < 0 || y < 0) {
      showAppToast(context, l.plt_err_price);
      return;
    }
    try {
      await ref.read(platformPlansRepositoryProvider).saveAddon(a.withPrices(m, y));
      ref.invalidate(platformCatalogProvider);
      if (mounted) showAppToast(context, l.plt_toast_addon_saved);
    } catch (e) {
      if (mounted) showAppToast(context, pltErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final isSuper = ref.watch(platformSessionProvider).isSuperAdmin;
    final catalog = ref.watch(platformCatalogProvider);
    final data = catalog.valueOrNull;
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= pltWideBreakpoint;
      final Widget matrix;
      if (data == null) {
        matrix = AppCard(
          child: catalog.hasError
              ? ErrorState(message: pltErrorMessage(l, catalog.error!), onRetry: () => ref.invalidate(platformCatalogProvider))
              : const PltLoading(),
        );
      } else {
        matrix = _matrixCard(l, t, data, isSuper);
      }
      const rollout = FlagRolloutCard();
      return ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            spacing: 8,
            children: [
              Text(l.plt_plans_title, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: t.color.content.primary)),
              Wrap(spacing: 8, runSpacing: 8, children: [
                AppButton(
                  key: const ValueKey('plt-history'),
                  label: l.plt_history,
                  onPressed: data == null ? null : () => _history(data.plans),
                ),
                AppButton(
                  key: const ValueKey('plt-publish'),
                  label: l.plt_publish,
                  variant: AppButtonVariant.primary,
                  loading: _busy,
                  onPressed: (!isSuper || _edited.isEmpty || _busy) ? null : _publish,
                ),
              ]),
            ],
          ),
          SizedBox(height: t.spacing.md),
          if (!isSuper) ...[
            InlineAlert(key: const ValueKey('plt-plans-readonly'), message: l.plt_plans_readonly, tone: StatusTone.info),
            SizedBox(height: t.spacing.md),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: matrix),
                SizedBox(width: t.spacing.md),
                const SizedBox(width: 380, child: rollout),
              ],
            )
          else ...[
            matrix,
            SizedBox(height: t.spacing.md),
            rollout,
          ],
          if (data != null) ...[
            SizedBox(height: t.spacing.md),
            _addonsCard(l, t, data, isSuper),
          ],
        ],
      );
    });
  }

  Widget _matrixCard(AppLocalizations l, ThemeTokens t, PlatformCatalog data, bool isSuper) {
    final plans = data.plans;
    const labelWidth = 220.0;
    const colWidth = 130.0;
    Widget cell(Widget child, {double width = colWidth}) =>
        SizedBox(width: width, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: Center(child: child)));
    Widget labelCell(String text) =>
        SizedBox(width: labelWidth, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: Text(text)));

    Widget priceCell(PlanDef base, bool monthly) {
      final plan = _current(base);
      final value = monthly ? plan.priceMonthly : plan.priceYearly;
      if (base.priceMonthly == null && base.priceYearly == null) return Text(l.plt_custom);
      final id = '${base.key}-${monthly ? 'm' : 'y'}';
      return SizedBox(
        width: 110,
        child: AppTextField(
          key: ValueKey('plt-price-${monthly ? 'monthly' : 'yearly'}-${base.key}'),
          label: '',
          controller: _field(id, value?.toString() ?? ''),
          keyboardType: TextInputType.number,
          onChanged: isSuper
              ? (v) {
                  final n = num.tryParse(v.trim());
                  _edit(base, (p) => monthly ? p.copyWith(priceMonthly: n) : p.copyWith(priceYearly: n));
                }
              : null,
        ),
      );
    }

    Widget modeCell(PlanDef base, FeatureDef f) {
      final mode = _current(base).modeOf(f.key);
      final text = mode == PlanModes.included ? l.plt_mode_included : (mode == PlanModes.addon ? l.plt_mode_addon : l.plt_mode_none);
      final tone = mode == PlanModes.included ? StatusTone.info : (mode == PlanModes.addon ? StatusTone.warning : StatusTone.neutral);
      final badge = StatusBadge(label: text, tone: tone);
      if (!isSuper || f.core) return badge;
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('plt-mode-${base.key}-${f.key}'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => _edit(base, (p) {
            final next = PlanModes.next(p.modeOf(f.key));
            final features = Map<String, String>.of(p.features);
            if (next == PlanModes.none) {
              features.remove(f.key);
            } else {
              features[f.key] = next;
            }
            return p.copyWith(features: features);
          }),
          child: badge,
        ),
      );
    }

    Widget limitCell(PlanDef base, String key) {
      final v = _current(base).limits[key];
      return SizedBox(
        width: 100,
        child: AppTextField(
          key: ValueKey('plt-limit-${base.key}-$key'),
          label: '',
          hint: l.plt_unlimited,
          controller: _field('${base.key}-limit-$key', v?.toString() ?? ''),
          keyboardType: TextInputType.number,
          onChanged: isSuper
              ? (text) {
                  final n = int.tryParse(text.trim());
                  _edit(base, (p) => p.copyWith(limits: {...p.limits, key: n}));
                }
              : null,
        ),
      );
    }

    final rows = <Widget>[
      Row(children: [
        labelCell(l.plt_col_feature_limit),
        for (final p in plans) cell(Text('${p.name} v${p.version}', style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
      const Divider(height: 1),
      Row(children: [labelCell(l.plt_price_month), for (final p in plans) cell(priceCell(p, true))]),
      Row(children: [labelCell(l.plt_price_year), for (final p in plans) cell(priceCell(p, false))]),
      for (final f in data.features)
        Row(children: [labelCell(f.name), for (final p in plans) cell(modeCell(p, f))]),
      for (final key in planLimitKeys)
        Row(children: [labelCell(pltLimitLabel(l, key)), for (final p in plans) cell(limitCell(p, key))]),
    ];
    return AppCard(
      key: const ValueKey('plt-matrix'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: labelWidth + colWidth * plans.length, child: Column(children: rows)),
          ),
          SizedBox(height: t.spacing.sm),
          PltMuted(l.plt_price_note),
        ],
      ),
    );
  }

  Widget _addonsCard(AppLocalizations l, ThemeTokens t, PlatformCatalog data, bool isSuper) {
    return AppCard(
      key: const ValueKey('plt-addons'),
      title: l.plt_addons_card,
      child: Column(
        children: [
          for (final a in data.addons)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(width: 220, child: Text(a.name)),
                  SizedBox(
                    width: 130,
                    child: AppTextField(
                      key: ValueKey('plt-addon-month-${a.key}'),
                      label: '',
                      hint: l.plt_per_month,
                      controller: _addonFields.putIfAbsent('${a.key}-m', () => TextEditingController(text: a.priceMonthly.toString())),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  SizedBox(
                    width: 130,
                    child: AppTextField(
                      key: ValueKey('plt-addon-year-${a.key}'),
                      label: '',
                      hint: l.plt_per_year,
                      controller: _addonFields.putIfAbsent('${a.key}-y', () => TextEditingController(text: a.priceYearly.toString())),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  if (isSuper)
                    AppButton(
                      key: ValueKey('plt-addon-save-${a.key}'),
                      label: l.plt_save,
                      onPressed: () => _saveAddon(a),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HistoryDialog extends ConsumerStatefulWidget {
  const _HistoryDialog({required this.plans});

  final List<PlanDef> plans;

  @override
  ConsumerState<_HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends ConsumerState<_HistoryDialog> {
  late String _key = widget.plans.isEmpty ? '' : widget.plans.first.key;

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    return PltDialog(
      title: l.plt_history_title,
      actions: [
        AppButton(
          key: const ValueKey('plt-history-close'),
          label: l.plt_close,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSelect<String>(
            key: const ValueKey('plt-history-plan'),
            label: l.plt_filter_plan,
            value: _key.isEmpty ? null : _key,
            items: [for (final p in widget.plans) AppSelectItem(p.key, p.name)],
            onChanged: (v) => setState(() => _key = v ?? _key),
          ),
          const SizedBox(height: 12),
          if (_key.isNotEmpty)
            FutureBuilder<List<PlanVersion>>(
              key: ValueKey('plt-history-$_key'),
              future: ref.read(platformPlansRepositoryProvider).versions(_key),
              builder: (context, snap) {
                final versions = snap.data;
                if (versions == null) {
                  return snap.hasError ? Text(pltErrorMessage(l, snap.error!)) : const PltLoading();
                }
                return Column(
                  children: [
                    for (final v in versions)
                      ListTile(
                        dense: true,
                        title: Text(l.plt_version(v.version)),
                        subtitle: Text('${pltDate(v.publishedAt)} · ${pltMoney(v.priceMonthly)} ${l.plt_per_month}'),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
