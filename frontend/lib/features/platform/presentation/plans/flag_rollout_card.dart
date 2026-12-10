import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_dialogs.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';

/// Feature rollout (PlatformPlans design): pick a flag, move it through Internal, Beta, 25 % and All, see the
/// beta error rate against normal and the auto-rollback threshold, and pull the kill switch (reason required).
class FlagRolloutCard extends ConsumerStatefulWidget {
  const FlagRolloutCard({super.key});

  @override
  ConsumerState<FlagRolloutCard> createState() => _FlagRolloutCardState();
}

class _FlagRolloutCardState extends ConsumerState<FlagRolloutCard> {
  String? _key;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    final l = context.pltL10n;
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(platformFlagsProvider);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, done);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, pltErrorMessage(l, e));
    }
  }

  Future<void> _kill(PlatformFlag flag) async {
    final l = context.pltL10n;
    final reason = await showPltReasonDialog(
      context,
      title: l.plt_kill_title(flag.key),
      message: l.plt_kill_message,
      confirmLabel: l.plt_kill_confirm,
      destructive: true,
    );
    if (reason == null || !mounted) return;
    await _run(() => ref.read(platformPlansRepositoryProvider).kill(flag.key, reason), l.plt_toast_killed);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final isSuper = ref.watch(platformSessionProvider).isSuperAdmin;
    final flagsAsync = ref.watch(platformFlagsProvider);
    final flags = flagsAsync.valueOrNull;
    if (flags == null) {
      return AppCard(
        key: const ValueKey('plt-rollout'),
        title: l.plt_rollout_title,
        child: flagsAsync.hasError
            ? ErrorState(message: pltErrorMessage(l, flagsAsync.error!), onRetry: () => ref.invalidate(platformFlagsProvider))
            : const PltLoading(),
      );
    }
    if (flags.isEmpty) {
      return AppCard(key: const ValueKey('plt-rollout'), title: l.plt_rollout_title, child: PltMuted(l.plt_rollout_empty));
    }
    final flag = flags.firstWhere((f) => f.key == _key, orElse: () => flags.first);
    final next = FlagStages.next(flag.stage);
    final over = flag.betaErrorPct != null && flag.betaErrorPct! > flag.errorThresholdPct;
    return AppCard(
      key: const ValueKey('plt-rollout'),
      title: l.plt_rollout_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('plt-flag-select'),
            label: l.plt_flag_label,
            value: flag.key,
            items: [
              for (final f in flags)
                AppSelectItem(f.key, f.description == null || f.description!.isEmpty ? f.key : '${f.key} · ${f.description}'),
            ],
            onChanged: (v) => setState(() => _key = v),
          ),
          SizedBox(height: t.spacing.md),
          Text(l.plt_stage_label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          SizedBox(height: t.spacing.xs),
          Row(
            children: [
              for (final s in FlagStages.picks)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: ChoiceChip(
                      key: ValueKey('plt-stage-$s'),
                      label: Text(pltStageLabel(l, s)),
                      selected: !flag.killed && flag.stage == s,
                      onSelected: (!isSuper || _busy || flag.killed || flag.stage == s)
                          ? null
                          : (_) => _run(() => ref.read(platformPlansRepositoryProvider).setStage(flag.key, s), l.plt_toast_stage(pltStageLabel(l, s))),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          if (flag.killed)
            InlineAlert(
              key: const ValueKey('plt-flag-killed'),
              message: l.plt_flag_killed(flag.killedReason ?? ''),
            )
          else
            Container(
              key: const ValueKey('plt-flag-stats'),
              padding: EdgeInsets.all(t.spacing.md - 4),
              decoration: BoxDecoration(color: t.color.background.surface, borderRadius: BorderRadius.circular(t.radius.md)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.plt_beta_24h, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(l.plt_beta_rates(
                    flag.betaErrorPct == null ? '—' : pltPct(flag.betaErrorPct!),
                    flag.betaNormalPct == null ? '—' : pltPct(flag.betaNormalPct!),
                    pltCount(flag.events24h),
                  )),
                  Text(
                    l.plt_beta_threshold(pltPct(flag.errorThresholdPct)),
                    style: TextStyle(color: over ? t.color.content.danger : null),
                  ),
                ],
              ),
            ),
          SizedBox(height: t.spacing.md),
          if (isSuper)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (flag.killed)
                  AppButton(
                    key: const ValueKey('plt-unkill'),
                    label: l.plt_unkill,
                    onPressed: _busy ? null : () => _run(() => ref.read(platformPlansRepositoryProvider).unkill(flag.key), l.plt_toast_unkilled),
                  )
                else
                  AppButton(
                    key: const ValueKey('plt-kill'),
                    label: l.plt_kill_switch,
                    variant: AppButtonVariant.danger,
                    onPressed: _busy ? null : () => _kill(flag),
                  ),
                if (!flag.killed && next != null)
                  AppButton(
                    key: const ValueKey('plt-next-stage'),
                    label: l.plt_move_to(pltStageLabel(l, next)),
                    variant: AppButtonVariant.primary,
                    onPressed: _busy
                        ? null
                        : () => _run(() => ref.read(platformPlansRepositoryProvider).setStage(flag.key, next), l.plt_toast_stage(pltStageLabel(l, next))),
                  ),
              ],
            ),
          SizedBox(height: t.spacing.sm),
          PltMuted(l.plt_kill_note),
        ],
      ),
    );
  }
}
