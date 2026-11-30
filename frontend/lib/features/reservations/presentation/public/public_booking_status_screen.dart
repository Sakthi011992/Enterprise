import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/ui/ui.dart';
import '../../data/public_booking_repository.dart';
import '../reservation_l10n.dart';
import '../../domain/reservation_rules.dart';
import 'public_booking_controllers.dart';
import 'public_booking_widgets.dart';

/// Public booking status page at `/book/s/:publicToken`: the request, its
/// status and a cancel button while it is still open. Polls while the booking
/// can still change.
class PublicBookingStatusScreen extends ConsumerWidget {
  const PublicBookingStatusScreen({super.key, required this.publicToken});

  final String publicToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = publicBookingStatusControllerProvider(publicToken);
    final state = ref.watch(provider);
    final l = context.resL10n;
    final booking = state.booking;

    if (booking == null) {
      return PublicBookingFrame(
        child: state.notFound
            ? PublicNotice(
                key: const Key('res-pub-not-found'),
                icon: Icons.search_off,
                title: l.res_pub_not_found_title,
                body: l.res_pub_not_found_body,
              )
            : state.loading
                ? const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : PublicNotice(
                    icon: Icons.error_outline,
                    tone: StatusTone.danger,
                    title: state.offline ? l.res_err_network : l.res_err_generic,
                    action: AppButton(
                      key: const Key('res-pub-retry'),
                      label: l.res_retry,
                      icon: Icons.refresh,
                      onPressed: () => ref.read(provider.notifier).refresh(),
                    ),
                  ),
      );
    }

    return PublicBookingFrame(
      title: booking.outletName,
      child: _StatusBody(
        booking: booking,
        offline: state.offline,
        cancelling: state.cancelling,
        error: state.error,
        onCancel: () async {
          final ok = await _confirmCancel(context);
          if (ok) await ref.read(provider.notifier).cancel();
        },
      ),
    );
  }

  Future<bool> _confirmCancel(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l = dialogContext.resL10n;
        final t = dialogContext.tokens;
        return AlertDialog(
          key: const Key('res-pub-cancel-dialog'),
          backgroundColor: t.color.background.raised,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.radius.lg),
            side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
          ),
          title: Text(
            l.res_pub_cancel_title,
            style: publicText(dialogContext, t.typography.title, t.color.content.primary, display: true),
          ),
          content: Text(
            l.res_pub_cancel_body,
            style: publicText(dialogContext, t.typography.body, t.color.content.secondary),
          ),
          actions: [
            AppButton(
              key: const Key('res-pub-cancel-keep'),
              label: l.res_pub_cancel_keep,
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            AppButton(
              key: const Key('res-pub-cancel-confirm'),
              label: l.res_pub_cancel_confirm,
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
    required this.booking,
    required this.offline,
    required this.cancelling,
    required this.error,
    required this.onCancel,
  });

  final PublicBooking booking;
  final bool offline;
  final bool cancelling;
  final bool error;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    final t = context.tokens;
    final b = booking;

    final (IconData icon, StatusTone tone, String title, String body) = switch (b.status) {
      PublicBookingStatus.unconfirmed => (
          Icons.hourglass_top,
          StatusTone.warning,
          l.res_pub_status_unconfirmed_title,
          l.res_pub_status_unconfirmed_body,
        ),
      PublicBookingStatus.confirmed => (
          Icons.check_circle_outline,
          StatusTone.success,
          l.res_pub_status_confirmed_title,
          l.res_pub_status_confirmed_body,
        ),
      PublicBookingStatus.seated => (
          Icons.restaurant,
          StatusTone.success,
          l.res_pub_status_seated_title,
          l.res_pub_status_seated_body,
        ),
      PublicBookingStatus.completed => (
          Icons.favorite_border,
          StatusTone.neutral,
          l.res_pub_status_completed_title,
          l.res_pub_status_completed_body,
        ),
      PublicBookingStatus.cancelled => (
          Icons.cancel_outlined,
          StatusTone.neutral,
          l.res_pub_status_cancelled_title,
          l.res_pub_status_cancelled_body,
        ),
      PublicBookingStatus.noShow => (
          Icons.event_busy_outlined,
          StatusTone.danger,
          l.res_pub_status_no_show_title,
          l.res_pub_status_no_show_body,
        ),
    };

    final when = '${DateFormat('EEE, d MMM').format(b.startAt)} · ${reservationTime(b.startAt)}';
    final details = [
      when,
      l.res_pub_party_option(b.partySize),
      if (b.areaName != null && b.areaName!.isNotEmpty) b.areaName!,
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offline) ...[
          InlineAlert(
            key: const Key('res-pub-offline'),
            message: l.res_err_network,
            tone: StatusTone.warning,
          ),
          SizedBox(height: t.spacing.md),
        ],
        if (error) ...[
          InlineAlert(key: const Key('res-pub-status-error'), message: l.res_err_generic),
          SizedBox(height: t.spacing.md),
        ],
        PublicNotice(
          key: Key('res-pub-status-${b.status.name}'),
          icon: icon,
          tone: tone,
          title: title,
          body: body,
        ),
        SizedBox(height: t.spacing.md),
        PublicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (b.guestName.isNotEmpty)
                Text(
                  b.guestName,
                  style: publicText(context, t.typography.title, t.color.content.primary, display: true),
                ),
              SizedBox(height: t.spacing.xs),
              Text(
                details,
                key: const Key('res-pub-details'),
                style: publicText(context, t.typography.body, t.color.content.secondary),
              ),
              if (b.active && b.needsDeposit) ...[
                SizedBox(height: t.spacing.sm),
                Text(
                  l.res_pub_deposit_note(rupees(b.depositRequired)),
                  key: const Key('res-pub-deposit-note'),
                  style: publicText(context, t.typography.body, t.color.content.primary),
                ),
              ],
              if (b.active && (b.freeCancelHoursBefore ?? 0) > 0) ...[
                SizedBox(height: t.spacing.xs),
                Text(
                  l.res_pub_free_cancel(b.freeCancelHoursBefore!),
                  style: publicText(context, t.typography.caption, t.color.content.secondary),
                ),
              ],
            ],
          ),
        ),
        if (b.active) ...[
          SizedBox(height: t.spacing.lg),
          AppButton(
            key: const Key('res-pub-cancel'),
            label: l.res_pub_cancel_button,
            variant: AppButtonVariant.danger,
            loading: cancelling,
            onPressed: onCancel,
          ),
        ],
      ],
    );
  }
}
