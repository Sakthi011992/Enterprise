import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'attendance_tab.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';
import 'leave_tab.dart';
import 'payroll_tab.dart';
import 'roster_tab.dart';
import 'templates_tab.dart';
import 'tips_tab.dart';

/// `/staff`: Staff & shifts (board `Staff`). The header holds Copy last week,
/// Publish roster and Add shift; the tabs follow the board.
class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key, this.initialTab});

  /// Tab to open first (`/staff?tab=attendance`). Falls back to the first tab
  /// the user may see.
  final HrTab? initialTab;

  /// Reads `?tab=roster|attendance|leave|templates|tips|payroll`.
  static HrTab? tabFromQuery(String? value) => switch (value) {
        'roster' => HrTab.roster,
        'attendance' => HrTab.attendance,
        'leave' => HrTab.leave,
        'templates' => HrTab.templates,
        'tips' => HrTab.tips,
        'payroll' => HrTab.payroll,
        _ => null,
      };

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  HrTab? _picked;
  bool _busy = false;

  String _label(HrTab tab) {
    final l = context.hrL10n;
    return switch (tab) {
      HrTab.roster => l.hr_tab_roster,
      HrTab.attendance => l.hr_tab_attendance,
      HrTab.leave => l.hr_tab_leave,
      HrTab.templates => l.hr_tab_templates,
      HrTab.tips => l.hr_tab_tips,
      HrTab.payroll => l.hr_tab_payroll,
    };
  }

  List<HrTab> _allowed() => [
        if (can(ref, Perm.hrRoster, AccessLevel.view)) HrTab.roster,
        if (can(ref, Perm.hrAttendance, AccessLevel.view)) HrTab.attendance,
        if (can(ref, Perm.hrLeave, AccessLevel.view)) HrTab.leave,
        if (can(ref, Perm.hrRoster, AccessLevel.view)) HrTab.templates,
        if (can(ref, Perm.hrTips, AccessLevel.view)) HrTab.tips,
        if (can(ref, Perm.hrPayroll, AccessLevel.view)) HrTab.payroll,
      ];

  Future<void> _copyLastWeek() async {
    final l = context.hrL10n;
    final week = hrEffectiveWeek(ref);
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(hrRepositoryProvider)
          .copyWeek(fromWeekStart: previousWeek(week), toWeekStart: week);
      ref.invalidate(hrRosterProvider);
      final staff = await ref.read(hrStaffProvider.future);
      if (!mounted) return;
      final names = {for (final s in staff) s.id: s.name};
      await showDialog<void>(
        context: context,
        builder: (_) => _CopyResultDialog(result: result, names: names),
      );
    } catch (e) {
      if (mounted) showAppToast(context, hrErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    final l = context.hrL10n;
    final week = hrEffectiveWeek(ref);
    setState(() => _busy = true);
    try {
      final roster = await ref.read(hrRosterProvider(week).future);
      final profiles = await ref.read(hrStaffProvider.future);
      final config = await ref.read(hrConfigProvider.future);
      if (!mounted) return;
      final whatsapp = config.publishViaWhatsapp;
      final notified = whatsapp ? notifiable(profiles, roster) : const <HrStaffProfile>[];
      final rostered = roster.staff.where((r) => r.shifts.isNotEmpty).length;
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => _PublishDialog(
          weekLabel: weekRangeLabel(week),
          notified: [for (final p in notified) p.name],
          appOnly: whatsapp ? rostered - notified.length : rostered,
          whatsapp: whatsapp,
        ),
      );
      if (ok != true || !mounted) return;
      final result = await ref.read(hrRepositoryProvider).publish(week);
      ref.invalidate(hrRosterProvider);
      if (mounted) showAppToast(context, l.hr_publish_done(result.published, result.notified));
    } catch (e) {
      if (mounted) showAppToast(context, hrErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _addShift() {
    setState(() => _picked = HrTab.roster);
    ref.read(hrShiftRequestProvider.notifier).state = const HrShiftTarget();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    ref.listen<HrTab?>(hrTabRequestProvider, (_, next) {
      if (next == null) return;
      setState(() => _picked = next);
      ref.read(hrTabRequestProvider.notifier).state = null;
    });
    final allowed = _allowed();
    if (allowed.isEmpty) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.hr_no_access)));
    }
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);
    final wanted = _picked ?? widget.initialTab;
    final tab = wanted != null && allowed.contains(wanted) ? wanted : allowed.first;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l.hr_title,
              breadcrumb: l.hr_breadcrumb,
              actions: [
                if (canEdit)
                  AppButton(
                    key: const ValueKey('hr-copy-week'),
                    label: l.hr_copy_last_week,
                    onPressed: _busy ? null : _copyLastWeek,
                  ),
                if (canEdit)
                  AppButton(
                    key: const ValueKey('hr-publish'),
                    label: l.hr_publish_roster,
                    onPressed: _busy ? null : _publish,
                  ),
                if (canEdit)
                  AppButton(
                    key: const ValueKey('hr-add-shift'),
                    label: l.hr_add_shift,
                    variant: AppButtonVariant.primary,
                    onPressed: _addShift,
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: HrTabBar<HrTab>(
                tabs: [for (final x in allowed) (x, _label(x))],
                selected: tab,
                onSelect: (x) => setState(() => _picked = x),
              ),
            ),
            Expanded(
              child: switch (tab) {
                HrTab.roster => const RosterTab(),
                HrTab.attendance => const AttendanceTab(),
                HrTab.leave => const LeaveTab(),
                HrTab.templates => const ShiftTemplatesTab(),
                HrTab.tips => const TipsTab(),
                HrTab.payroll => const PayrollExportTab(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// "Publish the week of 16–22 Nov?" with who gets notified.
class _PublishDialog extends StatelessWidget {
  const _PublishDialog({
    required this.weekLabel,
    required this.notified,
    required this.appOnly,
    required this.whatsapp,
  });

  final String weekLabel;
  final List<String> notified;
  final int appOnly;
  final bool whatsapp;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    return PosDialogFrame(
      title: l.hr_publish_title(weekLabel),
      actions: [
        AppButton(
          key: const ValueKey('hr-publish-cancel'),
          label: l.hr_cancel,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('hr-publish-confirm'),
          label: l.hr_publish_confirm,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (whatsapp && notified.isNotEmpty)
            Text(
              l.hr_publish_notified(notified.length, notified.join(', ')),
              key: const ValueKey('hr-publish-notified'),
            )
          else
            Text(l.hr_publish_nobody, key: const ValueKey('hr-publish-notified')),
          if (appOnly > 0) ...[
            SizedBox(height: t.spacing.sm),
            Text(
              l.hr_publish_app_only(appOnly),
              key: const ValueKey('hr-publish-app-only'),
              style: TextStyle(color: t.color.content.secondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// The result of Copy last week: how many shifts, and which were skipped and why.
class _CopyResultDialog extends StatelessWidget {
  const _CopyResultDialog({required this.result, required this.names});

  final HrCopyResult result;
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    return PosDialogFrame(
      title: l.hr_copy_title,
      actions: [
        AppButton(
          key: const ValueKey('hr-copy-close'),
          label: l.hr_close,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.hr_copy_created(result.created), key: const ValueKey('hr-copy-created')),
          if (result.skipped.isNotEmpty) ...[
            SizedBox(height: t.spacing.sm),
            Text(l.hr_copy_skipped(result.skipped.length), style: Theme.of(context).textTheme.labelLarge),
            for (final s in result.skipped)
              Padding(
                padding: EdgeInsets.only(top: t.spacing.xs),
                child: Text(
                  '${names[s.staffId] ?? s.staffId} · ${hrDayTitle(s.date)} · ${hrSkipReason(l, s.reason)}',
                  key: ValueKey('hr-copy-skip-${s.staffId}-${s.date}'),
                  style: TextStyle(color: t.color.content.secondary),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
