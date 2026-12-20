import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/providers.dart';
import '../../../core/realtime/offline_poller.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../../core/ui/ui.dart';
import '../../guest_requests/presentation/kds_qr_label.dart';
import '../data/kds_models.dart';
import '../data/kds_repository.dart';
import '../domain/kds_rules.dart';
import 'kds_providers.dart';

/// `/kds`: the kitchen and bar display. New, Preparing and Ready to serve
/// columns, with Start, Bump, Recall and Served on each ticket.
///
/// Dec 2026 redesign (Designer audit PR #30, KDS option A): station
/// `AppSegmentedBar` with live counts, the whole ticket header coloured by age
/// with an icon (never colour alone), an order-type icon, bigger text with
/// A− / A+ per device, 56 dp actions, and New given twice the width on a wide
/// board. `initialStation` preselects a station (`/kds?station=BAR`).
class KdsScreen extends ConsumerStatefulWidget {
  const KdsScreen({super.key, this.initialStation});

  /// Station code to show first, such as `BAR`. Null means all stations.
  final String? initialStation;

  @override
  ConsumerState<KdsScreen> createState() => _KdsScreenState();
}

class _KdsScreenState extends ConsumerState<KdsScreen> {
  static const _all = 'ALL';

  late String _station;
  bool _fullScreen = false;
  double _textScale = 1.0;
  Timer? _ticker;
  Timer? _debounce;
  late final OfflinePoller _poller;
  late final ValueListenable<bool> _connected;

  @override
  void initState() {
    super.initState();
    _station = widget.initialStation?.toUpperCase() ?? _all;
    _textScale = ref.read(sessionStoreProvider).kdsTextScale;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    final client = ref.read(realtimeClientProvider);
    _connected = client.connected;
    _connected.addListener(_onConnectedChanged);
    _poller = OfflinePoller(
      connected: _connected,
      interval: const Duration(seconds: 5),
      refresh: () async => _refresh(),
    )..start();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _debounce?.cancel();
    _poller.stop();
    _connected.removeListener(_onConnectedChanged);
    if (_fullScreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  void _onConnectedChanged() {
    if (_connected.value) _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    ref.invalidate(kdsBoardProvider(_station));
  }

  /// Several events can arrive in a burst. One refresh covers them.
  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _refresh);
  }

  void _selectStation(String station) {
    setState(() => _station = station);
  }

  /// A− / A+: one step down or up the [KdsTokens.textScales] ladder, saved
  /// on this device.
  void _stepText(int delta) {
    const steps = KdsTokens.textScales;
    var i = steps.indexWhere((v) => (v - _textScale).abs() < 0.01);
    if (i < 0) i = steps.indexOf(1.0);
    final next = steps[(i + delta).clamp(0, steps.length - 1)];
    setState(() => _textScale = next);
    ref.read(sessionStoreProvider).setKdsTextScale(next);
  }

  void _toggleFullScreen() {
    setState(() => _fullScreen = !_fullScreen);
    SystemChrome.setEnabledSystemUIMode(
      _fullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> _act(KdsTicket ticket, KdsAction action) async {
    final repo = ref.read(kdsRepositoryProvider);
    try {
      final call = switch (action) {
        KdsAction.start => repo.start(ticket.id),
        KdsAction.bump => repo.bump(ticket.id),
        KdsAction.recall => repo.recall(ticket.id),
        KdsAction.served => repo.served(ticket.id),
      };
      await call;
    } catch (e) {
      if (mounted) showAppToast(context, kdsErrorMessage(ApiError.from(e)));
    }
    _refresh();
  }

  void _recallLast(KdsBoard? board) {
    final last = lastBumped(board?.tickets ?? const []);
    if (last == null) {
      showAppToast(context, 'Nothing to recall.');
      return;
    }
    _act(last, KdsAction.recall);
  }

  static String _actionLabel(KdsAction a) => switch (a) {
        KdsAction.start => 'Start',
        KdsAction.bump => 'Bump',
        KdsAction.recall => 'Recall',
        KdsAction.served => 'Served',
      };

  static IconData _actionIcon(KdsAction a) => switch (a) {
        KdsAction.start => Icons.play_arrow_rounded,
        KdsAction.bump => Icons.check_rounded,
        KdsAction.recall => Icons.undo_rounded,
        KdsAction.served => Icons.done_all_rounded,
      };

  static AppButtonVariant _actionVariant(KdsAction a) => switch (a) {
        KdsAction.start => AppButtonVariant.secondary,
        KdsAction.bump => AppButtonVariant.primary,
        KdsAction.recall => AppButtonVariant.secondary,
        KdsAction.served => AppButtonVariant.primary,
      };

  /// Header fill for an age band: the theme's solid status colours, which
  /// carry white text at AA contrast (the 8 px status dots did not).
  static Color _tone(BuildContext context, TicketColour colour) {
    final t = context.tokens;
    return switch (colour) {
      TicketColour.green => t.color.background.success,
      TicketColour.amber => t.color.background.warning,
      TicketColour.red => t.color.background.danger,
    };
  }

  /// The age band's icon, so the band never relies on colour alone.
  static IconData _toneIcon(TicketColour colour) => switch (colour) {
        TicketColour.green => Icons.schedule_rounded,
        TicketColour.amber => Icons.hourglass_bottom_rounded,
        TicketColour.red => Icons.alarm_rounded,
      };

  /// Dine-in, bar counter, takeaway or delivery.
  static (IconData, String) _orderType(KdsOrderRef order) => switch (order.type) {
        'TAKEAWAY' => (Icons.takeout_dining_outlined, 'Takeaway'),
        'DELIVERY' => (Icons.delivery_dining_outlined, 'Delivery'),
        'BAR_COUNTER' => (Icons.local_bar_outlined, 'Bar counter'),
        _ => (Icons.restaurant_outlined, 'Dine-in'),
      };

  /// Age on a New or Preparing ticket, "Ready 1 min" on a READY one.
  static String _ageText(KdsTicket ticket, DateTime now) {
    final readyAt = ticket.readyAt;
    if (ticket.isReady && readyAt != null) {
      return readyForLabel(now.difference(readyAt));
    }
    final createdAt = ticket.createdAt;
    final age = createdAt == null
        ? Duration(seconds: ticket.ageSeconds)
        : now.difference(createdAt);
    return formatTicketAge(age);
  }

  Widget _itemLine(BuildContext context, KdsItem item) {
    final t = context.tokens;
    final details = [
      if (item.modifiers.isNotEmpty) item.modifiers.join(' · '),
      if (item.seat != null) 'seat ${item.seat}',
      if (item.note != null && item.note!.isNotEmpty) item.note!,
    ];
    final color = item.voided ? t.color.content.muted : t.color.content.primary;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.voided ? '${item.headline} · cancelled' : item.headline,
            style: TextStyle(
              color: color,
              fontSize: KdsTokens.itemText * _textScale,
              fontWeight: FontWeight.w700,
              height: t.typography.body.height,
              decoration: item.voided ? TextDecoration.lineThrough : null,
            ),
          ),
          if (details.isNotEmpty)
            Text(
              details.join(' · '),
              style: TextStyle(
                // Modifiers and notes are what cooks miss: warning tone, bold.
                color: item.voided ? t.color.content.muted : context.ext.onWarningSubtle,
                fontSize: KdsTokens.modifierText * _textScale,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _ticketCard(
      BuildContext context, KdsTicket ticket, DateTime now, bool canAct) {
    final t = context.tokens;
    final pos = context.pos;
    final colour = ticketColourAt(
      createdAt: ticket.createdAt ?? now,
      readyAt: ticket.readyAt,
      now: now,
    );
    final onTone = t.color.content.onAccent;
    final (typeIcon, typeLabel) = _orderType(ticket.order);
    final place = ticket.order.placeLabel;
    final waiter = ticket.order.waiterName;
    final header = TextStyle(color: onTone, fontWeight: FontWeight.w700, fontSize: t.typography.label.size * _textScale);
    return Container(
      key: ValueKey('kds-ticket-${ticket.id}'),
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      decoration: BoxDecoration(
        color: pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
        boxShadow: context.ext.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: KdsTokens.headerHeight),
            color: _tone(context, colour),
            padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.xs),
            child: Row(
              children: [
                Icon(_toneIcon(colour), color: onTone, size: 20 * _textScale),
                SizedBox(width: t.spacing.xs),
                Expanded(
                  child: Text('${ticket.label} · $place', style: header, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
                Tooltip(
                  message: typeLabel,
                  child: Icon(typeIcon, color: onTone, size: 20 * _textScale, semanticLabel: typeLabel),
                ),
                SizedBox(width: t.spacing.sm),
                Text(
                  _ageText(ticket, now),
                  style: TextStyle(
                    color: onTone,
                    fontSize: (ticket.isReady ? t.typography.label.size : KdsTokens.timerText) * _textScale,
                    fontWeight: FontWeight.w700,
                    fontFamily: t.typography.monoFamily,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(t.spacing.sm + t.spacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ticket.order.source != null || ticket.order.guestName != null)
                  Align(alignment: Alignment.centerLeft, child: KdsQrLabel(ticket: ticket)),
                if (ticket.isReady && waiter != null && waiter.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.spacing.xs),
                    child: Text('Waiter $waiter notified', style: TextStyle(color: t.color.content.secondary)),
                  ),
                for (final item in ticket.items) _itemLine(context, item),
                SizedBox(height: t.spacing.xs),
                Row(
                  children: [
                    for (final (i, action) in actionsFor(ticket).indexed) ...[
                      if (i > 0) SizedBox(width: t.spacing.sm),
                      Expanded(
                        flex: 1,
                        child: AppButton(
                          key: ValueKey('kds-${action.name}-${ticket.id}'),
                          label: _actionLabel(action),
                          icon: _actionIcon(action),
                          variant: _actionVariant(action),
                          size: AppControlSize.lg,
                          onPressed: canAct ? () => _act(ticket, action) : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _columnHeader(BuildContext context, IconData icon, String title, int count) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(t.spacing.xs, t.spacing.xs, t.spacing.xs, t.spacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 18, color: t.color.content.secondary),
          SizedBox(width: t.spacing.xs),
          Text(
            '${title.toUpperCase()} · $count',
            style: TextStyle(
              color: t.color.content.secondary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              fontSize: t.typography.label.size,
            ),
          ),
        ],
      ),
    );
  }

  /// One board column: header, then its tickets in [lanes] side-by-side lanes
  /// (tickets dealt left to right, oldest first).
  Widget _column(BuildContext context, IconData icon, String title, List<KdsTicket> tickets,
      DateTime now, bool canAct, int lanes) {
    final t = context.tokens;
    final laneLists = List.generate(lanes, (_) => <KdsTicket>[]);
    for (var i = 0; i < tickets.length; i++) {
      laneLists[i % lanes].add(tickets[i]);
    }
    return ListView(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.xs),
      children: [
        _columnHeader(context, icon, title, tickets.length),
        if (tickets.isEmpty)
          Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Text('Nothing here', style: TextStyle(color: t.color.content.muted)),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var l = 0; l < lanes; l++) ...[
                if (l > 0) SizedBox(width: t.spacing.sm),
                Expanded(
                  child: Column(
                    children: [for (final ticket in laneLists[l]) _ticketCard(context, ticket, now, canAct)],
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }

  Widget _board(BuildContext context, KdsBoard board, bool canAct) {
    final t = context.tokens;
    final now = DateTime.now().add(board.clockOffset);
    final columns = [
      (Icons.fiber_new_outlined, 'New', board.withStatus(KdsStatuses.newTicket)),
      (Icons.soup_kitchen_outlined, 'Preparing', board.withStatus(KdsStatuses.preparing)),
      (Icons.room_service_outlined, 'Ready to serve', board.withStatus(KdsStatuses.ready)),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width < KdsTokens.ticketMinWidth * 2) {
          // Phone: one list, column by column.
          return ListView(
            padding: EdgeInsets.all(t.spacing.sm),
            children: [
              for (final (icon, title, tickets) in columns) ...[
                _columnHeader(context, icon, title, tickets.length),
                if (tickets.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(t.spacing.sm),
                    child: Text('Nothing here', style: TextStyle(color: t.color.content.muted)),
                  ),
                for (final ticket in tickets) _ticketCard(context, ticket, now, canAct),
              ],
            ],
          );
        }
        // New gets two lanes when there is room for four ticket widths.
        final newLanes = width >= KdsTokens.wideBoard && width / 4 >= KdsTokens.ticketMinWidth ? 2 : 1;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, (icon, title, tickets)) in columns.indexed)
                Expanded(
                  flex: i == 0 ? newLanes : 1,
                  child: _column(context, icon, title, tickets, now, canAct, i == 0 ? newLanes : 1),
                ),
            ],
          ),
        );
      },
    );
  }

  /// All-day counts and average ticket time, in a sheet.
  void _showAllDay(KdsBoard? board) {
    if (board == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final t = context.tokens;
        return Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('All day', style: Theme.of(context).textTheme.titleLarge),
              SizedBox(height: t.spacing.sm),
              if (board.allDay.isEmpty)
                Text('Nothing sold yet', style: TextStyle(color: t.color.content.muted))
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final row in board.allDay)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row.variantName == null || row.variantName!.isEmpty
                                      ? row.name
                                      : '${row.name} ${row.variantName}',
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                              ),
                              Text('${row.quantity}',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontFeatures: kTabularFigures)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              SizedBox(height: t.spacing.sm),
              Text(avgTicketLabel(board.avgTicketSeconds), style: TextStyle(color: t.color.content.secondary)),
            ],
          ),
        );
      },
    );
  }

  /// Age legend: icon and words on each chip, not colour alone.
  Widget _legend(BuildContext context) {
    final t = context.tokens;
    Widget chip(TicketColour c, String label) => Container(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.xs),
          decoration: BoxDecoration(
            color: _tone(context, c),
            borderRadius: BorderRadius.circular(t.radius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_toneIcon(c), size: 14, color: t.color.content.onAccent),
              SizedBox(width: t.spacing.xs),
              Text(label,
                  style: TextStyle(
                      color: t.color.content.onAccent, fontSize: t.typography.caption.size, fontWeight: FontWeight.w700)),
            ],
          ),
        );
    return Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      children: [
        chip(TicketColour.green, 'under 5 min'),
        chip(TicketColour.amber, '5–10'),
        chip(TicketColour.red, 'over 10'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    ref.listen(realtimeEventProvider(RealtimeEvents.kdsTicketCreated),
        (_, __) => _scheduleRefresh());
    ref.listen(realtimeEventProvider(RealtimeEvents.kdsTicketUpdated),
        (_, __) => _scheduleRefresh());

    final canView = can(ref, Perm.kdsBump, AccessLevel.view);
    final canAct = can(ref, Perm.kdsBump, AccessLevel.edit);
    final stations = ref.watch(kdsStationsProvider);
    final board = ref.watch(kdsBoardProvider(_station));

    if (!canView) {
      return DensityScope(
        density: AppDensity.pos,
        child: const Scaffold(
          body: SafeArea(
            child: EmptyState(
                title: "You can't open the kitchen display on this device."),
          ),
        ),
      );
    }

    final stationList = stations.valueOrNull ?? const <KdsStation>[];
    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
                child: Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: AppSegmentedBar(
                        segments: [
                          AppSegment(
                            key: const ValueKey('kds-station-ALL'),
                            label: 'All ${stationList.fold<int>(0, (sum, s) => sum + s.activeCount)}',
                            icon: Icons.apps_rounded,
                            selected: _station == _all,
                            onTap: () => _selectStation(_all),
                          ),
                          for (final s in stationList)
                            AppSegment(
                              key: ValueKey('kds-station-${s.station}'),
                              label: '${s.label} ${s.activeCount}',
                              icon: s.station.toUpperCase().contains('BAR')
                                  ? Icons.local_bar_outlined
                                  : Icons.soup_kitchen_outlined,
                              selected: _station == s.station,
                              onTap: () => _selectStation(s.station),
                            ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: t.spacing.sm,
                      runSpacing: t.spacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _legend(context),
                        AppIconButton(
                          icon: Icons.text_decrease,
                          tooltip: 'Smaller text',
                          onPressed: _textScale <= KdsTokens.textScales.first ? null : () => _stepText(-1),
                        ),
                        AppIconButton(
                          icon: Icons.text_increase,
                          tooltip: 'Bigger text',
                          onPressed: _textScale >= KdsTokens.textScales.last ? null : () => _stepText(1),
                        ),
                        AppButton(
                          label: 'All day',
                          icon: Icons.format_list_numbered,
                          variant: AppButtonVariant.secondary,
                          onPressed: () => _showAllDay(board.valueOrNull),
                        ),
                        AppButton(
                          key: const ValueKey('kds-recall-last'),
                          label: 'Recall last',
                          icon: Icons.undo_rounded,
                          variant: AppButtonVariant.secondary,
                          onPressed: canAct ? () => _recallLast(board.valueOrNull) : null,
                        ),
                        AppIconButton(
                          icon: _fullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
                          tooltip: _fullScreen ? 'Exit full screen' : 'Full screen',
                          onPressed: _toggleFullScreen,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: t.spacing.sm),
              Expanded(
                child: board.when(
                  loading: () => const DelayedSkeleton(child: SkeletonList()),
                  error: (e, _) => ErrorState(
                    message: ApiError.from(e).message,
                    onRetry: _refresh,
                  ),
                  data: (data) => _board(context, data, canAct),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
