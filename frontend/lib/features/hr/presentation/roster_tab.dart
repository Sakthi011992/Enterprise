import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../domain/hr_rules.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';
import 'shift_editor.dart';

/// Fill and text colours for a shift pill from a template colour token.
({Color bg, Color fg}) hrPillColors(BuildContext context, String? color) {
  final t = context.tokens;
  final e = context.ext;
  switch (color) {
    case 'accent':
    case 'inverse':
      return (bg: t.color.background.accent, fg: t.color.content.onAccent);
    case 'info':
      return (bg: e.infoSubtle, fg: e.onInfoSubtle);
    case 'success':
      return (bg: e.successSubtle, fg: e.onSuccessSubtle);
    case 'warning':
      return (bg: e.warningSubtle, fg: e.onWarningSubtle);
    case 'danger':
      return (bg: e.dangerSubtle, fg: e.onDangerSubtle);
    case 'brass':
      return (bg: e.brassSubtle, fg: e.onBrassSubtle);
    default:
      return (bg: e.neutralSubtle, fg: e.onNeutralSubtle);
  }
}

/// The Roster tab: the week grid (staff rows by days) with hours and labour cost, or one
/// card per staff member on a phone. Tapping a pill edits it, tapping Off adds a shift.
class RosterTab extends ConsumerStatefulWidget {
  const RosterTab({super.key});

  @override
  ConsumerState<RosterTab> createState() => _RosterTabState();
}

class _RosterTabState extends ConsumerState<RosterTab> {
  HrShiftTarget? _inline;

  @override
  void initState() {
    super.initState();
    // "Add shift" in the header may have asked for the drawer before this tab was built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pending = ref.read(hrShiftRequestProvider);
      if (pending != null) _consume(pending);
    });
  }

  void _consume(HrShiftTarget target) {
    ref.read(hrShiftRequestProvider.notifier).state = null;
    _open(target);
  }

  bool get _wide => MediaQuery.of(context).size.width >= hrDrawerInlineMinWidth;

  void _open(HrShiftTarget target) {
    if (!can(ref, Perm.hrRoster, AccessLevel.edit)) return;
    final week = hrEffectiveWeek(ref);
    if (_wide) {
      setState(() => _inline = target);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(context.tokens.spacing.md),
          child: ShiftEditor(
            key: const ValueKey('hr-shift-editor'),
            target: target,
            weekStart: week,
            onClose: () => Navigator.of(sheet).pop(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    ref.listen<HrShiftTarget?>(hrShiftRequestProvider, (_, next) {
      if (next != null) _consume(next);
    });
    final week = hrEffectiveWeek(ref);
    final roster = ref.watch(hrRosterProvider(week));
    final templates = ref.watch(hrTemplatesProvider).valueOrNull ?? const <HrShiftTemplate>[];
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);

    return LayoutBuilder(builder: (context, c) {
      final inline = _inline;
      final showDrawer = inline != null && _wide;
      final body = roster.when(
        loading: () => const HrLoading(),
        error: (e, _) => ErrorState(
          message: hrErrorMessage(l, e),
          onRetry: () => ref.invalidate(hrRosterProvider),
        ),
        data: (r) => _RosterBody(
          roster: r,
          templates: templates,
          canEdit: canEdit,
          onOpen: _open,
        ),
      );
      return ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          _WeekBar(week: week, roster: roster.valueOrNull, templates: templates),
          SizedBox(height: t.spacing.md),
          if (showDrawer)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: body),
                SizedBox(width: t.spacing.md),
                SizedBox(
                  width: 360,
                  child: AppCard(
                    child: ShiftEditor(
                      key: ValueKey('hr-shift-editor-${inline.shift?.id ?? '${inline.staffId}-${inline.date}'}'),
                      target: inline,
                      weekStart: week,
                      onClose: () => setState(() => _inline = null),
                    ),
                  ),
                ),
              ],
            )
          else
            body,
        ],
      );
    });
  }
}

/// Week navigation, the draft or published badge, the template legend and the labour cost.
class _WeekBar extends ConsumerWidget {
  const _WeekBar({required this.week, required this.roster, required this.templates});

  final String week;
  final HrRoster? roster;
  final List<HrShiftTemplate> templates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final t = context.tokens;
    final r = roster;
    final current = mondayOfWire(ref.watch(hrClockProvider)());
    void go(String w) => ref.read(hrWeekProvider.notifier).state = w;

    Widget status() {
      if (r == null) return const SizedBox.shrink();
      if (r.hasDraftChanges) {
        return StatusBadge(key: const ValueKey('hr-roster-status'), label: l.hr_roster_draft, tone: StatusTone.warning);
      }
      if (r.published) {
        return StatusBadge(key: const ValueKey('hr-roster-status'), label: l.hr_roster_published, tone: StatusTone.success);
      }
      return StatusBadge(key: const ValueKey('hr-roster-status'), label: l.hr_roster_empty_badge);
    }

    final labour = r == null
        ? ''
        : (r.labourCostPercent == null
            ? l.hr_roster_labour_none
            : l.hr_roster_labour(percentText(r.labourCostPercent!)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppIconButton(
              key: const ValueKey('hr-week-prev'),
              icon: Icons.chevron_left,
              tooltip: l.hr_week_prev,
              onPressed: () => go(addDaysWire(week, -7)),
            ),
            Text(
              l.hr_roster_week(weekRangeLabel(week)),
              key: const ValueKey('hr-week-title'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppIconButton(
              key: const ValueKey('hr-week-next'),
              icon: Icons.chevron_right,
              tooltip: l.hr_week_next,
              onPressed: () => go(addDaysWire(week, 7)),
            ),
            if (week != current)
              AppButton(
                key: const ValueKey('hr-week-today'),
                label: l.hr_week_this,
                size: AppControlSize.sm,
                onPressed: () => go(current),
              ),
            status(),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final tpl in templates.where((x) => x.active))
              _LegendChip(template: tpl),
            if (labour.isNotEmpty)
              Text(labour, key: const ValueKey('hr-roster-labour'), style: TextStyle(color: t.color.content.secondary)),
            if (r != null && r.uncostedStaff > 0)
              Text(
                l.hr_roster_uncosted(r.uncostedStaff),
                key: const ValueKey('hr-roster-uncosted'),
                style: TextStyle(color: t.color.content.secondary),
              ),
          ],
        ),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.template});

  final HrShiftTemplate template;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = hrPillColors(context, template.color);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm + 2, vertical: 3),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(t.radius.pill)),
      child: Text(
        '${template.name} ${timeRangeLabel(template.startTime, template.endTime)}',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.fg),
      ),
    );
  }
}

class _RosterBody extends StatelessWidget {
  const _RosterBody({required this.roster, required this.templates, required this.canEdit, required this.onOpen});

  final HrRoster roster;
  final List<HrShiftTemplate> templates;
  final bool canEdit;
  final void Function(HrShiftTarget) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    if (roster.staff.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(t.spacing.lg),
        child: EmptyState(title: l.hr_roster_no_staff, message: l.hr_roster_no_staff_hint),
      );
    }
    final colorOf = {for (final x in templates) x.id: x.color};
    final dates = weekDatesOf(roster.weekStart);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= hrTableMinWidth || MediaQuery.of(context).size.width >= hrTableMinWidth;
      return wide
          ? _Grid(roster: roster, dates: dates, colorOf: colorOf, canEdit: canEdit, onOpen: onOpen)
          : _Cards(roster: roster, dates: dates, colorOf: colorOf, canEdit: canEdit, onOpen: onOpen);
    });
  }
}

/// One shift as a pill: the template name (or the times) and the station.
class HrShiftPill extends StatelessWidget {
  const HrShiftPill({super.key, required this.shift, required this.color, this.onTap});

  final HrShift shift;
  final String? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = hrPillColors(context, color);
    final name = shift.templateName ?? timeRangeLabel(shift.startTime, shift.endTime);
    final station = shift.stationName;
    final text = station == null || station.isEmpty ? name : '$name · $station';
    return Semantics(
      button: onTap != null,
      label: '${shift.staff.name} $text',
      child: Material(
        color: c.bg,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: shift.isDraft
                  ? Border.all(color: context.ext.accentSubtleBorder, width: t.borderWidth.thick)
                  : null,
            ),
            alignment: Alignment.centerLeft,
            child: ExcludeSemantics(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dashed "Off" cell; tapping it adds a shift for that day.
class _OffCell extends StatelessWidget {
  const _OffCell({required this.staffId, required this.date, required this.canEdit, required this.onOpen});

  final String staffId;
  final String date;
  final bool canEdit;
  final void Function(HrShiftTarget) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    return InkWell(
      key: ValueKey('hr-off-$staffId-$date'),
      borderRadius: BorderRadius.circular(6),
      onTap: canEdit ? () => onOpen(HrShiftTarget(staffId: staffId, date: date)) : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
        ),
        child: Text(l.hr_off, style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
      ),
    );
  }
}

Widget _dayCell(
  HrRosterRow row,
  String date,
  Map<String, String?> colorOf,
  bool canEdit,
  void Function(HrShiftTarget) onOpen,
) {
  final shifts = row.onDate(date);
  if (shifts.isEmpty) {
    return _OffCell(staffId: row.staff.id, date: date, canEdit: canEdit, onOpen: onOpen);
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final s in shifts)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: HrShiftPill(
            key: ValueKey('hr-pill-${s.id}'),
            shift: s,
            color: colorOf[s.templateId],
            onTap: canEdit ? () => onOpen(HrShiftTarget(shift: s)) : null,
          ),
        ),
    ],
  );
}

class _HoursCell extends StatelessWidget {
  const _HoursCell({required this.row});

  final HrRosterRow row;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      minutesAsHours(row.minutes),
      key: ValueKey('hr-hours-${row.staff.id}'),
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: row.overHours ? t.color.content.danger : t.color.content.primary,
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({
    required this.roster,
    required this.dates,
    required this.colorOf,
    required this.canEdit,
    required this.onOpen,
  });

  final HrRoster roster;
  final List<String> dates;
  final Map<String, String?> colorOf;
  final bool canEdit;
  final void Function(HrShiftTarget) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final head = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.color.content.secondary);
    return AppCard(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        key: const ValueKey('hr-roster-grid'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(width: 168, child: Text(l.hr_col_staff, style: head)),
              for (final d in dates)
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Text(hrColumnLabel(d), style: head))),
              SizedBox(width: 64, child: Text(l.hr_col_hours, style: head, textAlign: TextAlign.end)),
            ],
          ),
          Divider(color: t.color.border.standard, height: t.spacing.md),
          for (final row in roster.staff)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 168,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(row.staff.label, key: ValueKey('hr-row-${row.staff.id}'), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  for (final d in dates)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _dayCell(row, d, colorOf, canEdit, onOpen),
                      ),
                    ),
                  SizedBox(
                    width: 64,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Align(alignment: Alignment.centerRight, child: _HoursCell(row: row)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Phone layout: one card per staff member with the week's pills.
class _Cards extends StatelessWidget {
  const _Cards({
    required this.roster,
    required this.dates,
    required this.colorOf,
    required this.canEdit,
    required this.onOpen,
  });

  final HrRoster roster;
  final List<String> dates;
  final Map<String, String?> colorOf;
  final bool canEdit;
  final void Function(HrShiftTarget) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    return Column(
      key: const ValueKey('hr-roster-cards'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in roster.staff)
          HrCardRow(
            child: Column(
              key: ValueKey('hr-card-${row.staff.id}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(row.staff.label, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text(l.hr_roster_hours_short(minutesAsHours(row.minutes)),
                        key: ValueKey('hr-hours-${row.staff.id}'),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: row.overHours ? t.color.content.danger : t.color.content.primary,
                        )),
                  ],
                ),
                SizedBox(height: t.spacing.sm),
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  children: [
                    for (final d in dates)
                      SizedBox(
                        width: 104,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(hrColumnLabel(d), style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
                            const SizedBox(height: 2),
                            _dayCell(row, d, colorOf, canEdit, onOpen),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
