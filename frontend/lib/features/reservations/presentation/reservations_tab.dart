import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../floor/data/floor_repository.dart';
import '../data/reservation_models.dart';
import '../data/reservation_providers.dart';
import '../data/reservations_repository.dart';
import '../domain/reservation_rules.dart';
import 'reservation_dialogs.dart';
import 'reservation_l10n.dart';
import 'reservation_panel.dart';

/// Below this width of the whole tab the form opens as a full screen.
const double reservationsPhoneBreakpoint = 720;

/// From this width the form sits beside the list.
const double reservationsSplitBreakpoint = 1000;

// Below this the list uses cards: the wide row needs ~1000 px (fixed columns 448 px + spacing), or the
// actions column gets too narrow for labels like "Send reminder" (e.g. with the booking panel open).
const double _compactListWidth = 1000;

/// The Reservations tab of Customers & bookings: a day picker, the day's
/// bookings with their actions and the new/edit panel. Self-contained, so the
/// Customers screen can embed it with `const ReservationsTab()`. Design:
/// `Customers` board, "Today's reservations".
class ReservationsTab extends ConsumerStatefulWidget {
  const ReservationsTab({super.key});

  @override
  ConsumerState<ReservationsTab> createState() => _ReservationsTabState();
}

class _ReservationsTabState extends ConsumerState<ReservationsTab> {
  late DateTime _date = dateOnly(DateTime.now());
  bool _creating = false;
  Reservation? _editing;
  final Set<String> _busy = {};

  /// Set by the last layout pass.
  bool _phoneLayout = false;

  ReservationsRepository get _repo => ref.read(reservationsRepositoryProvider);

  void _refresh() {
    ref.invalidate(reservationsProvider);
    ref.invalidate(reservationAvailabilityProvider);
    ref.invalidate(floorTablesProvider);
  }

  Map<String, String> get _tableNames => {
        for (final t in ref.read(reservationTablesProvider).valueOrNull ?? const <FloorTable>[])
          t.id: t.name,
      };

  /// Runs one request for [id], toasts the result and refreshes the lists.
  Future<void> _run<T>(
    String id,
    Future<T> Function() call, {
    String Function(T result)? success,
  }) async {
    final l = context.resL10n;
    setState(() => _busy.add(id));
    try {
      final result = await call();
      if (mounted && success != null) showAppToast(context, success(result));
    } catch (e) {
      if (mounted) showAppToast(context, reservationErrorMessage(l, e, tableNames: _tableNames));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
      _refresh();
    }
  }

  Future<void> _onAction(Reservation r, ReservationAction action) async {
    final l = context.resL10n;
    switch (action) {
      case ReservationAction.confirm:
        await _run(r.id, () => _repo.confirm(r.id), success: (_) => l.res_confirmed_toast(r.guestName));
      case ReservationAction.seat:
        await _run(
          r.id,
          () => _repo.seat(r.id),
          success: (Reservation s) => l.res_seated_toast(
            r.guestName,
            s.tables.isEmpty ? '—' : s.tables.map((t) => t.name).join(' + '),
          ),
        );
      case ReservationAction.complete:
        await _run(r.id, () => _repo.complete(r.id), success: (_) => l.res_completed_toast(r.guestName));
      case ReservationAction.remind:
        await _run(r.id, () => _repo.remind(r.id), success: (_) => l.res_reminded_toast(r.guestName));
      case ReservationAction.edit:
        _edit(r);
      case ReservationAction.cancel:
        final choice = await showCloseReservationDialog(context, reservation: r, noShow: false);
        if (choice == null || !mounted) return;
        await _run(
          r.id,
          () => _repo.cancel(r.id, reason: choice.reason, deposit: choice.deposit),
          success: (_) => l.res_cancelled_toast(r.guestName),
        );
      case ReservationAction.noShow:
        final choice = await showCloseReservationDialog(context, reservation: r, noShow: true);
        if (choice == null || !mounted) return;
        await _run(
          r.id,
          () => _repo.noShow(r.id, deposit: choice.deposit),
          success: (_) => l.res_no_show_toast(r.guestName),
        );
    }
  }

  bool get _canEdit => ref.read(canProvider((Perm.reservations, AccessLevel.edit)));

  void _edit(Reservation r) {
    if (_phoneLayout) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ReservationFormScreen(
          editing: r,
          initialDate: _date,
          canEdit: _canEdit,
          onSaved: _saved,
        ),
      ));
    } else {
      setState(() {
        _editing = r;
        _creating = false;
      });
    }
  }

  void _new() {
    if (_phoneLayout) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ReservationFormScreen(initialDate: _date, canEdit: _canEdit, onSaved: _saved),
      ));
    } else {
      setState(() {
        _editing = null;
        _creating = true;
      });
    }
  }

  void _closePanel() => setState(() {
        _editing = null;
        _creating = false;
      });

  void _saved(Reservation r) {
    if (!mounted) return;
    showAppToast(context, context.resL10n.res_saved_toast(r.guestName));
    setState(() {
      _editing = null;
      _creating = false;
      _date = dateOnly(r.startAt);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: dateOnly(DateTime.now()).add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _date = dateOnly(picked));
  }

  void _shift(int days) => setState(() => _date = _date.add(Duration(days: days)));

  @override
  Widget build(BuildContext context) {
    ref.watch(reservationsLiveProvider);
    final t = context.tokens;
    final l = context.resL10n;
    final canView = can(ref, Perm.reservations, AccessLevel.view);
    final canEdit = can(ref, Perm.reservations, AccessLevel.edit);
    if (!canView) {
      return EmptyState(title: l.res_no_access, icon: Icons.lock_outline);
    }

    final key = reservationDateKey(_date);
    final rows = ref.watch(reservationsProvider(key));
    final today = dateOnly(DateTime.now());
    final isToday = _date == today;
    final showPanel = _creating || _editing != null;

    return LayoutBuilder(builder: (context, c) {
      final phone = c.maxWidth < reservationsPhoneBreakpoint;
      _phoneLayout = phone;
      final split = c.maxWidth >= reservationsSplitBreakpoint;

      final header = Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppIconButton(
            key: const ValueKey('res-day-prev'),
            icon: Icons.chevron_left,
            tooltip: l.res_day_prev,
            onPressed: () => _shift(-1),
          ),
          AppButton(
            key: const ValueKey('res-day'),
            label: reservationDayLabel(_date),
            icon: Icons.calendar_today_outlined,
            onPressed: _pickDate,
          ),
          AppIconButton(
            key: const ValueKey('res-day-next'),
            icon: Icons.chevron_right,
            tooltip: l.res_day_next,
            onPressed: () => _shift(1),
          ),
          if (!isToday)
            AppButton(
              key: const ValueKey('res-today'),
              label: l.res_today,
              variant: AppButtonVariant.ghost,
              onPressed: () => setState(() => _date = today),
            ),
          AppIconButton(
            key: const ValueKey('res-refresh'),
            icon: Icons.refresh,
            tooltip: l.res_refresh,
            onPressed: _refresh,
          ),
          if (canEdit)
            AppButton(
              key: const ValueKey('res-new'),
              label: l.res_new,
              icon: Icons.add,
              variant: AppButtonVariant.primary,
              onPressed: _new,
            ),
        ],
      );

      final Widget list = rows.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList()),
        error: (e, _) => ErrorState(
          message: reservationErrorMessage(l, e),
          onRetry: _refresh,
        ),
        data: (items) => _List(
          date: _date,
          isToday: isToday,
          rows: items,
          canEdit: canEdit,
          busy: _busy,
          onAction: _onAction,
        ),
      );

      final panel = AppCard(
        key: const ValueKey('res-panel'),
        padding: EdgeInsets.all(t.spacing.md),
        title: _editing == null ? l.res_form_title_new : l.res_form_title_edit,
        actions: [AppIconButton(icon: Icons.close, tooltip: l.res_close, onPressed: _closePanel)],
        child: ReservationPanel(
          key: ValueKey('res-panel-form-${_editing?.id ?? 'new'}'),
          editing: _editing,
          initialDate: _date,
          canEdit: canEdit,
          onSaved: _saved,
          onClose: _closePanel,
        ),
      );

      final Widget body;
      if (showPanel && !phone) {
        body = split
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: list),
                  SizedBox(width: t.spacing.md),
                  SizedBox(width: 400, child: panel),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [panel, SizedBox(height: t.spacing.md), list],
              );
      } else {
        body = list;
      }

      return SingleChildScrollView(
        key: const ValueKey('res-tab'),
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, SizedBox(height: t.spacing.md), body],
          ),
        ),
      );
    });
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.date,
    required this.isToday,
    required this.rows,
    required this.canEdit,
    required this.busy,
    required this.onAction,
  });

  final DateTime date;
  final bool isToday;
  final List<Reservation> rows;
  final bool canEdit;
  final Set<String> busy;
  final void Function(Reservation r, ReservationAction a) onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.resL10n;
    final text = Theme.of(context).textTheme;
    final live = [for (final r in rows) if (r.isActive) r];
    final guests = live.fold<int>(0, (sum, r) => sum + r.partySize);

    return AppCard(
      padding: EdgeInsets.all(t.spacing.md),
      child: LayoutBuilder(builder: (context, c) {
        final compact = c.maxWidth < _compactListWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: t.spacing.xs,
              children: [
                Text(
                  isToday ? l.res_title_today : l.res_title_day(reservationDayLabel(date)),
                  key: const ValueKey('res-list-title'),
                  style: text.titleMedium,
                ),
                Text(
                  '${l.res_summary_bookings(live.length)} · ${l.res_summary_guests(guests)}',
                  key: const ValueKey('res-list-summary'),
                  style: text.bodySmall,
                ),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            if (rows.isEmpty)
              EmptyState(
                key: const ValueKey('res-empty'),
                title: l.res_empty_title,
                message: l.res_empty_message,
                icon: Icons.event_seat_outlined,
              )
            else ...[
              if (!compact) const _HeaderRow(),
              for (final r in rows)
                ReservationRow(
                  key: ValueKey('res-row-${r.id}'),
                  reservation: r,
                  compact: compact,
                  canEdit: canEdit,
                  busy: busy.contains(r.id),
                  onAction: (a) => onAction(r, a),
                ),
            ],
          ],
        );
      }),
    );
  }
}

const double _timeW = 84;
const double _partyW = 56;
const double _depositW = 132;
const double _statusW = 176;

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    final t = context.tokens;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: t.color.content.secondary);
    return Container(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs + 2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline)),
      ),
      child: Row(
        children: [
          SizedBox(width: _timeW, child: Text(l.res_col_time, style: style)),
          Expanded(flex: 3, child: Text(l.res_col_guest, style: style)),
          SizedBox(width: _partyW, child: Text(l.res_col_party, style: style)),
          Expanded(flex: 2, child: Text(l.res_col_table, style: style)),
          SizedBox(width: _depositW, child: Text(l.res_col_deposit, style: style)),
          SizedBox(width: _statusW, child: Text(l.res_col_status, style: style)),
          Expanded(flex: 3, child: Text(l.res_col_actions, style: style)),
        ],
      ),
    );
  }
}

/// One booking: a table row on wide lists, a card on narrow ones.
class ReservationRow extends StatelessWidget {
  const ReservationRow({
    super.key,
    required this.reservation,
    required this.compact,
    required this.canEdit,
    required this.busy,
    required this.onAction,
  });

  final Reservation reservation;
  final bool compact;
  final bool canEdit;
  final bool busy;
  final ValueChanged<ReservationAction> onAction;

  Reservation get r => reservation;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.resL10n;
    final text = Theme.of(context).textTheme;
    final actions = canEdit ? reservationActions(r) : const <ReservationAction>[];

    final guest = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          r.occasion == null || r.occasion!.isEmpty ? r.guestName : '${r.occasion} · ${r.guestName}',
          style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (r.hasPhone) Text(r.phoneMasked, style: text.bodySmall),
        if (r.notes != null && r.notes!.isNotEmpty) Text(r.notes!, style: text.bodySmall),
      ],
    );

    final tables = r.needsTables
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.area?.name ?? l.res_area_any, style: text.bodyMedium),
              if (r.isActive)
                Text(
                  l.res_needs_tables,
                  key: ValueKey('res-needs-tables-${r.id}'),
                  style: text.bodySmall?.copyWith(color: t.color.content.danger),
                ),
            ],
          )
        : Text(r.tables.map((x) => x.name).join(' + '), style: text.bodyMedium);

    final status = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.spacing.xs,
          runSpacing: t.spacing.xs,
          children: [
            StatusBadge(
              key: ValueKey('res-status-${r.id}'),
              label: reservationStatusLabel(l, r.status),
              tone: reservationStatusTone(r.status),
            ),
            if (r.holdOver && (r.isConfirmed || r.isUnconfirmed))
              StatusBadge(
                key: ValueKey('res-hold-over-${r.id}'),
                label: l.res_hold_over,
                tone: StatusTone.danger,
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          reservationWhatsAppLabel(l, r),
          key: ValueKey('res-wa-${r.id}'),
          style: text.bodySmall,
        ),
      ],
    );

    final buttons = Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      children: [
        for (final a in actions)
          AppButton(
            key: ValueKey('res-${a.name}-${r.id}'),
            label: reservationActionLabel(l, a),
            size: AppControlSize.sm,
            variant: switch (a) {
              ReservationAction.confirm ||
              ReservationAction.seat ||
              ReservationAction.complete =>
                AppButtonVariant.primary,
              ReservationAction.cancel || ReservationAction.noShow => AppButtonVariant.danger,
              _ => AppButtonVariant.ghost,
            },
            onPressed: busy ? null : () => onAction(a),
          ),
      ],
    );

    final deposit = Text(depositLabel(l, r.deposit), key: ValueKey('res-deposit-${r.id}'), style: text.bodyMedium);

    if (compact) {
      return Container(
        margin: EdgeInsets.only(top: t.spacing.sm),
        padding: EdgeInsets.all(t.spacing.sm + 4),
        decoration: BoxDecoration(
          border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
          borderRadius: BorderRadius.circular(t.radius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(reservationTime(r.startAt), style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                SizedBox(width: t.spacing.sm + 4),
                Expanded(child: guest),
                Text(l.res_party_short(r.partySize), style: text.bodyMedium),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: tables),
                Expanded(child: deposit),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            status,
            if (actions.isNotEmpty) ...[SizedBox(height: t.spacing.sm), buttons],
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(vertical: t.spacing.sm + 2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.subtle, width: t.borderWidth.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _timeW,
            child: Text(reservationTime(r.startAt), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ),
          Expanded(flex: 3, child: guest),
          SizedBox(width: _partyW, child: Text('${r.partySize}', style: text.bodyMedium)),
          Expanded(flex: 2, child: tables),
          SizedBox(width: _depositW, child: deposit),
          SizedBox(width: _statusW, child: status),
          Expanded(flex: 3, child: buttons),
        ],
      ),
    );
  }
}
