import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/theme_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';

/// "/o/MAIN", with the site's origin in front when running on the web.
String publicOrderUrl(String outletCode) {
  final base = Uri.base;
  final path = '/o/$outletCode';
  if (base.scheme == 'http' || base.scheme == 'https') return '${base.origin}$path';
  return path;
}

class _HourRow {
  _HourRow(this.day, {this.on = false, String open = '11:00', String close = '23:00'})
      : open = TextEditingController(text: open),
        close = TextEditingController(text: close);

  final int day;
  bool on;
  final TextEditingController open;
  final TextEditingController close;

  void dispose() {
    open.dispose();
    close.dispose();
  }
}

/// Everything one channel can be set to: availability, accept rules, prices, opening hours, pause,
/// and for own ordering the pickup and delivery rules and the public link. Saved with one button.
/// Key prefix: `onl-set-<kind lower case>`.
class OnlineChannelCard extends ConsumerStatefulWidget {
  const OnlineChannelCard({super.key, required this.channel, required this.outletCode, required this.canEdit});

  final OnlineChannel channel;
  final String outletCode;
  final bool canEdit;

  @override
  ConsumerState<OnlineChannelCard> createState() => _OnlineChannelCardState();
}

class _OnlineChannelCardState extends ConsumerState<OnlineChannelCard> {
  late bool _enabled;
  late String _provider;
  late bool _autoAccept;
  String? _autoUserId;
  late bool _autoReady;
  late bool _pickup;
  late bool _delivery;
  late bool _customHours;
  late String _rounding;
  late final List<String> _pins;
  late final List<_HourRow> _hours;
  late final TextEditingController _storeRef;
  late final TextEditingController _acceptMinutes;
  late final TextEditingController _prep;
  late final TextEditingController _markup;
  late final TextEditingController _fee;
  late final TextEditingController _freeAbove;
  late final TextEditingController _minOrder;
  late final TextEditingController _packaging;
  late final TextEditingController _deliveryMinutes;
  late final TextEditingController _scheduleDays;
  final _pinInput = TextEditingController();
  Map<String, String> _errors = const {};
  String? _pinError;
  String? _apiError;
  bool _saving = false;

  OnlineChannel get _c => widget.channel;
  String get _p => 'onl-set-${_c.kind.toLowerCase()}';

  @override
  void initState() {
    super.initState();
    final c = _c;
    _enabled = c.enabled;
    _provider = c.provider == ChannelProviders.none ? ChannelProviders.mock : c.provider;
    _autoAccept = c.autoAccept;
    _autoUserId = c.autoAcceptUserId;
    _autoReady = c.autoReadyOnBump;
    _pickup = c.pickupEnabled;
    _delivery = c.deliveryEnabled;
    _rounding = channelRoundings.contains(c.priceRounding) ? c.priceRounding : 'NONE';
    _pins = [...c.deliveryPincodes];
    _customHours = c.hours != null;
    _hours = [
      for (final d in const [1, 2, 3, 4, 5, 6, 0])
        () {
          final windows = (c.hours ?? const <OpeningHour>[]).where((h) => h.day == d);
          final w = windows.isEmpty ? null : windows.first;
          return _HourRow(d, on: w != null, open: w?.open ?? '11:00', close: w?.close ?? '23:00');
        }(),
    ];
    _storeRef = TextEditingController(text: c.storeRefId ?? '');
    _acceptMinutes = TextEditingController(text: '${(c.acceptWithinSec / 60).ceil()}');
    _prep = TextEditingController(text: '${c.prepMinutes}');
    _markup = TextEditingController(text: _plain(c.priceMarkupPercent));
    _fee = TextEditingController(text: _plain(c.deliveryFee));
    _freeAbove = TextEditingController(text: c.freeDeliveryAbove == null ? '' : _plain(c.freeDeliveryAbove!));
    _minOrder = TextEditingController(text: _plain(c.minOrder));
    _packaging = TextEditingController(text: _plain(c.packagingCharge));
    _deliveryMinutes = TextEditingController(text: '${c.deliveryMinutes}');
    _scheduleDays = TextEditingController(text: '${c.scheduleDays}');
  }

  /// "10.00" as "10", "7.50" as "7.5".
  static String _plain(String v) {
    final n = double.tryParse(v);
    if (n == null) return v;
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  @override
  void dispose() {
    for (final h in _hours) {
      h.dispose();
    }
    for (final c in [
      _storeRef, _acceptMinutes, _prep, _markup, _fee, _freeAbove, _minOrder, _packaging, _deliveryMinutes, _scheduleDays, _pinInput,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // --- pincodes ---------------------------------------------------------------

  void _addPin() {
    final l = context.onlL10n;
    final text = _pinInput.text.trim();
    if (text.isEmpty) return;
    if (!isPincode(text)) {
      setState(() => _pinError = l.onl_set_pincode_invalid);
      return;
    }
    setState(() {
      if (!_pins.contains(text)) _pins.add(text);
      _pinInput.clear();
      _pinError = null;
      _errors = {..._errors}..remove('pins');
    });
  }

  // --- save -------------------------------------------------------------------

  /// Checks the form, fills the field errors, and returns the PATCH body, or null when something is wrong.
  Map<String, dynamic>? _build() {
    final l = context.onlL10n;
    final errors = <String, String>{};
    final own = _c.isOwn;

    final accept = wholeIn(_acceptMinutes.text, 1, 60);
    if (accept == null) errors['accept'] = l.onl_set_err_minutes(1, 60);
    final prep = wholeIn(_prep.text, 1, 240);
    if (prep == null) errors['prep'] = l.onl_set_err_minutes(1, 240);
    final markup = markupWire(_markup.text);
    if (markup == null) errors['markup'] = l.onl_set_err_percent;
    if (_autoAccept && _autoUserId == null) errors['auto-user'] = l.onl_set_auto_user_required;

    List<Map<String, dynamic>>? hours;
    if (_customHours) {
      hours = [];
      for (final h in _hours) {
        if (!h.on) continue;
        if (!isHhmm(h.open.text) || !isHhmm(h.close.text)) {
          errors['hours-${h.day}'] = l.onl_set_err_time;
        } else {
          hours.add(OpeningHour(day: h.day, open: h.open.text.trim(), close: h.close.text.trim()).toJson());
        }
      }
    }

    int? deliveryMinutes;
    int? scheduleDays;
    if (own) {
      if (!isMoney(_fee.text)) errors['fee'] = l.onl_set_err_amount;
      if (_freeAbove.text.trim().isNotEmpty && !isMoney(_freeAbove.text)) errors['free-above'] = l.onl_set_err_amount;
      if (!isMoney(_minOrder.text)) errors['min-order'] = l.onl_set_err_amount;
      if (!isMoney(_packaging.text)) errors['packaging'] = l.onl_set_err_amount;
      deliveryMinutes = wholeIn(_deliveryMinutes.text, 1, 240);
      if (deliveryMinutes == null) errors['delivery-min'] = l.onl_set_err_minutes(1, 240);
      scheduleDays = wholeIn(_scheduleDays.text, 0, 14);
      if (scheduleDays == null) errors['schedule-days'] = l.onl_set_err_days;
      if (_delivery && _pins.isEmpty) errors['pins'] = l.onl_set_pins_required;
      if (!_pickup && !_delivery) errors['modes'] = l.onl_set_modes_required;
    }

    setState(() {
      _errors = errors;
      _apiError = null;
    });
    if (errors.isNotEmpty) return null;

    String money(String s) => paiseText(paise(s)!);
    return {
      'enabled': _enabled,
      if (!own) 'provider': _provider,
      if (!own) 'storeRefId': _storeRef.text.trim().isEmpty ? null : _storeRef.text.trim(),
      'autoAccept': _autoAccept,
      'autoAcceptUserId': _autoAccept ? _autoUserId : null,
      'acceptWithinSec': accept! * 60,
      'prepMinutes': prep,
      'autoReadyOnBump': _autoReady,
      'priceMarkupPercent': markup,
      'priceRounding': _rounding,
      'hours': hours,
      if (own) ...{
        'pickupEnabled': _pickup,
        'deliveryEnabled': _delivery,
        'deliveryPincodes': _pins,
        'deliveryFee': money(_fee.text),
        'freeDeliveryAbove': _freeAbove.text.trim().isEmpty ? null : money(_freeAbove.text),
        'minOrder': money(_minOrder.text),
        'packagingCharge': money(_packaging.text),
        'deliveryMinutes': deliveryMinutes,
        'scheduleDays': scheduleDays,
      },
    };
  }

  Future<void> _save() async {
    final l = context.onlL10n;
    final body = _build();
    if (body == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(onlineRepositoryProvider).updateChannel(_c.id, body);
      ref.invalidate(onlineChannelsProvider);
      if (mounted) showAppToast(context, l.onl_set_saved(onlKindLabel(l, _c.kind)));
    } catch (e) {
      if (mounted) setState(() => _apiError = onlErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pause(int minutes) async {
    final l = context.onlL10n;
    try {
      await ref.read(onlineRepositoryProvider).pause(_c.id, minutes);
      ref.invalidate(onlineChannelsProvider);
      if (mounted) showAppToast(context, l.onl_set_paused(minutes));
    } catch (e) {
      if (mounted) setState(() => _apiError = onlErrorMessage(l, e));
    }
  }

  Future<void> _resume() async {
    final l = context.onlL10n;
    try {
      await ref.read(onlineRepositoryProvider).resume(_c.id);
      ref.invalidate(onlineChannelsProvider);
      if (mounted) showAppToast(context, l.onl_set_resumed);
    } catch (e) {
      if (mounted) setState(() => _apiError = onlErrorMessage(l, e));
    }
  }

  Future<void> _copyLink(String url) async {
    final l = context.onlL10n;
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      // No clipboard on this device: the link stays on screen to copy by hand.
    }
    if (mounted) showAppToast(context, l.onl_copied);
  }

  // --- build ------------------------------------------------------------------

  Widget _switch(String key, String title, bool value, ValueChanged<bool> onChanged, {String? subtitle}) => Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: ValueKey('$_p-$key'),
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          value: value,
          onChanged: widget.canEdit ? onChanged : null,
        ),
      );

  Widget _field(String key, String label, TextEditingController c,
      {String? error, String? helper, String? hint, bool number = true, Widget? prefix}) {
    return AppTextField(
      key: ValueKey('$_p-$key'),
      label: label,
      controller: c,
      hint: hint,
      helperText: helper,
      errorText: error,
      prefix: prefix,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
      onChanged: (_) => setState(() => _errors = {..._errors}..remove(key)),
    );
  }

  Widget _row(List<Widget> children) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.md),
      child: Wrap(
        spacing: t.spacing.md,
        runSpacing: t.spacing.md,
        children: [for (final c in children) SizedBox(width: 220, child: c)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final c = _c;
    final own = c.isOwn;
    final users = ref.watch(onlineUsersProvider).valueOrNull ?? const <OnlineUserRef>[];
    final now = ref.watch(onlineClockProvider)();
    final paused = c.pausedAt(now);
    const rupee = Padding(padding: EdgeInsets.only(left: 12), child: Text('₹'));

    return AppCard(
      key: ValueKey('$_p-card'),
      title: onlKindLabel(l, c.kind),
      actions: [
        if (widget.canEdit)
          AppButton(
            key: ValueKey('$_p-save'),
            label: l.onl_save,
            variant: AppButtonVariant.primary,
            size: AppControlSize.sm,
            loading: _saving,
            onPressed: _save,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_apiError != null) ...[
            InlineAlert(key: ValueKey('$_p-error'), message: _apiError!),
            SizedBox(height: t.spacing.sm),
          ],
          _switch('enabled', l.onl_set_enabled, _enabled, (v) => setState(() => _enabled = v),
              subtitle: own ? l.onl_set_enabled_own_hint : l.onl_set_enabled_hint),
          if (!own)
            _row([
              AppSelect<String>(
                key: ValueKey('$_p-provider'),
                label: l.onl_set_provider,
                value: _provider,
                items: [
                  AppSelectItem(ChannelProviders.urbanpiper, l.onl_provider_urbanpiper),
                  AppSelectItem(ChannelProviders.mock, l.onl_provider_mock),
                ],
                onChanged: widget.canEdit ? (v) => setState(() => _provider = v ?? _provider) : (_) {},
              ),
              _field('store-ref', l.onl_set_store_ref, _storeRef, number: false, helper: l.onl_set_store_ref_hint),
            ]),
          // --- accepting orders ---
          Text(l.onl_set_section_accept, style: Theme.of(context).textTheme.titleSmall),
          _switch('auto-accept', l.onl_set_auto_accept, _autoAccept, (v) => setState(() {
                _autoAccept = v;
                _errors = {..._errors}..remove('auto-user');
              }), subtitle: l.onl_set_auto_accept_hint),
          if (_autoAccept)
            Padding(
              padding: EdgeInsets.only(bottom: t.spacing.md),
              child: SizedBox(
                width: 320,
                child: AppSelect<String>(
                  key: ValueKey('$_p-auto-user'),
                  label: l.onl_set_auto_user,
                  value: users.any((u) => u.id == _autoUserId) ? _autoUserId : null,
                  items: [for (final u in users) AppSelectItem(u.id, u.label)],
                  errorText: _errors['auto-user'],
                  onChanged: widget.canEdit
                      ? (v) => setState(() {
                            _autoUserId = v;
                            _errors = {..._errors}..remove('auto-user');
                          })
                      : (_) {},
                ),
              ),
            ),
          _row([
            _field('accept', l.onl_set_accept_within, _acceptMinutes, error: _errors['accept']),
            _field('prep', l.onl_prep_minutes, _prep, error: _errors['prep']),
          ]),
          _switch('auto-ready', l.onl_set_auto_ready, _autoReady, (v) => setState(() => _autoReady = v),
              subtitle: l.onl_set_auto_ready_hint),
          // --- prices ---
          Text(l.onl_set_section_prices, style: Theme.of(context).textTheme.titleSmall),
          SizedBox(height: t.spacing.xs),
          _row([
            _field('markup', l.onl_set_markup, _markup, error: _errors['markup'], helper: l.onl_set_markup_hint),
            AppSelect<String>(
              key: ValueKey('$_p-rounding'),
              label: l.onl_set_rounding,
              value: _rounding,
              items: [for (final r in channelRoundings) AppSelectItem(r, onlRoundingLabel(l, r))],
              onChanged: widget.canEdit ? (v) => setState(() => _rounding = v ?? _rounding) : (_) {},
            ),
          ]),
          // --- own ordering ---
          if (own) ..._ownSection(l, t, rupee),
          // --- hours ---
          Text(l.onl_set_section_hours, style: Theme.of(context).textTheme.titleSmall),
          _switch('hours-custom', l.onl_set_hours_custom, _customHours, (v) => setState(() => _customHours = v),
              subtitle: l.onl_set_hours_hint),
          if (_customHours)
            for (final h in _hours) _hourRow(l, t, h),
          SizedBox(height: t.spacing.md),
          // --- pause ---
          Text(l.onl_set_section_pause, style: Theme.of(context).textTheme.titleSmall),
          SizedBox(height: t.spacing.xs),
          Text(
            paused ? l.onl_set_paused_until(onlClock(c.pausedUntil!)) : l.onl_set_not_paused,
            key: ValueKey('$_p-pause-state'),
            style: TextStyle(color: paused ? t.color.content.danger : t.color.content.secondary),
          ),
          SizedBox(height: t.spacing.xs),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              if (!paused)
                for (final m in const [15, 30, 60])
                  AppButton(
                    key: ValueKey('$_p-pause-$m'),
                    label: l.onl_set_pause_for(m),
                    size: AppControlSize.sm,
                    onPressed: widget.canEdit ? () => _pause(m) : null,
                  ),
              if (paused)
                AppButton(
                  key: ValueKey('$_p-resume'),
                  label: l.onl_set_resume,
                  size: AppControlSize.sm,
                  onPressed: widget.canEdit ? _resume : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hourRow(AppLocalizations l, ThemeTokens t, _HourRow h) {
    return Padding(
      key: ValueKey('$_p-hours-${h.day}'),
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 120,
            child: Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: ValueKey('$_p-hours-${h.day}-on'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(onlDayLabel(l, h.day)),
                value: h.on,
                onChanged: widget.canEdit ? (v) => setState(() => h.on = v ?? false) : null,
              ),
            ),
          ),
          if (h.on) ...[
            SizedBox(width: 110, child: _field('hours-${h.day}-open', l.onl_set_opens, h.open, number: false, error: _errors['hours-${h.day}'])),
            SizedBox(width: 110, child: _field('hours-${h.day}-close', l.onl_set_closes, h.close, number: false)),
          ] else
            Text(l.onl_set_closed_day, style: TextStyle(color: t.color.content.muted)),
        ],
      ),
    );
  }

  List<Widget> _ownSection(AppLocalizations l, ThemeTokens t, Widget rupee) {
    final url = publicOrderUrl(widget.outletCode);
    return [
      Text(l.onl_set_section_own, style: Theme.of(context).textTheme.titleSmall),
      _switch('pickup', l.onl_set_pickup, _pickup, (v) => setState(() {
            _pickup = v;
            _errors = {..._errors}..remove('modes');
          })),
      _switch('delivery', l.onl_set_delivery, _delivery, (v) => setState(() {
            _delivery = v;
            _errors = {..._errors}..remove('pins');
          })),
      if (_errors['modes'] != null) InlineAlert(key: ValueKey('$_p-modes-error'), message: _errors['modes']!),
      Text(l.onl_set_pincodes, style: Theme.of(context).textTheme.labelLarge),
      SizedBox(height: t.spacing.xs),
      Wrap(
        spacing: t.spacing.xs,
        runSpacing: t.spacing.xs,
        children: [
          for (final pin in _pins)
            InputChip(
              key: ValueKey('$_p-pin-$pin'),
              label: Text(pin),
              onDeleted: widget.canEdit ? () => setState(() => _pins.remove(pin)) : null,
            ),
        ],
      ),
      SizedBox(height: t.spacing.xs),
      Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.start,
        children: [
          SizedBox(
            width: 220,
            child: AppTextField(
              key: ValueKey('$_p-pin-input'),
              label: l.onl_set_pincode_add,
              controller: _pinInput,
              keyboardType: TextInputType.number,
              errorText: _pinError ?? _errors['pins'],
              onChanged: (_) => setState(() => _pinError = null),
              onSubmitted: (_) => _addPin(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: AppButton(
              key: ValueKey('$_p-pin-add'),
              label: l.onl_set_pincode_add_button,
              size: AppControlSize.sm,
              onPressed: widget.canEdit ? _addPin : null,
            ),
          ),
        ],
      ),
      SizedBox(height: t.spacing.md),
      _row([
        _field('fee', l.onl_delivery_fee, _fee, error: _errors['fee'], prefix: rupee),
        _field('free-above', l.onl_set_free_above, _freeAbove, error: _errors['free-above'], prefix: rupee, helper: l.onl_set_free_above_hint),
        _field('min-order', l.onl_set_min_order, _minOrder, error: _errors['min-order'], prefix: rupee),
        _field('packaging', l.onl_set_packaging, _packaging, error: _errors['packaging'], prefix: rupee, helper: l.onl_set_packaging_hint),
        _field('delivery-min', l.onl_set_delivery_minutes, _deliveryMinutes, error: _errors['delivery-min']),
        _field('schedule-days', l.onl_set_schedule_days, _scheduleDays, error: _errors['schedule-days'], helper: l.onl_set_schedule_days_hint),
      ]),
      Text(l.onl_set_public_link, style: Theme.of(context).textTheme.labelLarge),
      SizedBox(height: t.spacing.xs),
      Wrap(
        spacing: t.spacing.md,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SelectableText(url, key: ValueKey('$_p-link')),
          AppButton(
            key: ValueKey('$_p-link-copy'),
            label: l.onl_copy,
            icon: Icons.copy_outlined,
            size: AppControlSize.sm,
            onPressed: () => _copyLink(url),
          ),
          Container(
            key: ValueKey('$_p-qr'),
            color: Colors.white,
            padding: const EdgeInsets.all(8),
            child: QrImageView(data: url, size: 120, padding: EdgeInsets.zero),
          ),
        ],
      ),
      SizedBox(height: t.spacing.md),
    ];
  }
}
