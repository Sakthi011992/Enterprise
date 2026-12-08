import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/entitlements/entitlements_provider.dart';
import '../../../core/ui/ui.dart';
import '../../subscription/presentation/subscription_format.dart';
import '../data/monitoring_models.dart';
import '../data/monitoring_providers.dart';
import '../data/monitoring_repository.dart';
import 'session_approval_dialog.dart';

/// `mm:ss` left until [end] at [now]; `00:00` once it has passed.
String sessionCountdown(DateTime end, DateTime now) {
  final left = end.difference(now);
  final secs = left.isNegative ? 0 : left.inSeconds;
  final m = (secs ~/ 60).toString().padLeft(2, '0');
  final s = (secs % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Shell strip for `support.manage` holders: a banner when support asks for a live
/// session (with Review), and a countdown chip while one runs (with End).
/// Polls the sessions while mounted; hidden for everyone else and when nothing is going on.
class SupportSessionStrip extends ConsumerStatefulWidget {
  const SupportSessionStrip({super.key});

  @override
  ConsumerState<SupportSessionStrip> createState() => _SupportSessionStripState();
}

class _SupportSessionStripState extends ConsumerState<SupportSessionStrip> {
  Timer? _poll;
  Timer? _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _now = ref.read(saasClockProvider)();
    final interval = ref.read(supportPollIntervalProvider);
    if (interval != null) {
      _poll = Timer.periodic(interval, (_) {
        if (mounted) ref.invalidate(supportSessionsProvider);
      });
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _now = ref.read(saasClockProvider)());
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _end(SupportSessionRow s) async {
    final l = context.subL10n;
    try {
      await ref.read(monitoringRepositoryProvider).endSession(s.id);
      ref.invalidate(supportSessionsProvider);
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!can(ref, Perm.supportManage, AccessLevel.view)) return const SizedBox.shrink();
    final canDecide = can(ref, Perm.supportManage, AccessLevel.edit);
    final sessions = ref.watch(supportSessionsProvider).valueOrNull ?? const <SupportSessionRow>[];
    final l = context.subL10n;
    final t = context.tokens;
    final now = ref.watch(supportPollIntervalProvider) == null ? ref.read(saasClockProvider)() : _now;
    SupportSessionRow? requested;
    SupportSessionRow? running;
    for (final s in sessions) {
      if (s.isRequested && requested == null) requested = s;
      if (s.isRunning(now) && running == null) running = s;
    }
    final children = <Widget>[];
    if (requested != null && canDecide) {
      final r = requested;
      children.add(AppBanner(
        key: const ValueKey('sess-banner'),
        message: l.sub_session_banner(r.requestedBy ?? l.sub_session_support),
        actionLabel: l.sub_session_review,
        onAction: () => showSessionApprovalDialog(context, r),
      ));
    }
    if (running != null) {
      final r = running;
      children.add(Padding(
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
        child: Row(
          children: [
            StatusBadge(
              key: const ValueKey('sess-chip'),
              label: l.sub_session_chip(sessionCountdown(r.endsAt!, now)),
              tone: StatusTone.info,
            ),
            SizedBox(width: t.spacing.sm),
            if (canDecide)
              AppButton(
                key: const ValueKey('sess-end'),
                label: l.sub_session_end,
                variant: AppButtonVariant.ghost,
                onPressed: () => _end(r),
              ),
          ],
        ),
      ));
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }
}
