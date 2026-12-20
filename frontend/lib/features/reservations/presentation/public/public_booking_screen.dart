import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/public_booking_repository.dart';
import '../../domain/reservation_rules.dart';
import '../reservation_l10n.dart';
import '../slot_grid.dart';
import 'public_booking_controllers.dart';
import 'public_booking_widgets.dart';

/// Public booking page at `/book/:outletCode` (board `GuestBooking`): no staff
/// login. Date, guests and area give the slot grid (full slots struck out),
/// then name, mobile, occasion and WhatsApp consent. The booking is a request:
/// the venue confirms it. States: online booking off, slot just taken, too far
/// ahead, party too large.
class PublicBookingScreen extends ConsumerWidget {
  const PublicBookingScreen({super.key, required this.outletCode, this.onBooked});

  final String outletCode;

  /// Called with the new `publicToken`. Default: go to `/book/s/:publicToken`.
  final void Function(BuildContext context, String publicToken)? onBooked;

  static void _goStatus(BuildContext context, String token) => context.go('/book/s/$token');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = publicBookingControllerProvider(outletCode);
    final state = ref.watch(provider);
    final l = context.resL10n;
    final info = state.info;

    final Widget body;
    if (state.off) {
      body = PublicNotice(
        key: const Key('res-pub-off'),
        icon: Icons.event_busy_outlined,
        title: l.res_pub_off_title,
        body: l.res_pub_off_body,
      );
    } else if (info == null) {
      body = state.loading && !state.loadFailed
          ? const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          : PublicNotice(
              key: const Key('res-pub-load-failed'),
              icon: Icons.error_outline,
              tone: StatusTone.danger,
              title: state.offline ? l.res_err_network : l.res_err_generic,
              action: AppButton(
                key: const Key('res-pub-retry'),
                label: l.res_retry,
                icon: Icons.refresh,
                onPressed: () => ref.read(provider.notifier).refresh(),
              ),
            );
    } else {
      body = _BookingForm(
        outletCode: outletCode,
        info: info,
        onBooked: onBooked ?? _goStatus,
      );
    }
    return PublicBookingFrame(
      title: info?.outletName,
      subtitle: info != null && !state.off ? l.res_pub_title : null,
      child: body,
    );
  }
}

enum _Problem { name, phone, slot, consent }

class _BookingForm extends ConsumerStatefulWidget {
  const _BookingForm({required this.outletCode, required this.info, required this.onBooked});

  final String outletCode;
  final PublicBookingInfo info;
  final void Function(BuildContext context, String publicToken) onBooked;

  @override
  ConsumerState<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends ConsumerState<_BookingForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  late DateTime _date = dateOnly(DateTime.now());
  int _party = 2;
  String _area = '';
  String _occasion = '';
  DateTime? _slot;
  bool _consent = false;

  /// Errors show after the first tap on "Request booking", then follow edits.
  bool _attempted = false;
  String? _message;
  StatusTone _messageTone = StatusTone.danger;
  String? _serverPhoneError;

  @override
  void initState() {
    super.initState();
    // The first load asked for two guests; a venue that allows one at most
    // starts there instead.
    if (widget.info.maxPartyOnline < 2) _party = 1;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  PublicBookingController get _controller =>
      ref.read(publicBookingControllerProvider(widget.outletCode).notifier);

  /// The chosen slot if it is still on the grid and free.
  DateTime? get _effectiveSlot {
    final s = _slot;
    if (s == null) return null;
    for (final o in widget.info.slots) {
      if (o.start.isAtSameMomentAs(s)) return o.available ? s : null;
    }
    return null;
  }

  List<_Problem> get _problems => [
        if (_name.text.trim().isEmpty) _Problem.name,
        if (!isValidMobileNumber(_phone.text)) _Problem.phone,
        if (_effectiveSlot == null) _Problem.slot,
        if (!_consent) _Problem.consent,
      ];

  void _reload() {
    setState(() {
      _message = null;
      _slot = null;
    });
    _controller.load(date: _date, partySize: _party, areaId: _area.isEmpty ? null : _area);
  }

  Future<void> _pickBigParty(int from, int to) async {
    final l = context.resL10n;
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (var n = from; n <= to; n++)
            ListTile(
              key: Key('res-pub-party-option-$n'),
              title: Text(l.res_pub_party_option(n)),
              selected: _party == n,
              onTap: () => Navigator.of(context).pop(n),
            ),
        ]),
      ),
    );
    if (picked == null || !mounted) return;
    _party = picked;
    _reload();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today,
      lastDate: today.add(Duration(days: widget.info.maxDaysAhead)),
    );
    if (picked == null || !mounted) return;
    _date = dateOnly(picked);
    _reload();
  }

  String _problemText(_Problem p, AppLocalizations l) => switch (p) {
        _Problem.name => l.res_pub_err_name,
        _Problem.phone => l.res_pub_err_phone,
        _Problem.slot => l.res_pub_err_slot,
        _Problem.consent => l.res_pub_err_consent,
      };

  Future<void> _submit() async {
    setState(() {
      _attempted = true;
      _message = null;
      _serverPhoneError = null;
    });
    final slot = _effectiveSlot;
    if (_problems.isNotEmpty || slot == null) return;
    final l = context.resL10n;
    final outcome = await _controller.book(
      guestName: _name.text,
      phone: mobileDigits(_phone.text),
      partySize: _party,
      startAt: slot,
      areaId: _area.isEmpty ? null : _area,
      occasion: _occasion.isEmpty ? null : _occasion,
    );
    if (!mounted) return;
    final result = outcome.result;
    if (result != null) {
      widget.onBooked(context, result.publicToken);
      return;
    }
    setState(() {
      _messageTone = StatusTone.danger;
      switch (outcome.failure!) {
        case BookFailure.slotUnavailable:
          _slot = null;
          _messageTone = StatusTone.warning;
          _message = l.res_err_slot_unavailable;
        case BookFailure.partyTooLarge:
          _message = l.res_err_party_too_large;
        case BookFailure.tooFarAhead:
          _message = l.res_err_too_far_ahead;
        case BookFailure.phoneInvalid:
          _serverPhoneError = l.res_pub_err_phone;
        case BookFailure.consentRequired:
          _consent = false;
        case BookFailure.limit:
          _message = l.res_err_booking_limit;
        case BookFailure.offline:
          _message = l.res_err_network;
        case BookFailure.onlineOff:
          break; // the page swaps to the "booking off" notice
        case BookFailure.other:
          _message = l.res_err_generic;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    final t = context.tokens;
    final ext = context.ext;
    final text = Theme.of(context).textTheme;
    final info = widget.info;
    final submitting = ref.watch(publicBookingControllerProvider(widget.outletCode)).submitting;
    final problems = _attempted ? _problems : const <_Problem>[];
    final slot = _effectiveSlot;
    final maxParty = info.maxPartyOnline < 1 ? 1 : info.maxPartyOnline;
    final party = _party > maxParty ? maxParty : _party;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problems.isNotEmpty) ...[
          Container(
            key: const Key('res-pub-errors'),
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              color: ext.dangerSubtle,
              borderRadius: BorderRadius.circular(t.radius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.res_pub_fix_things(problems.length),
                  style: publicText(context, t.typography.body, ext.onDangerSubtle, weight: FontWeight.w700),
                ),
                for (final p in problems)
                  Padding(
                    padding: EdgeInsets.only(top: t.spacing.xs),
                    child: Text(
                      _problemText(p, l),
                      style: publicText(context, t.typography.body, ext.onDangerSubtle),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.md),
        ],
        if (_message != null) ...[
          InlineAlert(key: const Key('res-pub-error'), message: _message!, tone: _messageTone),
          SizedBox(height: t.spacing.md),
        ],
        Text(l.res_pub_date, style: text.labelLarge),
        SizedBox(height: t.spacing.xs + 2),
        _DateStrip(
          selected: _date,
          days: info.maxDaysAhead,
          onPick: (d) {
            _date = d;
            _reload();
          },
          onMore: _pickDate,
        ),
        SizedBox(height: t.spacing.md),
        Text(l.res_pub_guests, style: text.labelLarge),
        SizedBox(height: t.spacing.xs + 2),
        LayoutBuilder(builder: (context, box) {
          // As many 1, 2, 3… buttons as fit; bigger parties pick from "More".
          final fit = (box.maxWidth / (GuestTokens.minSegment * 1.4)).floor() - 2;
          final buttons = fit.clamp(4, GuestTokens.partyButtons);
          final shown = maxParty > buttons ? buttons : maxParty;
          final more = party > shown;
          return AppSegmentedBar(
            key: const Key('res-pub-party'),
            maxWidth: double.infinity,
            minSegmentWidth: GuestTokens.minSegment,
            segments: [
              for (var n = 1; n <= shown; n++)
                AppSegment(
                  key: Key('res-pub-party-$n'),
                  label: '$n',
                  selected: party == n,
                  onTap: () {
                    _party = n;
                    _reload();
                  },
                ),
              if (maxParty > shown)
                AppSegment(
                  key: const Key('res-pub-party-more'),
                  label: more ? '$party' : '${shown + 1}+',
                  icon: Icons.expand_more,
                  selected: more,
                  onTap: () => _pickBigParty(shown + 1, maxParty),
                ),
            ],
          );
        }),
        if (info.areas.isNotEmpty) ...[
          SizedBox(height: t.spacing.md),
          Text(l.res_form_area, style: text.labelLarge),
          SizedBox(height: t.spacing.xs + 2),
          AppSegmentedBar(
            key: const Key('res-pub-area'),
            maxWidth: double.infinity,
            minSegmentWidth: GuestTokens.areaSegment,
            segments: [
              for (final (id, name) in [('', l.res_area_any), for (final a in info.areas) (a.id, a.name)])
                AppSegment(
                  key: Key('res-pub-area-${id.isEmpty ? 'any' : id}'),
                  label: name,
                  selected: (info.areas.any((a) => a.id == _area) ? _area : '') == id,
                  onTap: () {
                    _area = id;
                    _reload();
                  },
                ),
            ],
          ),
        ],
        SizedBox(height: t.spacing.md),
        Text('${l.res_form_time} · ${reservationDayLabel(_date)}', style: text.labelLarge),
        SizedBox(height: t.spacing.sm),
        if (info.slots.isEmpty)
          Text(
            l.res_pub_no_slots,
            key: const Key('res-pub-no-slots'),
            style: publicText(context, t.typography.body, t.color.content.secondary),
          )
        else
          SlotGrid(
            keyPrefix: 'res-pub-slot',
            slots: [for (final s in info.slots) SlotOption(start: s.start, available: s.available)],
            selected: slot,
            onSelect: (s) => setState(() {
              _slot = s;
              _message = null;
            }),
          ),
        SizedBox(height: t.spacing.xs + 2),
        Text(
          l.res_pub_slots_hint,
          style: publicText(context, t.typography.caption, t.color.content.secondary),
        ),
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const Key('res-pub-name'),
          label: l.res_pub_name,
          controller: _name,
          errorText: problems.contains(_Problem.name) ? l.res_pub_err_name : null,
          autofillHints: const [AutofillHints.name],
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const Key('res-pub-phone'),
          label: l.res_pub_phone,
          controller: _phone,
          errorText: problems.contains(_Problem.phone) ? l.res_pub_err_phone : _serverPhoneError,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          prefix: const Padding(padding: EdgeInsets.only(left: 12, right: 4), child: Text('+91')),
          onChanged: (_) => setState(() => _serverPhoneError = null),
        ),
        SizedBox(height: t.spacing.md),
        AppSelect<String>(
          key: const Key('res-pub-occasion'),
          label: l.res_pub_occasion,
          value: _occasion,
          items: [
            AppSelectItem('', l.res_pub_occ_none),
            AppSelectItem('Birthday', l.res_pub_occ_birthday),
            AppSelectItem('Anniversary', l.res_pub_occ_anniversary),
            AppSelectItem('Celebration', l.res_pub_occ_celebration),
          ],
          onChanged: (v) => setState(() => _occasion = v ?? ''),
        ),
        SizedBox(height: t.spacing.md),
        InkWell(
          key: const Key('res-pub-consent'),
          onTap: () => setState(() => _consent = !_consent),
          borderRadius: BorderRadius.circular(t.radius.md),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm + 2),
            decoration: BoxDecoration(
              color: problems.contains(_Problem.consent) ? ext.dangerSubtle : null,
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v ?? false),
                  activeColor: t.color.background.accent,
                  checkColor: t.color.content.onAccent,
                ),
                SizedBox(width: t.spacing.xs),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      l.res_pub_consent,
                      style: publicText(context, t.typography.body, t.color.content.primary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: t.spacing.lg),
        AppButton(
          key: const Key('res-pub-book'),
          label: slot == null
              ? l.res_pub_book
              : '${l.res_pub_book} · ${reservationDayLabel(_date)}, ${_timeLabel(slot)}, ${l.res_pub_party_option(party)}',
          variant: AppButtonVariant.primary,
          loading: submitting,
          // Like the host form: once errors are showing the button stays off
          // until they are fixed.
          onPressed: _attempted && _problems.isNotEmpty ? null : _submit,
        ),
        SizedBox(height: t.spacing.sm),
        if (info.needsDeposit)
          Text(
            l.res_pub_deposit_note(rupees(info.depositRequired)),
            key: const Key('res-pub-deposit-note'),
            style: publicText(context, t.typography.caption, t.color.content.secondary),
          ),
        if (info.freeCancelHoursBefore > 0)
          Text(
            l.res_pub_free_cancel(info.freeCancelHoursBefore),
            key: const Key('res-pub-free-cancel'),
            style: publicText(context, t.typography.caption, t.color.content.secondary),
          ),
        SizedBox(height: t.spacing.md),
        PublicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.res_pub_good_to_know, style: text.titleSmall),
              SizedBox(height: t.spacing.xs),
              Text(
                l.res_pub_group_note(info.maxPartyOnline),
                style: publicText(context, t.typography.body, t.color.content.secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _timeLabel(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'am' : 'pm'}';
}

/// The next days as tappable chips ("Today 19", "Sat 20" …), then a calendar
/// button for dates further out.
class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.selected, required this.days, required this.onPick, required this.onMore});

  final DateTime selected;
  final int days;
  final ValueChanged<DateTime> onPick;
  final VoidCallback onMore;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final today = dateOnly(DateTime.now());
    final count = (days + 1).clamp(1, GuestTokens.dateChips);
    final dates = [for (var i = 0; i < count; i++) today.add(Duration(days: i))];
    final pickedOutside = !dates.any((d) => d == selected);
    Widget chip(DateTime d) {
      final on = d == selected;
      final fg = on ? context.ext.onAccentSubtle : t.color.content.primary;
      return Padding(
        padding: EdgeInsets.only(right: t.spacing.sm),
        child: Material(
          color: on ? context.ext.accentSubtle : context.pos.card,
          borderRadius: BorderRadius.circular(t.radius.md),
          child: InkWell(
            key: Key('res-pub-day-${d.year}-${d.month}-${d.day}'),
            borderRadius: BorderRadius.circular(t.radius.md),
            onTap: () => onPick(d),
            child: Container(
              width: GuestTokens.dateChipWidth,
              height: GuestTokens.dateChipHeight,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(t.radius.md),
                border: Border.all(
                  color: on ? context.ext.accentSubtleBorder : context.pos.cardBorder,
                  width: t.borderWidth.hairline,
                ),
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(d == today ? 'Today' : _weekdays[d.weekday - 1],
                    style: TextStyle(fontSize: t.typography.caption.size, color: fg)),
                Text('${d.day}', style: TextStyle(fontSize: t.typography.title.size, fontWeight: FontWeight.w700, color: fg)),
              ])),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      key: const Key('res-pub-date'),
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final d in dates) chip(d),
        if (days + 1 > count)
          AppButton(
            key: const Key('res-pub-date-more'),
            label: pickedOutside ? reservationDayLabel(selected) : 'More dates',
            icon: Icons.calendar_today_outlined,
            onPressed: onMore,
          ),
      ]),
    );
  }
}
