import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/api_error.dart';
import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../pos/presentation/pos_format.dart';
import '../../data/my_hr_repository.dart';
import '../clock/clock_dialog.dart';
import 'hr_me_l10n.dart';
import 'my_hr_rules.dart';
import 'request_leave_sheet.dart';
import 'swap_shift_sheet.dart';

/// Nav id of "My shifts" (nav_registry.dart).
const myShiftsNavId = 'my-shifts';

/// True when the error says the signed-in user has no staff profile here.
bool _isNoProfile(Object e) {
  if (e is! ApiError) return false;
  return e.status == 404 || e.status == 403 || e.code == 'STAFF_NOT_FOUND' || e.code == 'NO_STAFF_PROFILE';
}

/// Staff app, "My shifts & swaps" (MobileStaff board): today and clock status,
/// next shifts with swap badges, tips this week, leave balance, offers from
/// colleagues, Request leave and Swap a shift. Phone first, centred column on
/// wide screens.
class MyShiftsScreen extends ConsumerWidget {
  const MyShiftsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrMeL10n;
    final me = ref.watch(myHrProvider);
    return me.when(
      loading: () => const Padding(padding: EdgeInsets.all(16), child: SkeletonList(rows: 4)),
      error: (e, _) => _isNoProfile(e)
          ? EmptyState(
              key: const ValueKey('hr-me-no-profile'),
              title: l.hr_me_no_profile_title,
              message: l.hr_me_no_profile_body,
              icon: Icons.badge_outlined,
            )
          : ErrorState(
              key: const ValueKey('hr-me-error'),
              message: '${l.hr_me_load_error}. ${hrMeErrorMessage(l, e)}',
              onRetry: () => ref.invalidate(myHrProvider),
            ),
      data: (data) => MyShiftsView(me: data),
    );
  }
}

/// The loaded page. Public so tests can pump it with a fixture.
class MyShiftsView extends ConsumerWidget {
  const MyShiftsView({super.key, required this.me});

  final MyHr me;

  Future<void> _requestLeave(BuildContext context, WidgetRef ref) async {
    final l = context.hrMeL10n;
    final sent = await showRequestLeaveSheet(context, me);
    if (sent && context.mounted) showAppToast(context, l.hr_me_leave_sent);
  }

  Future<void> _swap(BuildContext context, WidgetRef ref) async {
    final l = context.hrMeL10n;
    final name = await showSwapShiftSheet(context, me);
    if (name != null && context.mounted) showAppToast(context, l.hr_me_swap_sent(name));
  }

  Future<void> _answer(BuildContext context, WidgetRef ref, MySwap swap, {required bool accept}) async {
    final l = context.hrMeL10n;
    final repo = ref.read(myHrRepositoryProvider);
    try {
      if (accept) {
        await repo.acceptSwap(swap.id);
      } else {
        await repo.declineSwap(swap.id);
      }
      ref.invalidate(myHrProvider);
      if (context.mounted) showAppToast(context, accept ? l.hr_me_accepted_toast : l.hr_me_declined_toast);
    } catch (e) {
      if (context.mounted) showAppToast(context, hrMeErrorMessage(l, e));
    }
  }

  Future<void> _cancelLeave(BuildContext context, WidgetRef ref, MyLeaveRequest r) async {
    final l = context.hrMeL10n;
    try {
      await ref.read(myHrRepositoryProvider).cancelLeave(r.id);
      ref.invalidate(myHrProvider);
      if (context.mounted) showAppToast(context, l.hr_me_cancelled_toast);
    } catch (e) {
      if (context.mounted) showAppToast(context, hrMeErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final incoming = me.incomingOffers;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          key: const ValueKey('hr-me-list'),
          padding: EdgeInsets.all(t.spacing.md),
          children: [
            Text(
              l.hr_me_greeting(me.staff.name),
              key: const ValueKey('hr-me-greeting'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            SizedBox(height: t.spacing.md),
            _TodayCard(today: me.today),
            SizedBox(height: t.spacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                key: const ValueKey('hr-me-clock'),
                label: l.hr_me_clock_button,
                icon: Icons.access_time,
                variant: AppButtonVariant.secondary,
                onPressed: () => showClockDialog(context),
              ),
            ),
            if (incoming.isNotEmpty) ...[
              SizedBox(height: t.spacing.md),
              _Card(
                key: const ValueKey('hr-me-incoming'),
                title: l.hr_me_incoming_title,
                children: [
                  for (final s in incoming)
                    _IncomingOffer(
                      swap: s,
                      onAccept: () => _answer(context, ref, s, accept: true),
                      onDecline: () => _answer(context, ref, s, accept: false),
                    ),
                ],
              ),
            ],
            SizedBox(height: t.spacing.md),
            _UpcomingCard(me: me),
            SizedBox(height: t.spacing.md),
            _Card(
              key: const ValueKey('hr-me-tips'),
              title: l.hr_me_tips_title,
              children: [
                Text(
                  formatWire(me.tipsThisWeek),
                  key: const ValueKey('hr-me-tips-amount'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(l.hr_me_tips_note, style: TextStyle(color: t.color.content.secondary)),
              ],
            ),
            SizedBox(height: t.spacing.md),
            _Card(
              key: const ValueKey('hr-me-leave'),
              title: l.hr_me_leave_title,
              children: [
                for (final b in me.balances)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.spacing.xs),
                    child: Text(
                      l.hr_me_leave_row(hrMeLeaveTypeLabel(b, b.typeKey), hrMeDays(l, b.available)),
                      key: ValueKey('hr-me-balance-${b.typeKey}'),
                    ),
                  ),
                if (me.pendingLeave.isNotEmpty) ...[
                  SizedBox(height: t.spacing.sm),
                  Text(l.hr_me_leave_pending_title, style: Theme.of(context).textTheme.titleSmall),
                  for (final r in me.pendingLeave)
                    _PendingLeave(
                      request: r,
                      label: l.hr_me_leave_pending_row(
                        hrMeLeaveTypeLabel(me.balanceOf(r.typeKey), r.typeKey),
                        r.fromDate,
                        r.toDate,
                        hrMeDays(l, r.days),
                      ),
                      onCancel: () => _cancelLeave(context, ref, r),
                    ),
                ],
              ],
            ),
            SizedBox(height: t.spacing.lg),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                AppButton(
                  key: const ValueKey('hr-me-request-leave'),
                  label: l.hr_me_request_leave,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => _requestLeave(context, ref),
                ),
                AppButton(
                  key: const ValueKey('hr-me-swap-shift'),
                  label: l.hr_me_swap_shift,
                  variant: AppButtonVariant.primary,
                  onPressed: () => _swap(context, ref),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Raised card with a small title; the page's card look.
class _Card extends StatelessWidget {
  const _Card({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AppCard(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: t.color.content.secondary, fontSize: 13)),
          SizedBox(height: t.spacing.xs),
          ...children,
        ],
      ),
    );
  }
}

/// Dark card: today's station and times, with the clock status line.
class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.today});

  final MyToday today;

  String _statusLine(AppLocalizations l) {
    final at = today.clockedInAt;
    switch (today.status) {
      case AttendanceStatuses.onBreak:
        return l.hr_me_status_on_break;
      case AttendanceStatuses.absent:
        return l.hr_me_status_absent;
      case AttendanceStatuses.done:
        return l.hr_me_status_done;
      case AttendanceStatuses.missingClockOut:
        return l.hr_me_status_missing_out;
      case AttendanceStatuses.onLeave:
        return l.hr_me_status_on_leave;
    }
    if (at != null) {
      return today.lateMinutes > 0
          ? l.hr_me_status_clocked_in_late(formatClock(at), today.lateMinutes)
          : l.hr_me_status_clocked_in(formatClock(at));
    }
    if (today.status == AttendanceStatuses.late && today.lateMinutes > 0) {
      return l.hr_me_status_waiting_late(today.lateMinutes);
    }
    return l.hr_me_status_scheduled;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final shift = today.shift;
    final station = shift?.stationName;
    final onInverse = t.color.content.onInverse;
    final bad = today.status == AttendanceStatuses.absent ||
        today.status == AttendanceStatuses.missingClockOut ||
        (today.status == AttendanceStatuses.late && today.clockedInAt == null);
    return Container(
      key: const ValueKey('hr-me-today'),
      width: double.infinity,
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.inverse,
        borderRadius: BorderRadius.circular(t.radius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            station == null ? l.hr_me_today : l.hr_me_today_at(station),
            style: TextStyle(color: onInverse.withValues(alpha: 0.8), fontSize: 13),
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            shift == null ? l.hr_me_no_shift_today : hrMeShiftRange(l, shift, short: false),
            key: const ValueKey('hr-me-today-range'),
            style: TextStyle(color: onInverse, fontSize: 20, fontWeight: FontWeight.w700),
          ),
          if (shift != null) ...[
            SizedBox(height: t.spacing.xs),
            Text(
              _statusLine(l),
              key: const ValueKey('hr-me-today-status'),
              style: TextStyle(
                color: bad ? t.color.border.accent : onInverse,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A row of the "next shifts" card.
class _DayRow {
  const _DayRow(this.date, this.shift);

  final String date;
  final MyShift? shift;
}

/// The next seven days (a shift or "Off" each), then any later shift.
List<_DayRow> _dayRows(MyHr me, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final todayWire = hrDateToWire(today);
  final rows = <_DayRow>[];
  final shifts = [for (final s in me.upcoming) if (s.date.compareTo(todayWire) > 0) s]
    ..sort((a, b) => a.date.compareTo(b.date) != 0 ? a.date.compareTo(b.date) : a.startTime.compareTo(b.startTime));
  final covered = <String>{};
  for (var i = 1; i <= 7; i++) {
    final d = today.add(Duration(days: i));
    final wire = hrDateToWire(DateTime(d.year, d.month, d.day));
    covered.add(wire);
    final on = [for (final s in shifts) if (s.date == wire) s];
    if (on.isEmpty) {
      rows.add(_DayRow(wire, null));
    } else {
      for (final s in on) {
        rows.add(_DayRow(wire, s));
      }
    }
  }
  for (final s in shifts) {
    if (!covered.contains(s.date)) rows.add(_DayRow(s.date, s));
  }
  return rows;
}

class _UpcomingCard extends ConsumerWidget {
  const _UpcomingCard({required this.me});

  final MyHr me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final rows = _dayRows(me, ref.watch(myHrClockProvider)());
    final hasShifts = rows.any((r) => r.shift != null);
    return _Card(
      key: const ValueKey('hr-me-upcoming'),
      title: l.hr_me_upcoming,
      children: [
        if (!hasShifts)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
            child: Text(l.hr_me_upcoming_empty, key: const ValueKey('hr-me-upcoming-empty')),
          ),
        for (final r in rows)
          Padding(
            key: ValueKey('hr-me-day-${r.date}${r.shift == null ? '' : '-${r.shift!.id}'}'),
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
            child: r.shift == null ? _offRow(context, l, t, r.date) : _shiftRow(context, l, t, r.shift!),
          ),
      ],
    );
  }

  Widget _offRow(BuildContext context, AppLocalizations l, ThemeTokens t, String date) => Row(
        children: [
          Expanded(child: Text(hrMeDayLabel(l, date))),
          Text(l.hr_me_off, style: TextStyle(color: t.color.content.secondary)),
        ],
      );

  Widget _shiftRow(BuildContext context, AppLocalizations l, ThemeTokens t, MyShift s) {
    final swap = me.openSwapFor(s.id);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(hrMeDayShift(l, s)),
              if (swap != null)
                Padding(
                  padding: EdgeInsets.only(top: t.spacing.xs),
                  child: StatusBadge(
                    key: ValueKey('hr-me-badge-${s.id}'),
                    label: swap.status == SwapStatuses.accepted ? l.hr_me_swap_accepted : l.hr_me_swap_requested,
                    tone: swap.status == SwapStatuses.accepted ? StatusTone.info : StatusTone.warning,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(width: t.spacing.sm),
        Text(hrMeShiftRange(l, s), style: TextStyle(color: t.color.content.secondary)),
      ],
    );
  }
}

class _IncomingOffer extends StatelessWidget {
  const _IncomingOffer({required this.swap, required this.onAccept, required this.onDecline});

  final MySwap swap;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final shift = swap.shift;
    final what = shift == null ? '' : '${hrMeDayShift(l, shift)} ${hrMeShiftRange(l, shift)}';
    final note = swap.note;
    return Padding(
      key: ValueKey('hr-me-incoming-${swap.id}'),
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.hr_me_incoming_row(swap.fromName ?? '', what), style: const TextStyle(fontWeight: FontWeight.w600)),
          if (note != null) Text(l.hr_me_incoming_note(note), style: TextStyle(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              AppButton(
                key: ValueKey('hr-me-accept-${swap.id}'),
                label: l.hr_me_accept,
                variant: AppButtonVariant.primary,
                onPressed: onAccept,
              ),
              AppButton(
                key: ValueKey('hr-me-decline-${swap.id}'),
                label: l.hr_me_decline,
                variant: AppButtonVariant.ghost,
                onPressed: onDecline,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingLeave extends StatelessWidget {
  const _PendingLeave({required this.request, required this.label, required this.onCancel});

  final MyLeaveRequest request;
  final String label;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    return Padding(
      key: ValueKey('hr-me-pending-${request.id}'),
      padding: EdgeInsets.only(top: t.spacing.xs),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: t.spacing.sm,
        children: [
          Text(label),
          AppButton(
            key: ValueKey('hr-me-cancel-${request.id}'),
            label: l.hr_me_cancel,
            variant: AppButtonVariant.ghost,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}
