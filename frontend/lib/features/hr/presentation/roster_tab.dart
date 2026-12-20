import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire;
import '../../pos/presentation/pos_format.dart' show formatWire;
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
    case 'accentSubtle':
      return (bg: e.accentSubtle, fg: e.onAccentSubtle);
    default:
      return (bg: e.neutralSubtle, fg: e.onNeutralSubtle);
  }
}

/// The Roster tab (board `6. Staff and shifts`): a week grid of shift blocks coloured
/// by role, with labour cost and its share of forecast sales under each day. On a
/// phone it is one day at a time. Tapping a block edits it, tapping Off adds a shift.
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
      final wide = _wide;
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
          if (inline != null && wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: body),
                SizedBox(width: t.spacing.md),
                SizedBox(
                  width: BackOfficeTokens.detailWidth,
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

/// The role a shift block is coloured by, as a template colour name.
String hrRoleColor(HrRoleGroup g) => switch (g) {
      HrRoleGroup.floor => 'success',
      HrRoleGroup.bar => 'info',
      HrRoleGroup.kitchen => 'warning',
      HrRoleGroup.manager => 'accentSubtle',
    };

String hrRoleLabel(HrRoleGroup g) => switch (g) {
      HrRoleGroup.floor => 'Floor',
      HrRoleGroup.bar => 'Bar',
      HrRoleGroup.kitchen => 'Kitchen',
      HrRoleGroup.manager => 'Manager',
    };

/// Week navigation, the draft or published badge and the week's labour cost.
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
    final muted = TextStyle(color: t.color.content.secondary);

    final picker = Container(
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.pill),
        border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIconButton(
            key: const ValueKey('hr-week-prev'),
            icon: Icons.chevron_left,
            tooltip: l.hr_week_prev,
            onPressed: () => go(addDaysWire(week, -7)),
          ),
          Text(
            weekRangeLabel(week),
            key: const ValueKey('hr-week-title'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          AppIconButton(
            key: const ValueKey('hr-week-next'),
            icon: Icons.chevron_right,
            tooltip: l.hr_week_next,
            onPressed: () => go(addDaysWire(week, 7)),
          ),
        ],
      ),
    );

    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        picker,
        if (week != current)
          AppButton(
            key: const ValueKey('hr-week-today'),
            label: l.hr_week_this,
            size: AppControlSize.sm,
            onPressed: () => go(current),
          ),
        status(),
        if (labour.isNotEmpty) Text(labour, key: const ValueKey('hr-roster-labour'), style: muted),
        if (r != null && r.uncostedStaff > 0)
          Text(l.hr_roster_uncosted(r.uncostedStaff), key: const ValueKey('hr-roster-uncosted'), style: muted),
      ],
    );
  }
}

/// "Tap a shift to change it · colours are roles: Floor Bar Kitchen Manager".
class _RoleLegend extends StatelessWidget {
  const _RoleLegend();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Wrap(
      key: const ValueKey('hr-role-legend'),
      spacing: t.spacing.sm,
      runSpacing: t.spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Tap a shift to change it, or Off to add one · colours are roles:',
            style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
        for (final g in HrRoleGroup.values)
          Builder(builder: (context) {
            final c = hrPillColors(context, hrRoleColor(g));
            return Container(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: 2),
              decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(t.radius.sm)),
              child: Text(hrRoleLabel(g), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.fg)),
            );
          }),
      ],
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
    final dates = weekDatesOf(roster.weekStart);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= hrTableMinWidth || MediaQuery.of(context).size.width >= hrTableMinWidth;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          wide
              ? _Grid(roster: roster, dates: dates, canEdit: canEdit, onOpen: onOpen)
              : _DayView(roster: roster, dates: dates, canEdit: canEdit, onOpen: onOpen),
          SizedBox(height: t.spacing.sm),
          const _RoleLegend(),
        ],
      );
    });
  }
}

/// Initials in a circle, as the roster's staff column shows them.
class HrAvatar extends StatelessWidget {
  const HrAvatar({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? '?'
        : (parts.length == 1 ? parts.first.substring(0, 1) : '${parts.first[0]}${parts.last[0]}').toUpperCase();
    return Container(
      width: BackOfficeTokens.avatar,
      height: BackOfficeTokens.avatar,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: context.ext.accentSubtle, shape: BoxShape.circle),
      child: Text(initials, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.ext.onAccentSubtle)),
    );
  }
}

/// The staff cell: initials, name and role.
class _StaffCell extends StatelessWidget {
  const _StaffCell({required this.row, this.hours = true});

  final HrRosterRow row;
  final bool hours;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final role = row.staff.designation?.trim().isNotEmpty == true
        ? row.staff.designation!.trim()
        : hrRoleLabel(roleGroupOf(row.staff.roleKey));
    return Row(
      children: [
        HrAvatar(name: row.staff.name),
        SizedBox(width: t.spacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(row.staff.name,
                  key: ValueKey('hr-row-${row.staff.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                hours ? '$role · ${minutesAsHours(row.minutes)} h' : role,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: t.color.content.secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One shift as a block: the short times, coloured by the person's role. The
/// station shows after the times when there is one.
class HrShiftPill extends StatelessWidget {
  const HrShiftPill({super.key, required this.shift, required this.group, this.onTap, this.showStation = true});

  final HrShift shift;
  final HrRoleGroup group;
  final VoidCallback? onTap;
  final bool showStation;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = hrPillColors(context, hrRoleColor(group));
    final times = shortTimeRange(shift.startTime, shift.endTime);
    final station = shift.stationName;
    final text = !showStation || station == null || station.isEmpty ? times : '$times · $station';
    final long = '${shift.templateName ?? ''} ${timeRangeLabel(shift.startTime, shift.endTime)}'.trim();
    return Semantics(
      button: onTap != null,
      label: '${shift.staff.name} $long${station == null ? '' : ' $station'}',
      child: Tooltip(
        message: station == null || station.isEmpty ? long : '$long · $station',
        child: Material(
          color: c.bg,
          borderRadius: BorderRadius.circular(t.radius.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(t.radius.sm),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: BackOfficeTokens.shiftBlockHeight),
              padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(t.radius.sm),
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
      ),
    );
  }
}

/// A quiet "Off"; tapping it adds a shift for that day.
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
      borderRadius: BorderRadius.circular(t.radius.sm),
      onTap: canEdit ? () => onOpen(HrShiftTarget(staffId: staffId, date: date)) : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: BackOfficeTokens.shiftBlockHeight),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
        alignment: Alignment.centerLeft,
        child: Text(l.hr_off, style: TextStyle(fontSize: 12, color: t.color.content.muted)),
      ),
    );
  }
}

Widget _dayCell(HrRosterRow row, String date, bool canEdit, void Function(HrShiftTarget) onOpen,
    {bool showStation = true}) {
  final shifts = row.onDate(date);
  if (shifts.isEmpty) {
    return _OffCell(staffId: row.staff.id, date: date, canEdit: canEdit, onOpen: onOpen);
  }
  final group = roleGroupOf(row.staff.roleKey);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, s) in shifts.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
          child: HrShiftPill(
            key: ValueKey('hr-pill-${s.id}'),
            shift: s,
            group: group,
            showStation: showStation,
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

/// A day's labour cost and its share of forecast sales, with a warning above
/// [hrLabourWarnPercent].
class _LabourCell extends StatelessWidget {
  const _LabourCell({required this.day, this.inline = false});

  final HrRosterDay? day;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cost = day?.scheduledCost;
    final pct = labourPercent(cost, day?.forecastSales);
    final high = pct != null && pct > hrLabourWarnPercent;
    final costText = cost == null ? '—' : formatWire(cost);
    final pctText = pct == null ? 'no forecast' : '${pct.round()}%';
    final pctWidget = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (high) ...[
          Icon(Icons.warning_amber_rounded, size: 14, color: context.ext.onWarningSubtle),
          const SizedBox(width: 2),
        ],
        Flexible(
          child: Text(pctText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: high ? FontWeight.w700 : FontWeight.w400,
              color: high ? context.ext.onWarningSubtle : t.color.content.secondary,
            )),
        ),
      ],
    );
    if (inline) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Text(costText, style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
        Text(' · ', style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
        pctWidget,
      ]);
    }
    return Column(
      key: ValueKey('hr-labour-${day?.date}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(costText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        pctWidget,
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.roster, required this.dates, required this.canEdit, required this.onOpen});

  final HrRoster roster;
  final List<String> dates;
  final bool canEdit;
  final void Function(HrShiftTarget) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final head = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.color.content.secondary, letterSpacing: 0.4);
    final dayOf = {for (final d in roster.days) d.date: d};
    Widget cell(Widget child) => Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: t.spacing.xs / 2), child: child));
    final divider = Divider(color: t.color.border.standard, height: t.borderWidth.hairline, thickness: t.borderWidth.hairline);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        key: const ValueKey('hr-roster-grid'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            child: Row(
              children: [
                SizedBox(width: BackOfficeTokens.staffColumn, child: Text(l.hr_col_staff.toUpperCase(), style: head)),
                for (final d in dates) cell(Text(hrColumnLabel(d).toUpperCase(), style: head)),
                SizedBox(width: BackOfficeTokens.hoursColumn, child: Text(l.hr_col_hours.toUpperCase(), style: head, textAlign: TextAlign.end)),
              ],
            ),
          ),
          divider,
          for (final row in roster.staff) ...[
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: BackOfficeTokens.staffColumn, child: _StaffCell(row: row, hours: false)),
                  for (final d in dates) cell(_dayCell(row, d, canEdit, onOpen, showStation: false)),
                  SizedBox(
                    width: BackOfficeTokens.hoursColumn,
                    child: Align(alignment: Alignment.centerRight, child: _HoursCell(row: row)),
                  ),
                ],
              ),
            ),
            divider,
          ],
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            child: Row(
              key: const ValueKey('hr-labour-row'),
              children: [
                SizedBox(
                  width: BackOfficeTokens.staffColumn,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Labour cost', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text('% of forecast sales', style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
                    ],
                  ),
                ),
                for (final d in dates) cell(_LabourCell(day: dayOf[d])),
                const SizedBox(width: BackOfficeTokens.hoursColumn),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Phone layout: a strip of the week's days, then who works the picked day.
class _DayView extends ConsumerStatefulWidget {
  const _DayView({required this.roster, required this.dates, required this.canEdit, required this.onOpen});

  final HrRoster roster;
  final List<String> dates;
  final bool canEdit;
  final void Function(HrShiftTarget) onOpen;

  @override
  ConsumerState<_DayView> createState() => _DayViewState();
}

class _DayViewState extends ConsumerState<_DayView> {
  String? _day;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final today = dateToWire(ref.watch(hrClockProvider)());
    final day = _day != null && widget.dates.contains(_day)
        ? _day!
        : (widget.dates.contains(today) ? today : widget.dates.first);
    final rows = widget.roster.staff;
    final on = [for (final r in rows) if (r.onDate(day).isNotEmpty) r];
    final off = [for (final r in rows) if (r.onDate(day).isEmpty) r];
    final info = widget.roster.days.where((d) => d.date == day).firstOrNull;
    final parts = hrColumnLabel(day).split(' ');

    return Column(
      key: const ValueKey('hr-roster-cards'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final d in widget.dates)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.xs / 2),
                  child: _DayChip(
                    key: ValueKey('hr-day-$d'),
                    date: d,
                    selected: d == day,
                    onTap: () => setState(() => _day = d),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                '${parts.first} ${parts.length > 1 ? parts[1] : ''} · ${on.length} on shift',
                key: const ValueKey('hr-day-title'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            _LabourCell(day: info, inline: true),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        for (final row in [...on, ...off])
          Padding(
            padding: EdgeInsets.only(bottom: t.spacing.sm),
            child: Container(
              key: ValueKey('hr-card-${row.staff.id}'),
              padding: EdgeInsets.all(t.spacing.sm),
              decoration: BoxDecoration(
                color: context.pos.card,
                borderRadius: BorderRadius.circular(t.radius.md),
                border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
              ),
              child: Row(
                children: [
                  Expanded(child: _StaffCell(row: row)),
                  SizedBox(width: t.spacing.sm),
                  SizedBox(
                    width: BackOfficeTokens.dayShiftWidth,
                    child: _dayCell(row, day, widget.canEdit, widget.onOpen, showStation: false),
                  ),
                  Offstage(child: _HoursCell(row: row)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({super.key, required this.date, required this.selected, required this.onTap});

  final String date;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final parts = hrColumnLabel(date).split(' ');
    final fg = selected ? context.ext.onAccentSubtle : t.color.content.primary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? context.ext.accentSubtle : context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(t.radius.md),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: BackOfficeTokens.dayChipHeight),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(
                color: selected ? context.ext.accentSubtleBorder : context.pos.cardBorder,
                width: t.borderWidth.hairline,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(parts.first, style: TextStyle(fontSize: 11, color: fg)),
                Text(parts.length > 1 ? parts[1] : '', style: TextStyle(fontWeight: FontWeight.w700, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
