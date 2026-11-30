import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/queue_models.dart';
import '../data/queue_providers.dart';
import '../data/queue_repository.dart';
import '../domain/queue_rules.dart';
import 'queue_l10n.dart';

/// The new-token form (board `QueueHost` side panel and `MobileQueue`), also
/// used to edit a waiting party. Validation (PLAN 2.4, D-12):
///
/// * name required; with consent a valid number is required; a number without
///   consent is refused;
/// * no number and no consent makes a paper token ("Print paper token").
///
/// Errors only show after the host has touched the form, so a fresh form is
/// quiet. "Create token" stays disabled while anything is wrong.
class QueueTokenForm extends ConsumerStatefulWidget {
  const QueueTokenForm({
    super.key,
    this.editing,
    this.phoneLayout = false,
    this.canEdit = true,
    this.onDone,
    this.onClose,
  });

  /// The entry being edited, or null for a new token.
  final QueueEntry? editing;

  /// Full-screen phone layout: fields scroll, the buttons sit in a bottom bar.
  final bool phoneLayout;
  final bool canEdit;

  /// Called after a token was created, printed or saved.
  final VoidCallback? onDone;

  /// Cancel (edit) button. Null hides it.
  final VoidCallback? onClose;

  @override
  ConsumerState<QueueTokenForm> createState() => _QueueTokenFormState();
}

class _QueueTokenFormState extends ConsumerState<QueueTokenForm> {
  late final TextEditingController _name;
  late final TextEditingController _phone = TextEditingController();
  late final TextEditingController _notes;
  late final TextEditingController _bigParty;
  late int _party;
  late String _areaId;
  bool _consent = true;
  late bool _bigMode;
  bool _touched = false;
  bool _busy = false;
  String? _serverError;

  bool get _editing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.guestName ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _party = e?.partySize ?? 2;
    _bigMode = _party > 5;
    _bigParty = TextEditingController(text: _party > 5 ? '$_party' : '6');
    _areaId = e?.area?.id ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    _bigParty.dispose();
    super.dispose();
  }

  void _touch() => setState(() {
        _touched = true;
        _serverError = null;
      });

  void _clear() => setState(() {
        _name.clear();
        _phone.clear();
        _notes.clear();
        _bigParty.text = '6';
        _party = 2;
        _bigMode = false;
        _areaId = '';
        _consent = true;
        _touched = false;
        _serverError = null;
      });

  TokenValidation get _validation => validateToken(
        name: _name.text,
        phone: _phone.text,
        consent: _consent,
        editing: _editing,
      );

  bool get _partyOk => _party >= 1 && _party <= 30;
  bool get _notesOk => _notes.text.trim().length <= 120;
  bool get _basicsOk => _name.text.trim().isNotEmpty && _partyOk && _notesOk;
  bool get _canCreate => _validation.isValid && _partyOk && _notesOk;

  void _setPill(int pill) {
    setState(() {
      _touched = true;
      _serverError = null;
      _bigMode = pill >= 6;
      if (pill < 6) {
        _party = pill;
      } else {
        _party = int.tryParse(_bigParty.text.trim()) ?? 6;
        if (_party < 6) _party = 6;
        _bigParty.text = '$_party';
      }
    });
  }

  void _refreshLists() {
    ref.invalidate(queueEntriesProvider);
    ref.invalidate(queueStatsProvider);
    ref.invalidate(queueSuggestionsProvider);
  }

  Future<void> _submit({bool paper = false}) async {
    final l = context.queueL10n;
    setState(() {
      _busy = true;
      _serverError = null;
    });
    final repo = ref.read(queueRepositoryProvider);
    try {
      if (_editing) {
        await _save(repo);
        return;
      }
      final phone = _phone.text.trim();
      final withPhone = phone.isNotEmpty && _consent && normalisePhone(phone) != null;
      final area = _areaId.isEmpty ? null : _areaId;
      final notes = _notes.text.trim();
      final entry = await repo.create(NewQueueToken(
        guestName: _name.text.trim(),
        phone: paper ? (withPhone ? phone : null) : (phone.isEmpty ? null : phone),
        partySize: _party,
        areaId: area,
        notes: notes.isEmpty ? null : notes,
        whatsappConsent: paper ? withPhone : _consent && phone.isNotEmpty,
      ));
      _refreshLists();
      if (paper) {
        try {
          await repo.print(entry.id);
          if (mounted) showAppToast(context, l.queue_paper_toast(entry.token));
        } catch (e) {
          if (mounted) {
            showAppToast(context, '${l.queue_created_simple(entry.token)} · ${queueErrorMessage(l, e)}');
          }
        }
      } else if (mounted) {
        final pos = entry.position;
        final eta = entry.etaMinutes;
        showAppToast(
          context,
          pos != null && eta != null
              ? l.queue_created_toast(entry.token, pos, eta)
              : l.queue_created_simple(entry.token),
        );
      }
      if (!mounted) return;
      _clear();
      widget.onDone?.call();
    } catch (e) {
      if (mounted) setState(() => _serverError = queueErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(QueueRepository repo) async {
    final l = context.queueL10n;
    final e = widget.editing!;
    final changes = <String, dynamic>{};
    final name = _name.text.trim();
    if (name != e.guestName) changes['guestName'] = name;
    if (_party != e.partySize) changes['partySize'] = _party;
    final area = _areaId.isEmpty ? null : _areaId;
    if (area != e.area?.id) changes['areaId'] = area;
    final notes = _notes.text.trim();
    if (notes != (e.notes ?? '')) changes['notes'] = notes.isEmpty ? null : notes;
    final phone = _phone.text.trim();
    if (phone.isNotEmpty) changes['phone'] = phone;
    if (changes.isNotEmpty) {
      await repo.update(e.id, changes);
      _refreshLists();
      if (mounted) showAppToast(context, l.queue_saved_toast(e.token));
    }
    if (mounted) widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.queueL10n;
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final v = _validation;
    final areas = ref.watch(queueAreasProvider).valueOrNull ?? const <QueueArea>[];
    final active = ref.watch(queueEntriesProvider(QueueFilters.active)).valueOrNull ?? const [];
    final editable = widget.canEdit && !_busy;

    // Messages of what is wrong, in form order.
    final problems = <(String, String)>[
      if (_touched && v.nameMissing) ('name', l.queue_err_summary_name),
      if (_touched && v.phoneInvalid) ('phone', l.queue_err_summary_phone),
      if (_touched && v.consentMissing) ('consent', l.queue_err_summary_consent),
      if (_touched && !_partyOk) ('party', l.queue_err_party_range),
      if (_touched && !_notesOk) ('notes', l.queue_err_notes_long),
    ];

    final fields = <Widget>[
      if (problems.isNotEmpty)
        Semantics(
          liveRegion: true,
          container: true,
          child: Container(
            key: const ValueKey('queue-errors'),
            padding: EdgeInsets.all(t.spacing.sm + 4),
            decoration: BoxDecoration(
              color: context.ext.dangerSubtle,
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.queue_form_fix_things(problems.length),
                  style: text.titleSmall?.copyWith(color: context.ext.onDangerSubtle),
                ),
                for (final (key, message) in problems)
                  Padding(
                    padding: EdgeInsets.only(top: t.spacing.xs),
                    child: Text(
                      message,
                      key: ValueKey('queue-error-$key'),
                      style: text.bodyMedium?.copyWith(color: context.ext.onDangerSubtle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      AppTextField(
        key: const ValueKey('queue-name'),
        label: _editing ? l.queue_form_name : l.queue_form_name_required,
        hint: l.queue_form_name_hint,
        controller: _name,
        errorText: _touched && v.nameMissing ? l.queue_form_name_error : null,
        onChanged: (_) => _touch(),
      ),
      AppTextField(
        key: const ValueKey('queue-phone'),
        label: _editing ? l.queue_form_phone : l.queue_form_phone_required,
        hint: '+91',
        controller: _phone,
        keyboardType: TextInputType.phone,
        helperText: _editing && widget.editing!.phoneMasked.isNotEmpty
            ? l.queue_form_phone_keep(widget.editing!.phoneMasked)
            : null,
        errorText: _touched && v.phoneInvalid ? l.queue_form_phone_error(v.phoneDigits) : null,
        onChanged: (_) => _touch(),
      ),
      _PartyPicker(
        selected: _bigMode ? 6 : _party,
        enabled: editable,
        onPill: _setPill,
      ),
      if (_bigMode)
        AppTextField(
          key: const ValueKey('queue-party-big'),
          label: l.queue_form_party_big,
          controller: _bigParty,
          keyboardType: TextInputType.number,
          errorText: _touched && !_partyOk ? l.queue_err_party_range : null,
          onChanged: (s) => setState(() {
            _touched = true;
            _party = int.tryParse(s.trim()) ?? 0;
          }),
        ),
      AppSelect<String>(
        key: const ValueKey('queue-area'),
        label: l.queue_form_area,
        value: areas.any((a) => a.id == _areaId) ? _areaId : '',
        items: [
          AppSelectItem<String>('', l.queue_area_any),
          for (final a in areas) AppSelectItem<String>(a.id, a.name),
        ],
        onChanged: (s) => setState(() {
          _areaId = s ?? '';
          _touched = true;
        }),
      ),
      AppTextField(
        key: const ValueKey('queue-notes'),
        label: l.queue_form_notes,
        hint: l.queue_form_notes_hint,
        controller: _notes,
        helperText: l.queue_form_notes_count(_notes.text.trim().length),
        errorText: _touched && !_notesOk ? l.queue_err_notes_long : null,
        onChanged: (_) => _touch(),
      ),
      if (!_editing) _ConsentRow(
        value: _consent,
        error: _touched && v.consentMissing,
        enabled: editable,
        onChanged: (c) => setState(() {
          _consent = c;
          _touched = true;
        }),
      ),
      if (!_editing)
        Container(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.sm + 4, vertical: t.spacing.sm + 2),
          decoration: BoxDecoration(
            color: context.ext.subtleFill,
            borderRadius: BorderRadius.circular(t.radius.md),
          ),
          child: Text(
            l.queue_form_ahead(
              QueueGroups.of(_party > 0 ? _party : 1),
              aheadInGroup(active, QueueGroups.of(_party > 0 ? _party : 1)),
            ),
            key: const ValueKey('queue-ahead'),
            style: text.bodyMedium,
          ),
        ),
      if (_serverError != null) InlineAlert(key: const ValueKey('queue-server-error'), message: _serverError!),
    ];

    final createLabel = _editing
        ? l.queue_form_save
        : (_consent && _phone.text.trim().isNotEmpty ? l.queue_form_create_send : l.queue_form_create);
    final createButton = AppButton(
      key: const ValueKey('queue-create'),
      label: createLabel,
      variant: AppButtonVariant.primary,
      loading: _busy,
      onPressed: widget.canEdit && !_busy && (_editing ? _basicsOk : _canCreate) ? _submit : null,
    );
    final paperButton = AppButton(
      key: const ValueKey('queue-paper'),
      label: l.queue_form_print_paper,
      icon: Icons.print_outlined,
      onPressed: widget.canEdit && !_busy && _basicsOk ? () => _submit(paper: true) : null,
    );
    final secondary = _editing
        ? (widget.onClose == null
            ? null
            : AppButton(
                key: const ValueKey('queue-cancel-edit'),
                label: l.queue_form_cancel,
                onPressed: _busy ? null : widget.onClose,
              ))
        : AppButton(
            key: const ValueKey('queue-clear'),
            label: l.queue_form_clear,
            onPressed: _busy ? null : _clear,
          );

    if (widget.phoneLayout) {
      return Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(t.spacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final f in fields) ...[f, SizedBox(height: t.spacing.md)],
                ],
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm + 4, t.spacing.md, t.spacing.md),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.color.border.subtle)),
            ),
            child: Row(
              children: [
                if (!_editing) Expanded(child: paperButton) else if (secondary != null) Expanded(child: secondary),
                SizedBox(width: t.spacing.sm + 2),
                Expanded(child: createButton),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in fields) ...[f, SizedBox(height: t.spacing.sm + 4)],
        Wrap(
          alignment: WrapAlignment.end,
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            if (secondary != null) secondary,
            if (!_editing) paperButton,
            createButton,
          ],
        ),
      ],
    );
  }
}

/// Party size pills: 1 to 5 and "6+" (board). Selecting "6+" reveals a number
/// field for the exact size.
class _PartyPicker extends StatelessWidget {
  const _PartyPicker({required this.selected, required this.enabled, required this.onPill});

  /// 1 to 5, or 6 for the "6+" pill.
  final int selected;
  final bool enabled;
  final ValueChanged<int> onPill;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.queue_form_party,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: t.color.content.primary)),
        SizedBox(height: t.spacing.xs),
        Semantics(
          container: true,
          label: l.queue_form_party,
          child: Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (var n = 1; n <= 6; n++)
                _Pill(
                  key: ValueKey('party-pill-$n'),
                  label: n == 6 ? '6+' : '$n',
                  selected: selected == n,
                  onTap: enabled ? () => onPill(n) : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? t.color.background.accent : t.color.background.raised,
            borderRadius: BorderRadius.circular(t.radius.md),
            border: Border.all(
              color: selected ? t.color.background.accent : t.color.border.strong,
              width: t.borderWidth.hairline,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected ? t.color.content.onAccent : t.color.content.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
    );
  }
}

/// "Guest agrees to get queue updates on WhatsApp" with the error treatment
/// of the phone board: a tinted box and the extra sentence.
class _ConsentRow extends StatelessWidget {
  const _ConsentRow({
    required this.value,
    required this.error,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool error;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final ext = context.ext;
    final text = Theme.of(context).textTheme;
    final color = error ? ext.onDangerSubtle : t.color.content.primary;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm + 4, vertical: t.spacing.sm),
      decoration: BoxDecoration(
        color: error ? ext.dangerSubtle : null,
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            key: const ValueKey('queue-consent'),
            value: value,
            onChanged: enabled ? (c) => onChanged(c ?? false) : null,
          ),
          SizedBox(width: t.spacing.xs),
          Expanded(
            child: GestureDetector(
              onTap: enabled ? () => onChanged(!value) : null,
              child: Padding(
                padding: EdgeInsets.only(top: t.spacing.sm),
                child: Text.rich(
                  TextSpan(
                    style: text.bodyMedium?.copyWith(color: color),
                    children: [
                      TextSpan(text: l.queue_form_consent),
                      if (error)
                        TextSpan(
                          text: ' ${l.queue_form_consent_error}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
