import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_dialogs.dart';
import 'online_l10n.dart';

/// The staff actions on an online order, shared by the board cards and the drawer.
/// Each one asks what it needs, calls the API, refreshes the board and shows a toast.
class OnlineActions {
  const OnlineActions._();

  static Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() call,
    String Function() done,
  ) async {
    final l = context.onlL10n;
    try {
      await call();
      refreshOnline(ref);
      if (context.mounted) showAppToast(context, done());
    } catch (e) {
      refreshOnline(ref);
      if (context.mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }

  /// Accept with the prep time the kitchen needs.
  static Future<void> accept(BuildContext context, WidgetRef ref, OnlineOrderSummary o) async {
    final channels = ref.read(onlineChannelsProvider).valueOrNull ?? const <OnlineChannel>[];
    var prep = 20;
    for (final c in channels) {
      if (c.kind == o.kind) prep = c.prepMinutes;
    }
    final minutes = await showAcceptDialog(context, defaultMinutes: prep);
    if (minutes == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(onlineRepositoryProvider).accept(o.id, prepMinutes: minutes),
      () => context.onlL10n.onl_toast_accepted(o.displayNumber),
    );
  }

  static Future<void> reject(BuildContext context, WidgetRef ref, OnlineOrderSummary o) async {
    final l = context.onlL10n;
    final pick = await showReasonDialog(context, title: l.onl_reject_title(o.displayNumber), confirmLabel: l.onl_reject, keyPrefix: 'onl-reject');
    if (pick == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(onlineRepositoryProvider).reject(o.id, reasonCode: pick.code, message: pick.message),
      () => context.onlL10n.onl_toast_rejected(o.displayNumber),
    );
  }

  static Future<void> cancel(BuildContext context, WidgetRef ref, OnlineOrderSummary o) async {
    final l = context.onlL10n;
    final pick = await showReasonDialog(context, title: l.onl_cancel_title(o.displayNumber), confirmLabel: l.onl_cancel_order, keyPrefix: 'onl-cancel');
    if (pick == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(onlineRepositoryProvider).cancel(o.id, reasonCode: pick.code, message: pick.message),
      () => context.onlL10n.onl_toast_cancelled(o.displayNumber),
    );
  }

  static Future<void> ready(BuildContext context, WidgetRef ref, OnlineOrderSummary o) => _run(
        context,
        ref,
        () => ref.read(onlineRepositoryProvider).ready(o.id),
        () => context.onlL10n.onl_toast_ready(o.displayNumber),
      );

  static Future<void> dispatch(BuildContext context, WidgetRef ref, OnlineOrderSummary o) async {
    final rider = await showDispatchDialog(context, needsRider: dispatchNeedsRider(o));
    if (rider == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(onlineRepositoryProvider).dispatch(o.id, riderName: rider.name, riderPhone: rider.phone),
      () => context.onlL10n.onl_toast_dispatched(o.displayNumber),
    );
  }

  static Future<void> complete(BuildContext context, WidgetRef ref, OnlineOrderSummary o) async {
    String? tender;
    if (completeNeedsTender(o)) {
      tender = await showTenderDialog(context);
      if (tender == null || !context.mounted) return;
    }
    await _run(
      context,
      ref,
      () => ref.read(onlineRepositoryProvider).complete(o.id, tender: tender),
      () => context.onlL10n.onl_toast_completed(o.displayNumber),
    );
  }

  /// Map the unmatched line at [index] to one of our products.
  static Future<void> mapLine(BuildContext context, WidgetRef ref, OnlineOrderSummary o, int index, OnlineLine line) async {
    final pick = await showMapItemDialog(context, line: line);
    if (pick == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(onlineRepositoryProvider).mapLine(o.id, index: index, productId: pick.productId, variantId: pick.variantId),
      () => context.onlL10n.onl_toast_mapped,
    );
  }

  static Future<void> perform(BuildContext context, WidgetRef ref, OnlineOrderSummary o, OnlineAction action) => switch (action) {
        OnlineAction.accept => accept(context, ref, o),
        OnlineAction.reject => reject(context, ref, o),
        OnlineAction.ready => ready(context, ref, o),
        OnlineAction.dispatch => dispatch(context, ref, o),
        OnlineAction.complete => complete(context, ref, o),
        OnlineAction.cancel => cancel(context, ref, o),
      };
}
