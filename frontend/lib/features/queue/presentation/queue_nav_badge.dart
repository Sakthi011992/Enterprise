import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/queue_providers.dart';
import 'queue_l10n.dart';

/// Count of parties still in the queue, shown on the "Walk-in queue" nav
/// entry. Hidden at zero. Keeps the queue data live while the shell is open.
class QueueNavBadge extends ConsumerWidget {
  const QueueNavBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(queueLiveProvider);
    final count = ref.watch(queueActiveCountProvider);
    if (count <= 0) return const SizedBox.shrink();
    final t = context.tokens;
    final ext = context.ext;
    return Semantics(
      label: context.queueL10n.queue_nav_badge_label(count),
      child: Container(
        key: const ValueKey('queue-nav-badge'),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.sm - 2, vertical: 1),
        decoration: BoxDecoration(
          color: ext.neutralSubtle,
          borderRadius: BorderRadius.circular(t.radius.pill),
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: ext.onNeutralSubtle,
          ),
        ),
      ),
    );
  }
}
