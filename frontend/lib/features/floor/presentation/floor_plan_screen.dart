import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../reservations/data/reservation_models.dart';
import '../../reservations/data/reservation_providers.dart';
import '../../reservations/data/reservations_repository.dart';
import '../../reservations/domain/reservation_rules.dart';
import '../../reservations/presentation/reservation_l10n.dart';
import '../data/floor_repository.dart';
import '../domain/floor_stats.dart';
import '../domain/table_status.dart';
import 'floor_map.dart';
import 'floor_table_panel.dart';

const _refreshEvery = Duration(seconds: 15);

/// Legend order; long stay is not an API status (see [longStayKey]).
const _legendStatuses = [
  TableStatus.free,
  TableStatus.occupied,
  TableStatus.billPrinted,
  longStayKey,
  TableStatus.cleaning,
  TableStatus.reserved,
];

/// Floor plan: the live table view for one area (Dec 2026 redesign, option B,
/// agents/designer/designs/floor-plan/HANDOFF.md).
///
/// * Area bar with seated / total per area, a legend with counts, and a
///   Map / List switch.
/// * Map: tables where floor setup placed them, with guests, time and spend.
/// * Tapping a table opens its panel: beside the map on tablet and web, a
///   bottom sheet on a phone.
class FloorPlanScreen extends ConsumerStatefulWidget {
  const FloorPlanScreen({super.key});

  @override
  ConsumerState<FloorPlanScreen> createState() => _FloorPlanScreenState();
}

class _FloorPlanScreenState extends ConsumerState<FloorPlanScreen> {
  String? _areaId;
  String? _selectedId;
  String? _error;
  Timer? _poll;
  bool _listView = false;

  /// Clock for "minutes open"; moves on every poll so times stay current.
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(_refreshEvery, (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      ref.invalidate(floorTablesProvider);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Phase 6: seat the booking assigned to this table (POST /reservations/:id/seat).
  Future<void> _seatReservation(Reservation r) async {
    setState(() => _error = null);
    try {
      await ref.read(reservationsRepositoryProvider).seat(r.id);
      ref.invalidate(floorTablesProvider);
      ref.invalidate(reservationsProvider);
    } catch (e) {
      if (!mounted) return;
      final names = {
        for (final t in ref.read(floorTablesProvider).valueOrNull ?? const <FloorTable>[]) t.id: t.name,
      };
      setState(() => _error = reservationErrorMessage(AppLocalizations.of(context), e, tableNames: names));
    }
  }

  Future<void> _setStatus(FloorTable table, String status) async {
    setState(() => _error = null);
    try {
      await ref.read(floorRepositoryProvider).setTableStatus(table.id, status);
      ref.invalidate(floorTablesProvider);
    } catch (e) {
      if (mounted) setState(() => _error = ApiError.from(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final areas = ref.watch(floorAreasProvider);
    final tables = ref.watch(floorTablesProvider);
    final canChangeStatus = can(ref, Perm.salesOrdersTake, AccessLevel.edit);
    final canEditLayout = can(ref, Perm.adminSettings, AccessLevel.view);
    // Phase 6: today's bookings label RESERVED tables and offer "Seat reservation".
    final canSeatBookings = can(ref, Perm.reservations, AccessLevel.edit);
    final bookings = can(ref, Perm.reservations, AccessLevel.view)
        ? (ref.watch(todayReservationsProvider).valueOrNull ?? const <Reservation>[])
        : const <Reservation>[];
    if (can(ref, Perm.reservations, AccessLevel.view)) ref.watch(reservationsLiveProvider);
    final phone = MediaQuery.sizeOf(context).width < PosTokens.phoneBreakpoint;

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(phone ? t.spacing.sm : t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Floor plan',
              breadcrumb: 'Sales',
              actions: [
                AppButton(
                  key: const ValueKey('floor-new-order'),
                  label: 'New order',
                  icon: Icons.add,
                  variant: AppButtonVariant.primary,
                  onPressed: () => context.go('/pos'),
                ),
                AppIconButton(
                  icon: Icons.refresh,
                  tooltip: 'Refresh',
                  onPressed: () {
                    setState(() => _now = DateTime.now());
                    ref.invalidate(floorTablesProvider);
                  },
                ),
                if (canEditLayout)
                  AppIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Edit layout',
                    onPressed: () => context.go('/settings/floor'),
                  ),
              ],
            ),
            if (_error != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(message: _error!),
            ],
            SizedBox(height: t.spacing.sm),
            Expanded(
              child: tables.when(
                skipLoadingOnReload: true,
                loading: () => DelayedSkeleton(child: SkeletonList()),
                error: (e, _) => ErrorState(
                  message: ApiError.from(e).message,
                  onRetry: () => ref.invalidate(floorTablesProvider),
                ),
                data: (list) => areas.when(
                  skipLoadingOnReload: true,
                  loading: () => DelayedSkeleton(child: SkeletonList()),
                  error: (e, _) => ErrorState(
                    message: ApiError.from(e).message,
                    onRetry: () => ref.invalidate(floorAreasProvider),
                  ),
                  data: (areaList) => _body(areaList, list, canChangeStatus, bookings, canSeatBookings, phone),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Opens a table: the side panel on wide screens, a bottom sheet on narrow ones.
  void _openTable(
    FloorTable table, {
    required bool wide,
    required bool canChangeStatus,
    required Reservation? seatable,
  }) {
    if (wide) {
      setState(() => _selectedId = table.id);
      return;
    }
    final t = context.tokens;
    final pos = context.pos;
    showModalBottomSheet<void>(
      context: context,
      // Above the app's bottom navigation bar.
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: pos.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(t.radius.lg)),
      ),
      builder: (sheetContext) => SingleChildScrollView(
        padding: EdgeInsets.all(t.spacing.md),
        child: FloorTablePanel(
          table: table,
          now: _now,
          canChangeStatus: canChangeStatus,
          seatable: seatable,
          onSeat: (r) {
            Navigator.of(sheetContext).pop();
            _seatReservation(r);
          },
          onStatus: (status) {
            Navigator.of(sheetContext).pop();
            _setStatus(table, status);
          },
          onMoved: () {
            Navigator.of(sheetContext).pop();
            ref.invalidate(floorTablesProvider);
          },
        ),
      ),
    );
  }

  Widget _body(
    List<FloorArea> areas,
    List<FloorTable> tables,
    bool canChangeStatus,
    List<Reservation> bookings,
    bool canSeatBookings,
    bool phone,
  ) {
    final t = context.tokens;
    final pos = context.pos;
    if (areas.isEmpty) {
      return EmptyState(
        title: 'No areas yet',
        message: 'Add an area and its tables in floor setup.',
        icon: Icons.table_restaurant_outlined,
        actionLabel: 'Open floor setup',
        onAction: () => context.go('/settings/floor'),
      );
    }
    final area = _areaById(areas, _areaId) ?? areas.first;
    final visible = visibleTables(tables, area.id);
    final selected = _tableById(tables, _selectedId);
    final legend = legendCounts(visible, _now);
    final labels = <String, String>{
      for (final table in visible)
        if (table.status == TableStatus.reserved && _labelFor(bookings, table.id) != null)
          table.id: _labelFor(bookings, table.id)!,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= PosTokens.wideBreakpoint;
        void open(FloorTable table) => _openTable(
              table,
              wide: wide,
              canChangeStatus: canChangeStatus,
              seatable: canSeatBookings ? seatableReservationForTable(bookings, table.id) : null,
            );

        final main = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSegmentedBar(
              key: const ValueKey('floor-area-bar'),
              maxWidth: double.infinity,
              minSegmentWidth: PosTokens.tillTarget * 2,
              segments: [
                for (final a in areas)
                  AppSegment(
                    key: ValueKey('floor-area-${a.id}'),
                    label: () {
                      final (seated, total) = areaCounts(tables, a.id);
                      return '${a.name} $seated/$total';
                    }(),
                    selected: a.id == area.id,
                    onTap: () => setState(() {
                      _areaId = a.id;
                      _selectedId = null;
                    }),
                  ),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in _legendStatuses)
                          if ((legend[s] ?? 0) > 0 || s != longStayKey)
                            Padding(
                              padding: EdgeInsets.only(right: t.spacing.xs),
                              child: StatusBadge(
                                key: ValueKey('floor-legend-$s'),
                                label: '${_legendStyle(s).label} · ${legend[s] ?? 0}',
                                tone: _legendStyle(s).tone,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: t.spacing.sm),
                SizedBox(
                  width: PosTokens.tillTarget * (phone ? 3 : 4),
                  child: AppSegmentedBar(
                    key: const ValueKey('floor-view-bar'),
                    minSegmentWidth: PosTokens.tillTarget,
                    // Icon beside the label, never stacked: this bar is narrow on every screen.
                    compactBreakpoint: 0,
                    segments: [
                      AppSegment(
                        key: const ValueKey('floor-view-map'),
                        label: 'Map',
                        icon: phone ? null : Icons.grid_view,
                        selected: !_listView,
                        onTap: () => setState(() => _listView = false),
                      ),
                      AppSegment(
                        key: const ValueKey('floor-view-list'),
                        label: 'List',
                        icon: phone ? null : Icons.view_list_outlined,
                        selected: _listView,
                        onTap: () => setState(() => _listView = true),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            Expanded(
              child: visible.isEmpty
                  ? EmptyState(
                      title: 'No tables in ${area.name}',
                      message: 'Tables you add in floor setup appear here.',
                      icon: Icons.table_restaurant_outlined,
                    )
                  : _listView
                      ? FloorCheckList(tables: visible, now: _now, onTable: open)
                      : FloorMap(
                          key: ValueKey('floor-map-${area.id}'),
                          tables: visible,
                          selectedId: wide ? _selectedId : null,
                          compact: phone,
                          now: _now,
                          reservationLabels: labels,
                          onTable: open,
                        ),
            ),
          ],
        );

        if (!wide || selected == null) return main;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: main),
            SizedBox(width: t.spacing.md),
            SizedBox(
              width: PosTokens.sidePanelWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: pos.card,
                  borderRadius: BorderRadius.circular(t.radius.lg),
                  border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(t.spacing.md),
                  child: FloorTablePanel(
                    key: ValueKey('floor-panel-${selected.id}'),
                    table: selected,
                    now: _now,
                    canChangeStatus: canChangeStatus,
                    seatable: canSeatBookings ? seatableReservationForTable(bookings, selected.id) : null,
                    onSeat: _seatReservation,
                    onStatus: (status) => _setStatus(selected, status),
                    onMoved: () {
                      setState(() => _selectedId = null);
                      ref.invalidate(floorTablesProvider);
                    },
                    onClose: () => setState(() => _selectedId = null),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

TableStatusStyle _legendStyle(String key) => key == longStayKey ? longStayStyle : tableStatusStyle(key);

/// "21:30 · Arjun · 6" for the booking a RESERVED table is waiting for.
String? _labelFor(List<Reservation> bookings, String tableId) {
  final r = upcomingReservationForTable(bookings, tableId);
  return r == null ? null : reservationTableLabel(r);
}

FloorArea? _areaById(List<FloorArea> areas, String? id) {
  if (id == null) return null;
  for (final area in areas) {
    if (area.id == id) return area;
  }
  return null;
}

FloorTable? _tableById(List<FloorTable> tables, String? id) {
  if (id == null) return null;
  for (final table in tables) {
    if (table.id == id) return table;
  }
  return null;
}
