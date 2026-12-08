import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/online_providers.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';

/// Seconds between alarm sounds while an order waits.
const onlineAlarmEverySeconds = 4;

/// A strip on every shell screen while online orders wait to be accepted: how many, how long the
/// oldest has left, an alarm sound (mutable) and a button to the board. Hidden at zero and for
/// anyone without `online.orders`. Keeps the online data live while the shell is open.
class OnlineAlertBanner extends ConsumerStatefulWidget {
  const OnlineAlertBanner({super.key});

  @override
  ConsumerState<OnlineAlertBanner> createState() => _OnlineAlertBannerState();
}

class _OnlineAlertBannerState extends ConsumerState<OnlineAlertBanner> {
  Timer? _ticker;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _ticks++;
      final placed = ref.read(onlinePlacedCountProvider);
      if (placed > 0 && _ticks % onlineAlarmEverySeconds == 0 && !ref.read(onlineMutedProvider)) {
        ref.read(onlineSoundProvider)();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allowed = can(ref, Perm.onlineOrders, AccessLevel.view);
    if (!allowed) return const SizedBox.shrink();
    ref.watch(onlineLiveProvider);
    // A new order rings at once instead of waiting for the next beat.
    ref.listen<int>(onlinePlacedCountProvider, (prev, next) {
      if (next > (prev ?? 0) && !ref.read(onlineMutedProvider)) ref.read(onlineSoundProvider)();
    });
    final alerts = ref.watch(onlineAlertsProvider).valueOrNull;
    final placed = alerts?.placed ?? 0;
    if (alerts == null || placed <= 0) return const SizedBox.shrink();

    final l = context.onlL10n;
    final t = context.tokens;
    final muted = ref.watch(onlineMutedProvider);
    final left = alerts.secondsLeftAt(ref.watch(onlineClockProvider)());
    final urgent = left < countdownDangerSeconds;
    final colors = toneColorsOf(context, urgent ? StatusTone.danger : StatusTone.warning);

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: const ValueKey('onl-banner'),
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
        color: colors.background,
        child: Row(
          children: [
            Icon(Icons.notifications_active_outlined, size: 20, color: colors.foreground),
            SizedBox(width: t.spacing.sm),
            Expanded(
              child: Text(
                l.onl_banner_text(placed, countdownLabel(left)),
                key: const ValueKey('onl-banner-text'),
                style: TextStyle(color: colors.foreground, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const ValueKey('onl-banner-mute'),
              tooltip: muted ? l.onl_unmute : l.onl_mute,
              color: colors.foreground,
              icon: Icon(muted ? Icons.volume_off_outlined : Icons.volume_up_outlined),
              onPressed: () => ref.read(onlineMutedProvider.notifier).state = !muted,
            ),
            TextButton(
              key: const ValueKey('onl-banner-open'),
              style: TextButton.styleFrom(foregroundColor: colors.foreground, textStyle: const TextStyle(fontWeight: FontWeight.w700)),
              onPressed: () => context.go('/online'),
              child: Text(l.onl_banner_open),
            ),
          ],
        ),
      ),
    );
  }
}

/// Count of orders waiting, shown on the "Online orders" nav entry. Hidden at zero.
class OnlineNavBadge extends ConsumerWidget {
  const OnlineNavBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(onlinePlacedCountProvider);
    if (count <= 0) return const SizedBox.shrink();
    final t = context.tokens;
    return Semantics(
      label: context.onlL10n.onl_nav_badge_label(count),
      child: Container(
        key: const ValueKey('onl-nav-badge'),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.sm - 2, vertical: 1),
        decoration: BoxDecoration(color: t.color.background.danger, borderRadius: BorderRadius.circular(t.radius.pill)),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: t.color.content.onAccent),
        ),
      ),
    );
  }
}
