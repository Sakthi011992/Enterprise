import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../application/online_order_controllers.dart';
import '../data/online_order_models.dart';
import 'online_order_widgets.dart';

/// Tracking page at `/o/s/:publicToken`: the status stepper, ready-by time,
/// rider, items and totals, call the outlet, and Cancel while the order is
/// still Placed. Polls every 15 seconds until the order is finished.
class OnlineOrderTrackingScreen extends ConsumerWidget {
  const OnlineOrderTrackingScreen({super.key, required this.publicToken});

  final String publicToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = onlineOrderTrackProvider(publicToken);
    final state = ref.watch(provider);
    final l = context.ordL10n;
    final order = state.order;

    if (order == null) {
      return OrderFrame(
        child: state.notFound
            ? PublicNotice(
                key: const Key('ord-track-not-found'),
                icon: Icons.search_off,
                title: l.ord_track_not_found_title,
                body: l.ord_track_not_found_body,
              )
            : state.loading
                ? const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : PublicNotice(
                    key: const Key('ord-track-failed'),
                    icon: Icons.error_outline,
                    tone: StatusTone.danger,
                    title: state.offline ? l.ord_err_network : l.ord_err_generic,
                    action: AppButton(
                      key: const Key('ord-retry'),
                      label: l.ord_retry,
                      icon: Icons.refresh,
                      onPressed: () => ref.read(provider.notifier).refresh(),
                    ),
                  ),
      );
    }

    return OrderFrame(
      title: order.outletName.isEmpty ? null : order.outletName,
      child: _TrackBody(
        order: order,
        offline: state.offline,
        error: state.error,
        cancelling: state.cancelling,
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
        final l = dialogContext.ordL10n;
        final t = dialogContext.tokens;
        return AlertDialog(
          key: const Key('ord-cancel-dialog'),
          backgroundColor: t.color.background.raised,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.radius.lg),
            side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
          ),
          title: Text(
            l.ord_cancel_title,
            style: publicText(dialogContext, t.typography.title, t.color.content.primary, display: true),
          ),
          content: Text(
            l.ord_cancel_body,
            style: publicText(dialogContext, t.typography.body, t.color.content.secondary),
          ),
          actions: [
            AppButton(
              key: const Key('ord-cancel-keep'),
              label: l.ord_cancel_keep,
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            AppButton(
              key: const Key('ord-cancel-confirm'),
              label: l.ord_cancel_confirm,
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

/// The steps shown for an order and where it stands.
enum _Step { placed, accepted, ready, dispatched, completed }

List<_Step> _stepsFor(bool delivery) => delivery
    ? const [_Step.placed, _Step.accepted, _Step.dispatched, _Step.completed]
    : const [_Step.placed, _Step.accepted, _Step.ready, _Step.completed];

/// Index of the step the order is on.
int _currentIndex(TrackStatus s, bool delivery) => switch (s) {
      TrackStatus.placed => 0,
      TrackStatus.accepted => 1,
      TrackStatus.ready => delivery ? 1 : 2,
      TrackStatus.dispatched => 2,
      TrackStatus.completed => 3,
      TrackStatus.cancelled => 0,
    };

String _stepLabel(AppLocalizations l, _Step s, bool delivery) => switch (s) {
      _Step.placed => l.ord_step_placed,
      _Step.accepted => l.ord_step_accepted,
      _Step.ready => l.ord_step_ready,
      _Step.dispatched => l.ord_step_on_the_way,
      _Step.completed => delivery ? l.ord_step_delivered : l.ord_step_picked_up,
    };

class _TrackBody extends StatelessWidget {
  const _TrackBody({
    required this.order,
    required this.offline,
    required this.error,
    required this.cancelling,
    required this.onCancel,
  });

  final OrderTracking order;
  final bool offline;
  final bool error;
  final bool cancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = context.ordL10n;
    final t = context.tokens;
    final o = order;
    final cancelled = o.status == TrackStatus.cancelled;

    final (IconData icon, StatusTone tone, String title, String body) = switch (o.status) {
      TrackStatus.placed => (Icons.hourglass_top, StatusTone.warning, l.ord_status_placed_title, l.ord_status_placed_body),
      TrackStatus.accepted => (Icons.restaurant, StatusTone.info, l.ord_status_accepted_title, l.ord_status_accepted_body),
      TrackStatus.ready => o.delivery
          ? (Icons.inventory_2_outlined, StatusTone.success, l.ord_status_ready_delivery_title, l.ord_status_ready_delivery_body)
          : (Icons.check_circle_outline, StatusTone.success, l.ord_status_ready_title, l.ord_status_ready_body),
      TrackStatus.dispatched => (Icons.delivery_dining_outlined, StatusTone.info, l.ord_status_on_the_way_title, l.ord_status_on_the_way_body),
      TrackStatus.completed => o.delivery
          ? (Icons.check_circle_outline, StatusTone.success, l.ord_status_delivered_title, l.ord_status_delivered_body)
          : (Icons.check_circle_outline, StatusTone.success, l.ord_status_picked_up_title, l.ord_status_picked_up_body),
      TrackStatus.cancelled => (Icons.cancel_outlined, StatusTone.danger, l.ord_status_cancelled_title, o.cancelReason ?? l.ord_status_cancelled_body),
    };

    final steps = _stepsFor(o.delivery);
    final current = _currentIndex(o.status, o.delivery);
    final finished = o.status == TrackStatus.completed;
    final caption = publicText(context, t.typography.caption, t.color.content.secondary);
    final bodyStyle = publicText(context, t.typography.body, t.color.content.primary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offline) ...[
          InlineAlert(key: const Key('ord-track-offline'), message: l.ord_err_network, tone: StatusTone.warning),
          SizedBox(height: t.spacing.md),
        ],
        if (error) ...[
          InlineAlert(key: const Key('ord-track-error'), message: l.ord_err_generic),
          SizedBox(height: t.spacing.md),
        ],
        PublicNotice(
          key: Key('ord-status-${o.status.name}'),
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
              Text(
                l.ord_order_number(o.displayNumber),
                key: const Key('ord-number'),
                style: publicText(context, t.typography.title, t.color.content.primary, display: true),
              ),
              if (o.slot != null && o.slot!.isNotEmpty && !cancelled) ...[
                SizedBox(height: t.spacing.xs),
                Text(l.ord_scheduled_for(ordClockText(o.slot!)), key: const Key('ord-slot'), style: bodyStyle),
              ],
              if (o.readyBy != null && !cancelled && !finished) ...[
                SizedBox(height: t.spacing.xs),
                Text(
                  l.ord_ready_by(ordClockText(o.readyBy!.toIso8601String())),
                  key: const Key('ord-ready-by'),
                  style: bodyStyle.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
              if (o.riderName != null && o.riderName!.isNotEmpty && o.delivery && !cancelled) ...[
                SizedBox(height: t.spacing.xs),
                Text(l.ord_rider(o.riderName!), key: const Key('ord-rider'), style: bodyStyle),
              ],
              if (!cancelled) ...[
                SizedBox(height: t.spacing.md),
                for (var i = 0; i < steps.length; i++)
                  _StepRow(
                    key: Key(
                        'ord-step-${steps[i].name}-${finished || i < current ? 'done' : (i == current ? 'current' : 'todo')}'),
                    label: _stepLabel(l, steps[i], o.delivery),
                    state: finished || i < current
                        ? _StepState.done
                        : (i == current ? _StepState.current : _StepState.todo),
                    last: i == steps.length - 1,
                  ),
              ],
            ],
          ),
        ),
        SizedBox(height: t.spacing.md),
        PublicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.ord_your_order,
                  style: publicText(context, t.typography.title, t.color.content.primary, display: true)),
              SizedBox(height: t.spacing.sm),
              for (var i = 0; i < o.items.length; i++)
                Padding(
                  key: Key('ord-track-item-$i'),
                  padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${o.items[i].qty} × ${o.items[i].name}', style: bodyStyle),
                            if (o.items[i].detail.isNotEmpty) Text(o.items[i].detail, style: caption),
                          ],
                        ),
                      ),
                      if (o.items[i].total != null) Text(ordMoney(o.items[i].total), style: bodyStyle),
                    ],
                  ),
                ),
              Divider(color: t.color.border.standard),
              OrderAmountRow(label: l.ord_subtotal, amount: ordMoney(o.totals.subtotal)),
              if (num.parse(o.totals.packaging) > 0)
                OrderAmountRow(label: l.ord_packaging, amount: ordMoney(o.totals.packaging)),
              if (o.delivery)
                OrderAmountRow(
                  label: l.ord_delivery_fee,
                  amount: num.parse(o.totals.deliveryFee) > 0 ? ordMoney(o.totals.deliveryFee) : l.ord_free,
                ),
              OrderAmountRow(label: l.ord_tax, amount: ordMoney(o.totals.tax)),
              OrderAmountRow(
                label: l.ord_total,
                amount: ordMoney(o.totals.total),
                strong: true,
                amountKey: const Key('ord-track-total'),
              ),
            ],
          ),
        ),
        SizedBox(height: t.spacing.lg),
        if (o.outletPhone.isNotEmpty)
          AppButton(
            key: const Key('ord-call'),
            label: l.ord_call_outlet,
            icon: Icons.call_outlined,
            onPressed: () => launchUrl(Uri(scheme: 'tel', path: o.outletPhone)),
          ),
        if (o.canCancel) ...[
          SizedBox(height: t.spacing.sm),
          AppButton(
            key: const Key('ord-cancel'),
            label: l.ord_cancel_button,
            variant: AppButtonVariant.danger,
            loading: cancelling,
            onPressed: onCancel,
          ),
        ],
      ],
    );
  }
}

enum _StepState { done, current, todo }

class _StepRow extends StatelessWidget {
  const _StepRow({super.key, required this.label, required this.state, required this.last});

  final String label;
  final _StepState state;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final done = state == _StepState.done;
    final current = state == _StepState.current;
    final color = done || current ? t.color.background.success : t.color.border.strong;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 28,
          child: Column(
            children: [
              Icon(
                done
                    ? Icons.check_circle
                    : (current ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                size: 22,
                color: color,
              ),
              if (!last) Container(width: 2, height: 26, color: done ? color : t.color.border.standard),
            ],
          ),
        ),
        SizedBox(width: t.spacing.sm),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              label,
              style: publicText(
                context,
                t.typography.body,
                state == _StepState.todo ? t.color.content.secondary : t.color.content.primary,
                weight: current ? FontWeight.w700 : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
