import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/reservation_models.dart';
import '../data/reservation_providers.dart';
import '../data/reservations_repository.dart';
import 'reservation_l10n.dart';

/// `/settings/reservations`: Settings > Reservations. Every field of
/// `ReservationConfigValue` (PLAN 2.2) with an opening-hours editor. Needs
/// `admin.settings`; EDIT to save.
class ReservationSettingsScreen extends ConsumerWidget {
  const ReservationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.resL10n;
    final canView = can(ref, Perm.adminSettings, AccessLevel.view);
    final canEdit = can(ref, Perm.adminSettings, AccessLevel.edit);
    final config = ref.watch(reservationConfigProvider);
    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: l.res_settings_title, breadcrumb: l.res_settings_breadcrumb),
            SizedBox(height: t.spacing.sm),
            Expanded(
              child: !canView
                  ? EmptyState(title: l.res_settings_no_access)
                  : config.when(
                      loading: () => const DelayedSkeleton(child: SkeletonList()),
                      error: (e, _) => ErrorState(
                        message: reservationErrorMessage(l, e),
                        onRetry: () => ref.invalidate(reservationConfigProvider),
                      ),
                      data: (c) => ReservationSettingsForm(initial: c, canEdit: canEdit),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A whole-number field of the config: JSON [key], bounds and label.
class _IntSpec {
  const _IntSpec(this.key, this.min, this.max);

  final String key;
  final int min;
  final int max;
}

const _specs = <_IntSpec>[
  _IntSpec('durationMinutes', 30, 360),
  _IntSpec('holdMinutes', 0, 240),
  _IntSpec('autoNoShowAfterMinutes', 0, 480),
  _IntSpec('reserveTableBeforeMinutes', 0, 240),
  _IntSpec('protectForWalkInMinutes', 0, 480),
  _IntSpec('lastBookingBeforeCloseMinutes', 0, 360),
  _IntSpec('maxPartyOnline', 1, 50),
  _IntSpec('maxDaysAhead', 1, 365),
  _IntSpec('depositFromParty', 0, 50),
  _IntSpec('depositPerPerson', 0, 100000),
  _IntSpec('reminderHoursBefore', 0, 72),
  _IntSpec('freeCancelHoursBefore', 0, 72),
];

/// Weekdays in display order (Monday first); the wire value of Sunday is 0.
const _weekOrder = [1, 2, 3, 4, 5, 6, 0];

String _two(int n) => n.toString().padLeft(2, '0');

String _timeText(TimeOfDay t) => '${_two(t.hour)}:${_two(t.minute)}';

TimeOfDay _parseTime(String text) {
  final parts = text.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return TimeOfDay(hour: h.clamp(0, 23).toInt(), minute: m.clamp(0, 59).toInt());
}

class ReservationSettingsForm extends ConsumerStatefulWidget {
  const ReservationSettingsForm({super.key, required this.initial, this.canEdit = true});

  final ReservationConfig initial;
  final bool canEdit;

  @override
  ConsumerState<ReservationSettingsForm> createState() => _ReservationSettingsFormState();
}

class _ReservationSettingsFormState extends ConsumerState<ReservationSettingsForm> {
  late ReservationConfig _c = widget.initial;
  late ReservationConfig _saved = widget.initial;
  late final Map<String, TextEditingController> _ctl = {
    for (final s in _specs) s.key: TextEditingController(text: '${_valueOf(widget.initial, s.key)}'),
  };
  final Map<String, String?> _errors = {};
  String? _hoursError;
  String? _formError;
  bool _saving = false;

  static int _valueOf(ReservationConfig c, String key) => (c.toJson()[key] as num).toInt();

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(ReservationConfig c) => setState(() {
        _c = c;
        _formError = null;
      });

  void _cancel() => setState(() {
        _c = _saved;
        for (final s in _specs) {
          _ctl[s.key]!.text = '${_valueOf(_saved, s.key)}';
        }
        _errors.clear();
        _hoursError = null;
        _formError = null;
      });

  bool _validate() {
    final l = context.resL10n;
    final values = <String, int?>{
      for (final s in _specs) s.key: int.tryParse(_ctl[s.key]!.text.trim()),
    };
    final errors = <String, String?>{};
    for (final s in _specs) {
      final v = values[s.key];
      errors[s.key] = v == null || v < s.min || v > s.max ? l.res_set_err_range(s.min, s.max) : null;
    }
    final hold = values['holdMinutes'];
    final auto = values['autoNoShowAfterMinutes'];
    if (errors['autoNoShowAfterMinutes'] == null &&
        auto != null &&
        auto != 0 &&
        hold != null &&
        auto < hold) {
      errors['autoNoShowAfterMinutes'] = l.res_set_err_auto;
    }
    final badHours = _c.openingHours.any((h) => h.open == h.close);
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _hoursError = badHours ? l.res_set_err_hours : null;
    });
    return errors.values.every((e) => e == null) && !badHours;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    final l = context.resL10n;
    final json = {
      ..._c.toJson(),
      for (final s in _specs) s.key: int.parse(_ctl[s.key]!.text.trim()),
    };
    final next = ReservationConfig.fromJson(json);
    setState(() => _saving = true);
    try {
      final saved = await ref.read(reservationsRepositoryProvider).saveConfig(next);
      if (!mounted) return;
      setState(() => _saved = _c = saved);
      ref.invalidate(reservationConfigProvider);
      showAppToast(context, l.res_settings_saved);
    } catch (e) {
      if (mounted) setState(() => _formError = reservationErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _int(String key, String label, String hint) => Padding(
        padding: EdgeInsets.only(top: context.tokens.spacing.sm + 4),
        child: AppTextField(
          key: ValueKey('rset-$key'),
          label: label,
          helperText: hint,
          controller: _ctl[key],
          errorText: _errors[key],
          keyboardType: TextInputType.number,
        ),
      );

  OpeningHours? _hoursFor(int day) {
    for (final h in _c.openingHours) {
      if (h.day == day) return h;
    }
    return null;
  }

  void _setHours(int day, OpeningHours? hours) {
    final next = [
      for (final h in _c.openingHours)
        if (h.day != day) h,
      if (hours != null) hours,
    ]..sort((a, b) => a.day.compareTo(b.day));
    setState(() {
      _c = _c.copyWith(openingHours: next);
      _hoursError = null;
      _formError = null;
    });
  }

  Future<void> _pickTime(int day, {required bool open}) async {
    final h = _hoursFor(day);
    if (h == null) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTime(open ? h.open : h.close),
    );
    if (picked == null || !mounted) return;
    _setHours(day, open ? h.copyWith(open: _timeText(picked)) : h.copyWith(close: _timeText(picked)));
  }

  String _dayName(AppLocalizations l, int day) => switch (day) {
        1 => l.res_day_mon,
        2 => l.res_day_tue,
        3 => l.res_day_wed,
        4 => l.res_day_thu,
        5 => l.res_day_fri,
        6 => l.res_day_sat,
        _ => l.res_day_sun,
      };

  Widget _hoursEditor(AppLocalizations l, bool edit) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in _weekOrder)
          Builder(builder: (context) {
            final h = _hoursFor(day);
            return Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
              child: Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 56,
                    child: Text(_dayName(l, day), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  Switch(
                    key: ValueKey('rset-hours-on-$day'),
                    value: h != null,
                    onChanged: edit
                        ? (on) => _setHours(
                              day,
                              on ? OpeningHours(day: day, open: '18:00', close: '01:00') : null,
                            )
                        : null,
                  ),
                  if (h == null)
                    Text(l.res_set_hours_closed, style: text.bodySmall)
                  else ...[
                    AppButton(
                      key: ValueKey('rset-hours-open-$day'),
                      label: l.res_set_hours_open(h.open),
                      size: AppControlSize.sm,
                      onPressed: edit ? () => _pickTime(day, open: true) : null,
                    ),
                    AppButton(
                      key: ValueKey('rset-hours-close-$day'),
                      label: l.res_set_hours_close(h.close),
                      size: AppControlSize.sm,
                      onPressed: edit ? () => _pickTime(day, open: false) : null,
                    ),
                    if (h.afterMidnight) Text(l.res_set_hours_next_day, style: text.bodySmall),
                  ],
                ],
              ),
            );
          }),
        if (_hoursError != null)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.xs),
            child: Text(
              _hoursError!,
              key: const ValueKey('rset-hours-error'),
              style: text.bodySmall?.copyWith(color: t.color.content.danger),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.resL10n;
    final edit = widget.canEdit && !_saving;

    final cards = <Widget>[
      _Section(
        title: l.res_set_section_booking,
        child: Column(
          children: [
            _ToggleRow(
              key: const ValueKey('rset-enabled'),
              title: l.res_set_enabled,
              subtitle: l.res_set_enabled_hint,
              value: _c.enabled,
              onChanged: edit ? (v) => _set(_c.copyWith(enabled: v)) : null,
            ),
            _ToggleRow(
              key: const ValueKey('rset-online'),
              title: l.res_set_online,
              subtitle: l.res_set_online_hint,
              value: _c.onlineBooking,
              onChanged: edit ? (v) => _set(_c.copyWith(onlineBooking: v)) : null,
            ),
          ],
        ),
      ),
      _Section(
        title: l.res_set_section_slots,
        subtitle: l.res_set_section_slots_hint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSelect<int>(
              key: const ValueKey('rset-slotMinutes'),
              label: l.res_set_slot,
              value: const [15, 30, 60].contains(_c.slotMinutes) ? _c.slotMinutes : 30,
              items: [
                for (final m in const [15, 30, 60]) AppSelectItem(m, l.res_set_minutes(m)),
              ],
              onChanged: edit ? (v) => _set(_c.copyWith(slotMinutes: v ?? 30)) : (_) {},
            ),
            _int('durationMinutes', l.res_set_duration, l.res_set_duration_hint),
            _int('holdMinutes', l.res_set_hold, l.res_set_hold_hint),
            _int('autoNoShowAfterMinutes', l.res_set_auto, l.res_set_auto_hint),
            _int('reserveTableBeforeMinutes', l.res_set_reserve_before, l.res_set_reserve_before_hint),
            _int('protectForWalkInMinutes', l.res_set_protect, l.res_set_protect_hint),
          ],
        ),
      ),
      _Section(
        title: l.res_set_section_hours,
        subtitle: l.res_set_section_hours_hint,
        child: _hoursEditor(l, edit),
      ),
      _Section(
        title: l.res_set_section_online,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _int('lastBookingBeforeCloseMinutes', l.res_set_last_booking, l.res_set_last_booking_hint),
            _int('maxPartyOnline', l.res_set_max_party, l.res_set_max_party_hint),
            _int('maxDaysAhead', l.res_set_max_days, l.res_set_max_days_hint),
            _int('freeCancelHoursBefore', l.res_set_free_cancel, l.res_set_free_cancel_hint),
          ],
        ),
      ),
      _Section(
        title: l.res_set_section_deposit,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _int('depositFromParty', l.res_set_deposit_from, l.res_set_deposit_from_hint),
            _int('depositPerPerson', l.res_set_deposit_per, l.res_set_deposit_per_hint),
            _int('reminderHoursBefore', l.res_set_reminder, l.res_set_reminder_hint),
          ],
        ),
      ),
    ];

    return ListView(
      children: [
        LayoutBuilder(builder: (context, c) {
          if (c.maxWidth < 760) {
            return Column(children: [
              for (final card in cards) ...[card, SizedBox(height: t.spacing.md)],
            ]);
          }
          final half = (c.maxWidth - t.spacing.md) / 2;
          return Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            children: [for (final card in cards) SizedBox(width: half.floorToDouble(), child: card)],
          );
        }),
        if (_formError != null) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(key: const ValueKey('rset-error'), message: _formError!),
        ],
        SizedBox(height: t.spacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              key: const ValueKey('rset-cancel'),
              label: l.res_form_cancel,
              onPressed: edit ? _cancel : null,
            ),
            SizedBox(width: t.spacing.sm),
            AppButton(
              key: const ValueKey('rset-save'),
              label: l.res_settings_save,
              variant: AppButtonVariant.primary,
              loading: _saving,
              onPressed: widget.canEdit && !_saving ? _save : null,
            ),
          ],
        ),
        SizedBox(height: t.spacing.md),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.child, required this.title, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.titleMedium),
          if (subtitle != null)
            Text(subtitle!, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.sm),
          child,
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text(subtitle, style: text.bodySmall),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
