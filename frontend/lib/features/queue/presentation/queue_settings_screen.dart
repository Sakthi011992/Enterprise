import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/queue_models.dart';
import '../data/queue_providers.dart';
import '../data/queue_repository.dart';
import 'queue_l10n.dart';

/// `/settings/queue`: Settings › Walk-in queue. Every field of
/// `QueueConfigValue` (PLAN 2.2). Needs `admin.settings`; EDIT to save.
class QueueSettingsScreen extends ConsumerWidget {
  const QueueSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.queueL10n;
    final canView = can(ref, Perm.adminSettings, AccessLevel.view);
    final canEdit = can(ref, Perm.adminSettings, AccessLevel.edit);
    final config = ref.watch(queueConfigProvider);
    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: l.queue_settings_title, breadcrumb: l.queue_settings_breadcrumb),
            SizedBox(height: t.spacing.sm),
            Expanded(
              child: !canView
                  ? EmptyState(title: l.queue_settings_no_access)
                  : config.when(
                      loading: () => const DelayedSkeleton(child: SkeletonList()),
                      error: (e, _) => ErrorState(
                        message: queueErrorMessage(l, e),
                        onRetry: () => ref.invalidate(queueConfigProvider),
                      ),
                      data: (c) => QueueSettingsForm(initial: c, canEdit: canEdit),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Languages the monitor and the messages can use.
const queueLanguages = ['en', 'ta', 'hi'];

class QueueSettingsForm extends ConsumerStatefulWidget {
  const QueueSettingsForm({super.key, required this.initial, this.canEdit = true});

  final QueueConfig initial;
  final bool canEdit;

  @override
  ConsumerState<QueueSettingsForm> createState() => _QueueSettingsFormState();
}

class _QueueSettingsFormState extends ConsumerState<QueueSettingsForm> {
  late QueueConfig _c = widget.initial;
  late QueueConfig _saved = widget.initial;
  late final _grace = TextEditingController(text: '${widget.initial.graceMinutes}');
  late final _auto = TextEditingController(text: '${widget.initial.autoNoShowAfterMinutes}');
  late final _perParty = TextEditingController(text: '${widget.initial.defaultMinutesPerParty}');
  late final _fill = TextEditingController(text: _ratioText(widget.initial.minFillRatio));
  late final _promo1 = TextEditingController(text: _promoAt(widget.initial, 0));
  late final _promo2 = TextEditingController(text: _promoAt(widget.initial, 1));
  String? _graceError;
  String? _autoError;
  String? _perPartyError;
  String? _fillError;
  String? _languageError;
  String? _formError;
  bool _saving = false;

  static String _ratioText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  static String _promoAt(QueueConfig c, int i) => i < c.monitorPromo.length ? c.monitorPromo[i] : '';

  @override
  void dispose() {
    for (final c in [_grace, _auto, _perParty, _fill, _promo1, _promo2]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(QueueConfig c) => setState(() {
        _c = c;
        _formError = null;
      });

  void _cancel() => setState(() {
        _c = _saved;
        _grace.text = '${_saved.graceMinutes}';
        _auto.text = '${_saved.autoNoShowAfterMinutes}';
        _perParty.text = '${_saved.defaultMinutesPerParty}';
        _fill.text = _ratioText(_saved.minFillRatio);
        _promo1.text = _promoAt(_saved, 0);
        _promo2.text = _promoAt(_saved, 1);
        _graceError = _autoError = _perPartyError = _fillError = _languageError = _formError = null;
      });

  bool _validate() {
    final l = context.queueL10n;
    final grace = int.tryParse(_grace.text.trim());
    final auto = int.tryParse(_auto.text.trim());
    final perParty = int.tryParse(_perParty.text.trim());
    final fill = double.tryParse(_fill.text.trim().replaceAll(',', '.'));
    setState(() {
      _graceError = grace == null || grace < 1 || grace > 60 ? l.queue_set_err_range(1, 60) : null;
      _perPartyError =
          perParty == null || perParty < 1 || perParty > 60 ? l.queue_set_err_range(1, 60) : null;
      _autoError = auto == null || auto < 0 || (auto != 0 && grace != null && auto < grace)
          ? l.queue_set_err_auto
          : null;
      _fillError = fill == null || fill < 0.1 || fill > 1 ? l.queue_set_err_fill : null;
      _languageError = _c.monitorLanguages.isEmpty ? l.queue_set_err_languages : null;
    });
    return _graceError == null &&
        _autoError == null &&
        _perPartyError == null &&
        _fillError == null &&
        _languageError == null;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    final l = context.queueL10n;
    final promo = [
      for (final p in [_promo1.text.trim(), _promo2.text.trim()]) if (p.isNotEmpty) p,
    ];
    final next = _c.copyWith(
      graceMinutes: int.parse(_grace.text.trim()),
      autoNoShowAfterMinutes: int.parse(_auto.text.trim()),
      defaultMinutesPerParty: int.parse(_perParty.text.trim()),
      minFillRatio: double.parse(_fill.text.trim().replaceAll(',', '.')),
      monitorPromo: promo,
    );
    setState(() => _saving = true);
    try {
      final saved = await ref.read(queueRepositoryProvider).saveConfig(next);
      if (!mounted) return;
      setState(() => _saved = _c = saved);
      ref.invalidate(queueConfigProvider);
      showAppToast(context, l.queue_settings_saved);
    } catch (e) {
      if (mounted) setState(() => _formError = queueErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggleLanguage(String code, bool on) {
    final next = [
      for (final c in queueLanguages)
        if (c == code ? on : _c.monitorLanguages.contains(c)) c,
    ];
    _set(_c.copyWith(monitorLanguages: next));
  }

  String _languageName(String code) {
    final l = context.queueL10n;
    return switch (code) {
      'ta' => l.queue_lang_ta,
      'hi' => l.queue_lang_hi,
      _ => l.queue_lang_en,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final edit = widget.canEdit && !_saving;

    final cards = <Widget>[
      _Section(
        title: l.queue_set_section_queue,
        child: Column(
          children: [
            _ToggleRow(
              key: const ValueKey('set-enabled'),
              title: l.queue_set_enabled,
              subtitle: l.queue_set_enabled_hint,
              value: _c.enabled,
              onChanged: edit ? (v) => _set(_c.copyWith(enabled: v)) : null,
            ),
            _ToggleRow(
              key: const ValueKey('set-paused'),
              title: l.queue_set_paused,
              subtitle: l.queue_set_paused_hint,
              value: _c.paused,
              onChanged: edit ? (v) => _set(_c.copyWith(paused: v)) : null,
            ),
            _ToggleRow(
              key: const ValueKey('set-self-join'),
              title: l.queue_set_self_join,
              subtitle: l.queue_set_self_join_hint,
              value: _c.selfJoin,
              onChanged: edit ? (v) => _set(_c.copyWith(selfJoin: v)) : null,
            ),
          ],
        ),
      ),
      _Section(
        title: l.queue_set_section_timing,
        subtitle: l.queue_set_section_timing_hint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              key: const ValueKey('set-grace'),
              label: l.queue_set_grace,
              helperText: l.queue_set_grace_hint,
              controller: _grace,
              errorText: _graceError,
              keyboardType: TextInputType.number,
            ),
            SizedBox(height: t.spacing.sm + 4),
            AppTextField(
              key: const ValueKey('set-auto-no-show'),
              label: l.queue_set_auto,
              helperText: l.queue_set_auto_hint,
              controller: _auto,
              errorText: _autoError,
              keyboardType: TextInputType.number,
            ),
            SizedBox(height: t.spacing.sm + 4),
            AppTextField(
              key: const ValueKey('set-per-party'),
              label: l.queue_set_per_party,
              helperText: l.queue_set_per_party_hint,
              controller: _perParty,
              errorText: _perPartyError,
              keyboardType: TextInputType.number,
            ),
            SizedBox(height: t.spacing.sm + 4),
            AppTextField(
              key: const ValueKey('set-fill'),
              label: l.queue_set_fill,
              helperText: l.queue_set_fill_hint,
              controller: _fill,
              errorText: _fillError,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
      ),
      _Section(
        title: l.queue_set_section_messages,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ToggleRow(
              key: const ValueKey('set-whatsapp'),
              title: l.queue_set_whatsapp,
              subtitle: l.queue_set_whatsapp_hint,
              value: _c.whatsappEnabled,
              onChanged: edit ? (v) => _set(_c.copyWith(whatsappEnabled: v)) : null,
            ),
            _ToggleRow(
              key: const ValueKey('set-sms'),
              title: l.queue_set_sms,
              subtitle: l.queue_set_sms_hint,
              value: _c.smsFallbackEnabled,
              onChanged: edit ? (v) => _set(_c.copyWith(smsFallbackEnabled: v)) : null,
            ),
            SizedBox(height: t.spacing.sm),
            AppSelect<String>(
              key: const ValueKey('set-locale'),
              label: l.queue_set_locale,
              value: queueLanguages.contains(_c.defaultLocale) ? _c.defaultLocale : 'en',
              items: [for (final code in queueLanguages) AppSelectItem(code, _languageName(code))],
              onChanged: edit ? (v) => _set(_c.copyWith(defaultLocale: v ?? 'en')) : (_) {},
            ),
          ],
        ),
      ),
      _Section(
        title: l.queue_set_section_monitor,
        subtitle: l.queue_set_section_monitor_hint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.queue_set_languages, style: Theme.of(context).textTheme.labelLarge),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.sm,
              children: [
                for (final code in queueLanguages)
                  FilterChip(
                    key: ValueKey('set-lang-$code'),
                    label: Text(_languageName(code)),
                    selected: _c.monitorLanguages.contains(code),
                    onSelected: edit ? (on) => _toggleLanguage(code, on) : null,
                  ),
              ],
            ),
            if (_languageError != null)
              Padding(
                padding: EdgeInsets.only(top: t.spacing.xs),
                child: Text(_languageError!,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: t.color.content.danger)),
              ),
            SizedBox(height: t.spacing.sm + 4),
            AppTextField(
              key: const ValueKey('set-promo-1'),
              label: l.queue_set_promo_1,
              controller: _promo1,
            ),
            SizedBox(height: t.spacing.sm + 4),
            AppTextField(
              key: const ValueKey('set-promo-2'),
              label: l.queue_set_promo_2,
              controller: _promo2,
            ),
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
          InlineAlert(message: _formError!),
        ],
        SizedBox(height: t.spacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(key: const ValueKey('set-cancel'), label: l.queue_form_cancel, onPressed: edit ? _cancel : null),
            SizedBox(width: t.spacing.sm),
            AppButton(
              key: const ValueKey('set-save'),
              label: l.queue_settings_save,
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
