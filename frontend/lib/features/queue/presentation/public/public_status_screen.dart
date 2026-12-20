import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/public_queue_repository.dart';
import 'public_controllers.dart';
import 'public_widgets.dart';

/// Public status page at `/q/s/:publicToken`: position and ETA while waiting,
/// "Your table is ready" when called, end states when closed. Polls every 5 s.
class QueueStatusScreen extends ConsumerWidget {
  const QueueStatusScreen({super.key, required this.publicToken});

  final String publicToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = publicStatusControllerProvider(publicToken);
    final state = ref.watch(provider);
    final l10n = AppLocalizations.of(context);
    final entry = state.entry;

    if (entry == null) {
      return PublicQueueFrame(
        child: state.notFound
            ? PublicNotice(
                key: const Key('queue-public-not-found'),
                icon: Icons.search_off,
                title: l10n.queuePublicNotFoundTitle,
                body: l10n.queuePublicNotFoundBody,
              )
            : state.loading
                ? const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : PublicNotice(
                    icon: Icons.error_outline,
                    tone: StatusTone.danger,
                    title: state.offline ? l10n.queuePublicErrOffline : l10n.queuePublicErrGeneric,
                    action: AppButton(
                      key: const Key('queue-public-retry'),
                      label: l10n.queuePublicRetry,
                      icon: Icons.refresh,
                      onPressed: () => ref.read(provider.notifier).refresh(),
                    ),
                  ),
      );
    }

    return PublicQueueFrame(
      title: entry.outletName,
      child: _StatusBody(
        entry: entry,
        offline: state.offline,
        leaving: state.leaving,
        error: state.error,
        onLeave: () async {
          final ok = await _confirmLeave(context);
          if (ok) await ref.read(provider.notifier).leave();
        },
      ),
    );
  }

  Future<bool> _confirmLeave(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext);
        final t = dialogContext.tokens;
        return AlertDialog(
          key: const Key('queue-public-leave-dialog'),
          backgroundColor: t.color.background.raised,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.radius.lg),
            side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
          ),
          title: Text(
            l10n.queuePublicLeaveConfirmTitle,
            style: publicText(dialogContext, t.typography.title, t.color.content.primary, display: true),
          ),
          content: Text(
            l10n.queuePublicLeaveConfirmBody,
            style: publicText(dialogContext, t.typography.body, t.color.content.secondary),
          ),
          actions: [
            AppButton(
              key: const Key('queue-public-leave-stay'),
              label: l10n.queuePublicStay,
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            AppButton(
              key: const Key('queue-public-leave-confirm'),
              label: l10n.queuePublicLeaveConfirm,
              variant: AppButtonVariant.danger,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}

class _StatusBody extends StatelessWidget {
  const _StatusBody({
    required this.entry,
    required this.offline,
    required this.leaving,
    required this.error,
    required this.onLeave,
  });

  final PublicQueueEntry entry;
  final bool offline;
  final bool leaving;
  final bool error;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    final ext = context.ext;
    final called = entry.status == PublicQueueStatus.called;

    final Widget card = switch (entry.status) {
      PublicQueueStatus.waiting || PublicQueueStatus.onHold => _WaitingCard(entry: entry),
      PublicQueueStatus.called => _CalledCard(entry: entry),
      PublicQueueStatus.seated => _EndCard(
          key: const Key('queue-public-seated'),
          entry: entry,
          icon: Icons.check_circle_outline,
          tone: StatusTone.success,
          title: l10n.queuePublicSeatedTitle,
          body: l10n.queuePublicSeatedBody,
        ),
      PublicQueueStatus.cancelled => _EndCard(
          key: const Key('queue-public-cancelled'),
          entry: entry,
          icon: Icons.cancel_outlined,
          tone: StatusTone.neutral,
          title: l10n.queuePublicCancelledTitle,
          body: l10n.queuePublicCancelledBody,
        ),
      PublicQueueStatus.noShow => _EndCard(
          key: const Key('queue-public-no-show'),
          entry: entry,
          icon: Icons.timer_off_outlined,
          tone: StatusTone.warning,
          title: l10n.queuePublicNoShowTitle,
          body: l10n.queuePublicNoShowBody,
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        if (offline) ...[
          SizedBox(height: t.spacing.md),
          Row(
            key: const Key('queue-public-reconnecting'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.sync_problem, size: 16, color: ext.onWarningSubtle),
              SizedBox(width: t.spacing.xs),
              Text(
                l10n.queuePublicReconnecting,
                style: publicText(context, t.typography.caption, ext.onWarningSubtle),
              ),
            ],
          ),
        ],
        if (error) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(message: l10n.queuePublicErrGeneric),
        ],
        if (entry.active) ...[
          SizedBox(height: t.spacing.lg),
          AppButton(
            key: const Key('queue-public-leave'),
            label: l10n.queuePublicLeave,
            variant: called ? AppButtonVariant.secondary : AppButtonVariant.danger,
            loading: leaving,
            onPressed: onLeave,
          ),
        ],
      ],
    );
  }
}

class _TokenHeader extends StatelessWidget {
  const _TokenHeader({required this.token, this.color});

  final String token;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = color ?? t.color.content.primary;
    return Column(
      children: [
        Text(
          AppLocalizations.of(context).queuePublicYourToken,
          style: publicText(context, t.typography.label, color ?? t.color.content.secondary),
        ),
        SizedBox(height: t.spacing.xs),
        Text(
          token,
          key: const Key('queue-public-token'),
          style: publicText(context, t.typography.display, fg, display: true, size: 56, weight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// "1st", "2nd", "3rd", "4th", "11th" …
String ordinal(int n) {
  final mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${n}th';
  return switch (n % 10) { 1 => '${n}st', 2 => '${n}nd', 3 => '${n}rd', _ => '${n}th' };
}

/// Waiting: the place in line as a big "3rd", a time bar from joining to the
/// expected call, the WhatsApp note and the party details.
class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.entry});

  final PublicQueueEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    final ext = context.ext;
    final onHold = entry.status == PublicQueueStatus.onHold;
    final position = entry.position;
    final eta = entry.etaMinutes;
    final joined = entry.joinedAt?.toLocal();
    double? progress;
    if (joined != null && eta != null) {
      final waited = DateTime.now().difference(joined).inSeconds / 60;
      progress = (waited / (waited + eta)).clamp(0.05, 0.95);
    }
    final muted = publicText(context, t.typography.caption, t.color.content.secondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PublicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('${l10n.queuePublicYourToken} ', style: muted),
                  Text(entry.token,
                      key: const Key('queue-public-token'),
                      style: publicText(context, t.typography.caption, t.color.content.primary, weight: FontWeight.w700)),
                ],
              ),
              if (position != null) ...[
                SizedBox(height: t.spacing.md),
                Text('YOU ARE', textAlign: TextAlign.center, style: muted.copyWith(letterSpacing: 1)),
                Semantics(
                  label: l10n.queuePublicPosition(position),
                  child: ExcludeSemantics(
                    child: Text(
                      ordinal(position),
                      key: const Key('queue-public-position'),
                      textAlign: TextAlign.center,
                      style: publicText(context, t.typography.display, ext.onAccentSubtle,
                          display: true, size: GuestTokens.positionSize, weight: FontWeight.w800),
                    ),
                  ),
                ),
                Text(
                  entry.partySize == null ? 'in line' : 'in line for a table for ${entry.partySize}',
                  textAlign: TextAlign.center,
                  style: publicText(context, t.typography.body, t.color.content.primary, weight: FontWeight.w600),
                ),
              ],
              if (progress != null && !onHold) ...[
                SizedBox(height: t.spacing.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(t.radius.pill),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: t.spacing.sm,
                    color: t.color.background.accent,
                    backgroundColor: ext.accentSubtle,
                  ),
                ),
              ],
              if (!onHold && (joined != null || eta != null)) ...[
                SizedBox(height: t.spacing.xs),
                Row(children: [
                  if (joined != null)
                    Expanded(
                      child: Text('Joined ${DateFormat('h:mm a', 'en').format(joined).toLowerCase()}', style: muted),
                    )
                  else
                    const Spacer(),
                  if (eta != null)
                    Text(
                      l10n.queuePublicEta(eta),
                      key: const Key('queue-public-eta'),
                      style: publicText(context, t.typography.caption, t.color.content.primary, weight: FontWeight.w700),
                    ),
                ]),
              ],
              if (onHold) ...[
                SizedBox(height: t.spacing.md),
                Center(
                  child: StatusBadge(
                    key: const Key('queue-public-on-hold'),
                    label: l10n.queuePublicOnHold,
                    tone: StatusTone.warning,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!onHold) ...[
          SizedBox(height: t.spacing.sm),
          Container(
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              color: ext.accentSubtle,
              borderRadius: BorderRadius.circular(t.radius.lg),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.chat_outlined, size: 18, color: ext.onAccentSubtle),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: Text(
                    l10n.queuePublicWaitingNote,
                    style: publicText(context, t.typography.body, ext.onAccentSubtle, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CalledCard extends StatelessWidget {
  const _CalledCard({required this.entry});

  final PublicQueueEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    final fg = t.color.content.onAccent;
    final until = entry.graceUntil;
    return PublicCard(
      background: t.color.background.accent,
      borderColor: t.color.border.accent,
      child: Column(
        key: const Key('queue-public-called'),
        children: [
          _TokenHeader(token: entry.token, color: fg),
          SizedBox(height: t.spacing.lg),
          Text(
            l10n.queuePublicCalledTitle,
            textAlign: TextAlign.center,
            style: publicText(context, t.typography.display, fg, display: true, size: 28),
          ),
          SizedBox(height: t.spacing.sm),
          Text(
            l10n.queuePublicCalledBody,
            textAlign: TextAlign.center,
            style: publicText(context, t.typography.body, fg, size: 16),
          ),
          if (until != null) ...[
            SizedBox(height: t.spacing.md),
            Text(
              l10n.queuePublicGrace(DateFormat('h:mm a', 'en').format(until.toLocal()).toLowerCase()),
              key: const Key('queue-public-grace'),
              textAlign: TextAlign.center,
              style: publicText(context, t.typography.label, fg),
            ),
          ],
        ],
      ),
    );
  }
}

class _EndCard extends StatelessWidget {
  const _EndCard({
    super.key,
    required this.entry,
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
  });

  final PublicQueueEntry entry;
  final IconData icon;
  final StatusTone tone;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PublicCard(child: _TokenHeader(token: entry.token)),
        SizedBox(height: t.spacing.md),
        PublicNotice(icon: icon, tone: tone, title: title, body: body),
      ],
    );
  }
}
