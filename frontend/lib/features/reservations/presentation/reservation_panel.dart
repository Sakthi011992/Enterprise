import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../floor/data/floor_repository.dart';
import '../../pos/data/pos_models.dart';
import '../data/reservation_models.dart';
import '../data/reservation_providers.dart';
import '../data/reservations_repository.dart';
import '../domain/reservation_rules.dart';
import 'reservation_l10n.dart';
import 'slot_grid.dart';

String _plainMoney(String money) {
  final v = num.tryParse(money);
  if (v == null) return money;
  return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

String _cap(String text, int max) {
  final t = text.trim();
  return t.length <= max ? t : t.substring(0, max);
}

/// "New reservation" / "Edit reservation" side panel (and the phone screen):
/// date + party + area give live slots from `GET /reservations/availability`,
/// the suggested tables are preselected, tables can be changed or joined, a
/// deposit section shows when the config asks for one, and the host records
/// WhatsApp consent. Errors from PLAN 2.5 come back as localised messages.
class ReservationPanel extends ConsumerStatefulWidget {
  const ReservationPanel({
    super.key,
    this.editing,
    required this.initialDate,
    this.canEdit = true,
    this.onSaved,
    this.onClose,
  });

  /// The booking being edited, or null for a new one.
  final Reservation? editing;

  /// Day the date field starts on (ignored when editing).
  final DateTime initialDate;
  final bool canEdit;

  /// Called after the booking was created or saved.
  final ValueChanged<Reservation>? onSaved;
  final VoidCallback? onClose;

  @override
  ConsumerState<ReservationPanel> createState() => _ReservationPanelState();
}

class _ReservationPanelState extends ConsumerState<ReservationPanel> {
  late final TextEditingController _name;
  final _phone = TextEditingController();
  late final TextEditingController _party;
  late final TextEditingController _occasion;
  late final TextEditingController _notes;
  final _depositAmount = TextEditingController();
  final _depositRef = TextEditingController();

  late DateTime _date;
  String _areaId = '';
  DateTime? _slot;
  Set<String> _tables = {};

  /// False until the host changes the tables: then the suggestion is used.
  bool _tablesTouched = false;
  bool _consent = true;
  String _status = ReservationStatuses.confirmed;
  bool _depositOn = true;
  String _method = DepositMethods.cash;
  bool _depositEdited = false;
  bool _touched = false;
  bool _busy = false;
  String? _error;

  Reservation? get _editing => widget.editing;

  @override
  void initState() {
    super.initState();
    final e = _editing;
    _name = TextEditingController(text: e?.guestName ?? '');
    _party = TextEditingController(text: '${e?.partySize ?? 2}');
    _occasion = TextEditingController(text: e?.occasion ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _date = dateOnly(e?.startAt ?? widget.initialDate);
    if (e != null) {
      _areaId = e.area?.id ?? '';
      _slot = e.startAt;
      _tables = {...e.tableIds};
      _tablesTouched = true;
      _consent = e.whatsappConsent;
      _status = e.status;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _party, _occasion, _notes, _depositAmount, _depositRef]) {
      c.dispose();
    }
    super.dispose();
  }

  int? get _partyValue => int.tryParse(_party.text.trim());

  bool get _partyOk => _partyValue != null && _partyValue! >= 1 && _partyValue! <= 50;

  AvailabilityQuery? get _query =>
      _partyOk ? (reservationDateKey(_date), _partyValue!, _areaId.isEmpty ? null : _areaId) : null;

  void _change(VoidCallback fn) => setState(() {
        _touched = true;
        _error = null;
        fn();
      });

  /// Slots of the query, plus the booking's own slot when it is not in the
  /// list (its own table makes it look full).
  List<SlotOption> _slotOptions(Availability? a) {
    final out = <SlotOption>[
      if (a != null)
        for (final s in a.slots) SlotOption(start: s.start, available: s.available),
    ];
    final own = _editing?.startAt;
    if (own != null && reservationDateKey(own) == reservationDateKey(_date)) {
      final i = out.indexWhere((s) => s.start.isAtSameMomentAs(own));
      if (i >= 0) {
        out[i] = SlotOption(start: own, available: true);
      } else {
        out
          ..add(SlotOption(start: own, available: true))
          ..sort((x, y) => x.start.compareTo(y.start));
      }
    }
    return out;
  }

  /// The chosen slot if it is still on the list and free.
  DateTime? _effectiveSlot(List<SlotOption> options) {
    final s = _slot;
    if (s == null) return null;
    for (final o in options) {
      if (o.start.isAtSameMomentAs(s)) return o.available ? s : null;
    }
    return null;
  }

  Set<String> _effectiveTables(Availability? a, DateTime? slot) {
    if (_tablesTouched) return _tables;
    if (a == null || slot == null) return const {};
    for (final s in a.slots) {
      if (s.start.isAtSameMomentAs(slot)) return {for (final t in s.suggestedTables) t.id};
    }
    return const {};
  }

  void _syncDeposit(Availability a) {
    if (_depositEdited) return;
    final text = a.needsDeposit ? _plainMoney(a.depositRequired) : '';
    if (_depositAmount.text != text) _depositAmount.text = text;
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final first = _date.isBefore(today) ? _date : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: first,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) _change(() => _date = dateOnly(picked));
  }

  List<ReservationProblem> _problems({required bool hasSlot, required bool depositActive}) =>
      reservationProblems(
        name: _name.text,
        phone: _phone.text,
        partySize: _partyValue,
        hasSlot: hasSlot,
        consent: _consent,
        depositOn: depositActive,
        depositAmount: _depositAmount.text,
        phoneOptionalWhenEditing: _editing != null,
      );

  Future<void> _save({
    required DateTime slot,
    required Set<String> tables,
    required bool depositActive,
  }) async {
    final l = context.resL10n;
    final repo = ref.read(reservationsRepositoryProvider);
    final names = _tableNames();
    final phone = mobileDigits(_phone.text);
    final consent = _consent && (phone.isNotEmpty || (_editing?.hasPhone ?? false));
    final deposit = depositActive
        ? DepositInput(
            amount: moneyText(_depositAmount.text.trim()),
            method: _method,
            reference: _depositRef.text.trim().isEmpty ? null : _depositRef.text.trim(),
          )
        : null;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final e = _editing;
      Reservation saved;
      if (e == null) {
        saved = await repo.create(ReservationDraft(
          guestName: _name.text.trim(),
          phone: phone.isEmpty ? null : phone,
          partySize: _partyValue!,
          startAt: slot,
          areaId: _areaId.isEmpty ? null : _areaId,
          tableIds: tables.isEmpty ? null : tables.toList(),
          occasion: _cap(_occasion.text, 40),
          notes: _cap(_notes.text, 200),
          whatsappConsent: consent,
          deposit: deposit,
          status: _status,
        ));
      } else {
        saved = await repo.update(e.id, _changes(e, slot, tables, phone, consent));
        if (deposit != null) saved = await repo.recordDeposit(e.id, deposit);
      }
      ref.invalidate(reservationsProvider);
      ref.invalidate(reservationAvailabilityProvider);
      if (!mounted) return;
      widget.onSaved?.call(saved);
    } catch (err) {
      if (mounted) setState(() => _error = reservationErrorMessage(l, err, tableNames: names));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, String> _tableNames() {
    final list = ref.read(reservationTablesProvider).valueOrNull ?? const <FloorTable>[];
    return {for (final t in list) t.id: t.name};
  }

  /// Only the fields that differ from the booking go into the PATCH.
  Map<String, dynamic> _changes(
    Reservation e,
    DateTime slot,
    Set<String> tables,
    String phone,
    bool consent,
  ) {
    final occasion = _cap(_occasion.text, 40);
    final notes = _cap(_notes.text, 200);
    return {
      if (_name.text.trim() != e.guestName) 'guestName': _name.text.trim(),
      if (phone.isNotEmpty) 'phone': phone,
      if (_partyValue != e.partySize) 'partySize': _partyValue,
      if (!slot.isAtSameMomentAs(e.startAt)) 'startAt': slot.toUtc().toIso8601String(),
      if ((_areaId.isEmpty ? null : _areaId) != e.area?.id) 'areaId': _areaId.isEmpty ? null : _areaId,
      if (tables.isNotEmpty && !(tables.length == e.tableIds.length && tables.containsAll(e.tableIds)))
        'tableIds': tables.toList(),
      if (occasion != (e.occasion ?? '')) 'occasion': occasion.isEmpty ? null : occasion,
      if (notes != (e.notes ?? '')) 'notes': notes.isEmpty ? null : notes,
      if (consent != e.whatsappConsent) 'whatsappConsent': consent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final query = _query;

    if (query != null) {
      ref.listen<AsyncValue<Availability>>(reservationAvailabilityProvider(query), (_, next) {
        final a = next.valueOrNull;
        if (a != null) _syncDeposit(a);
      });
    }
    final availability = query == null ? null : ref.watch(reservationAvailabilityProvider(query));
    final a = availability?.valueOrNull;
    final options = _slotOptions(a);
    final slot = _effectiveSlot(options);
    final tables = _effectiveTables(a, slot);
    final areas = ref.watch(reservationAreasProvider).valueOrNull ?? const <FloorArea>[];
    final allTables = ref.watch(reservationTablesProvider).valueOrNull ?? const <FloorTable>[];

    final e = _editing;
    final needsDeposit = a?.needsDeposit ?? false;
    final alreadyPaid = e != null && (e.deposit.isPaid || e.deposit.isApplied);
    final showDeposit = needsDeposit && !alreadyPaid;
    final depositActive = showDeposit && _depositOn;
    final problems = _problems(hasSlot: slot != null, depositActive: depositActive);
    final shown = _touched ? problems : const <ReservationProblem>[];
    final canSave = widget.canEdit && !_busy && problems.isEmpty && slot != null;
    final busyTables = _busyTables(ref, slot, e);

    String? nameErr = shown.contains(ReservationProblem.name) ? l.res_form_err_name : null;
    String? phoneErr = shown.contains(ReservationProblem.phone)
        ? l.res_form_err_phone
        : (shown.contains(ReservationProblem.consentNeedsPhone) ? l.res_form_err_consent_phone : null);
    String? partyErr = shown.contains(ReservationProblem.party) ? l.res_form_err_party : null;
    String? depositErr = shown.contains(ReservationProblem.deposit) ? l.res_form_err_deposit : null;

    final byArea = <String, List<FloorTable>>{};
    for (final tb in allTables) {
      if (!tb.isMerged) byArea.putIfAbsent(tb.areaId, () => []).add(tb);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null) ...[
          InlineAlert(key: const ValueKey('res-form-error'), message: _error!),
          SizedBox(height: t.spacing.sm + 4),
        ],
        AppTextField(
          key: const ValueKey('res-name'),
          label: l.res_form_name,
          controller: _name,
          errorText: nameErr,
          onChanged: (_) => _change(() {}),
        ),
        SizedBox(height: t.spacing.sm + 4),
        AppTextField(
          key: const ValueKey('res-phone'),
          label: l.res_form_phone,
          hint: e != null && e.hasPhone ? l.res_form_phone_keep(e.phoneMasked) : null,
          controller: _phone,
          errorText: phoneErr,
          keyboardType: TextInputType.phone,
          prefix: const Padding(padding: EdgeInsets.only(left: 12, right: 4), child: Text('+91')),
          onChanged: (_) => _change(() {}),
        ),
        SizedBox(height: t.spacing.sm + 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: 110,
              child: AppTextField(
                key: const ValueKey('res-party'),
                label: l.res_form_party,
                controller: _party,
                errorText: partyErr,
                keyboardType: TextInputType.number,
                onChanged: (_) => _change(() {}),
              ),
            ),
          ],
        ),
        SizedBox(height: t.spacing.sm + 4),
        // The date gets its own line: AppButton doesn't shrink its label, and the day label plus icon is wider
        // than what is left beside the party field in the 400 px panel.
        SizedBox(
          width: double.infinity,
          child: AppButton(
            key: const ValueKey('res-date'),
            label: reservationDayLabel(_date),
            icon: Icons.calendar_today_outlined,
            onPressed: _pickDate,
          ),
        ),
        SizedBox(height: t.spacing.sm + 4),
        AppSelect<String>(
          key: const ValueKey('res-area'),
          label: l.res_form_area,
          value: areas.any((x) => x.id == _areaId) ? _areaId : '',
          items: [
            AppSelectItem('', l.res_area_any),
            for (final x in areas) AppSelectItem(x.id, x.name),
          ],
          onChanged: (v) => _change(() => _areaId = v ?? ''),
        ),
        SizedBox(height: t.spacing.md),
        Text(l.res_form_time, style: text.labelLarge),
        SizedBox(height: t.spacing.xs + 2),
        _slotArea(l, availability, options, slot),
        if (slot != null) ...[
          SizedBox(height: t.spacing.md),
          Text(l.res_form_tables, style: text.labelLarge),
          Text(
            tables.isEmpty ? l.res_form_tables_none : l.res_form_tables_hint,
            key: const ValueKey('res-tables-hint'),
            style: text.bodySmall,
          ),
          SizedBox(height: t.spacing.xs + 2),
          for (final entry in byArea.entries) ...[
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs, bottom: 2),
              child: Text(
                areas.where((x) => x.id == entry.key).map((x) => x.name).firstOrNull ?? '',
                style: text.bodySmall?.copyWith(color: t.color.content.secondary),
              ),
            ),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.xs,
              children: [
                for (final tb in entry.value)
                  FilterChip(
                    key: ValueKey('res-table-${tb.id}'),
                    label: Text(busyTables.contains(tb.id)
                        ? l.res_table_chip_busy(tb.name, tb.seats)
                        : l.res_table_chip(tb.name, tb.seats)),
                    selected: tables.contains(tb.id),
                    onSelected: widget.canEdit
                        ? (on) => _change(() {
                              final next = {...tables};
                              on ? next.add(tb.id) : next.remove(tb.id);
                              _tables = next;
                              _tablesTouched = true;
                            })
                        : null,
                  ),
              ],
            ),
          ],
        ],
        if (showDeposit) ...[
          SizedBox(height: t.spacing.md),
          _depositSection(l, a!, depositErr),
        ] else if (alreadyPaid && e.deposit.shownAmount != null) ...[
          SizedBox(height: t.spacing.md),
          Text(
            depositLabel(l, e.deposit),
            key: const ValueKey('res-deposit-paid'),
            style: text.bodyMedium,
          ),
        ],
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const ValueKey('res-occasion'),
          label: l.res_form_occasion,
          controller: _occasion,
          onChanged: (_) => _change(() {}),
        ),
        SizedBox(height: t.spacing.sm + 4),
        AppTextField(
          key: const ValueKey('res-notes'),
          label: l.res_form_notes,
          controller: _notes,
          onChanged: (_) => _change(() {}),
        ),
        SizedBox(height: t.spacing.sm),
        // List tiles paint on the nearest Material; the panel card is a plain decorated box.
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            key: const ValueKey('res-consent'),
            value: _consent,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l.res_form_consent),
            onChanged: widget.canEdit ? (v) => _change(() => _consent = v ?? false) : null,
          ),
        ),
        if (e == null) ...[
          SizedBox(height: t.spacing.xs),
          AppSelect<String>(
            key: const ValueKey('res-status'),
            label: l.res_form_status,
            value: _status,
            items: [
              AppSelectItem(ReservationStatuses.confirmed, l.res_status_confirmed),
              AppSelectItem(ReservationStatuses.unconfirmed, l.res_status_unconfirmed),
            ],
            onChanged: (v) => _change(() => _status = v ?? _status),
          ),
        ],
        SizedBox(height: t.spacing.md),
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            if (widget.onClose != null)
              AppButton(
                key: const ValueKey('res-form-cancel'),
                label: l.res_form_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: _busy ? null : widget.onClose,
              ),
            AppButton(
              key: const ValueKey('res-form-save'),
              label: e == null ? l.res_form_create : l.res_form_save,
              variant: AppButtonVariant.primary,
              loading: _busy,
              onPressed: canSave
                  ? () => _save(
                        slot: slot,
                        tables: tables,
                        depositActive: depositActive,
                      )
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  /// Tables used by another active booking that overlaps the chosen slot, from
  /// the day already loaded. The server still decides (TABLE_CONFLICT).
  Set<String> _busyTables(WidgetRef ref, DateTime? slot, Reservation? editing) {
    if (slot == null) return const {};
    final rows = ref.watch(reservationsProvider(reservationDateKey(_date))).valueOrNull;
    if (rows == null) return const {};
    final end = slot.add(editing == null ? const Duration(hours: 2) : editing.endAt.difference(editing.startAt));
    return {
      for (final r in rows)
        if (r.isActive && r.id != editing?.id && r.startAt.isBefore(end) && r.endAt.isAfter(slot))
          ...r.tableIds,
    };
  }

  Widget _slotArea(
    AppLocalizations l,
    AsyncValue<Availability>? availability,
    List<SlotOption> options,
    DateTime? slot,
  ) {
    if (availability == null) {
      return Text(l.res_form_slots_need_party, style: Theme.of(context).textTheme.bodySmall);
    }
    if (availability.hasError && options.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            reservationErrorMessage(l, availability.error!),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          AppButton(
            label: l.res_retry,
            size: AppControlSize.sm,
            variant: AppButtonVariant.ghost,
            onPressed: () => ref.invalidate(reservationAvailabilityProvider),
          ),
        ],
      );
    }
    if (availability.isLoading && options.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (options.isEmpty) {
      return Text(
        l.res_form_slots_none,
        key: const ValueKey('res-slots-none'),
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlotGrid(
          slots: options,
          selected: slot,
          onSelect: widget.canEdit ? (s) => _change(() => _slot = s) : (_) {},
        ),
        SizedBox(height: context.tokens.spacing.xs),
        Text(l.res_form_slots_hint, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _depositSection(AppLocalizations l, Availability a, String? amountError) {
    final t = context.tokens;
    return Container(
      key: const ValueKey('res-deposit-section'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.surface,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.res_deposit_title, style: Theme.of(context).textTheme.labelLarge),
          Text(
            l.res_deposit_required(rupees(a.depositRequired)),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const ValueKey('res-deposit-on'),
              contentPadding: EdgeInsets.zero,
              value: _depositOn,
              title: Text(l.res_deposit_received),
              onChanged: widget.canEdit ? (v) => _change(() => _depositOn = v) : null,
            ),
          ),
          if (_depositOn) ...[
            AppTextField(
              key: const ValueKey('res-deposit-amount'),
              label: l.res_deposit_amount,
              controller: _depositAmount,
              errorText: amountError,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => _change(() => _depositEdited = true),
            ),
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.sm,
              children: [
                for (final m in DepositMethods.all)
                  ChoiceChip(
                    key: ValueKey('res-deposit-method-$m'),
                    label: Text(depositMethodLabel(l, m)),
                    selected: _method == m,
                    onSelected: (_) => _change(() => _method = m),
                  ),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            AppTextField(
              key: const ValueKey('res-deposit-ref'),
              label: l.res_deposit_reference,
              controller: _depositRef,
              onChanged: (_) => _change(() {}),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full-screen form for phones. Pushed on the navigator by the tab.
class ReservationFormScreen extends StatelessWidget {
  const ReservationFormScreen({
    super.key,
    this.editing,
    required this.initialDate,
    this.canEdit = true,
    this.onSaved,
  });

  final Reservation? editing;
  final DateTime initialDate;
  final bool canEdit;
  final ValueChanged<Reservation>? onSaved;

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    final t = context.tokens;
    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        key: const ValueKey('res-form-screen'),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.xs, t.spacing.xs, t.spacing.md, 0),
                child: Row(
                  children: [
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: l.res_close,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          editing == null ? l.res_form_title_new : l.res_form_title_edit,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(t.spacing.md),
                  child: ReservationPanel(
                    editing: editing,
                    initialDate: initialDate,
                    canEdit: canEdit,
                    onSaved: (r) {
                      onSaved?.call(r);
                      Navigator.of(context).maybePop();
                    },
                    onClose: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
