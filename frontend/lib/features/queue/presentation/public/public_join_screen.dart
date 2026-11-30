import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/public_queue_repository.dart';
import 'public_controllers.dart';
import 'public_validation.dart';
import 'public_widgets.dart';

/// Public join page at `/q/:outletCode`: no staff login, phone first. Shows
/// the paused and self-join-off pages, or the join form.
class QueueJoinScreen extends ConsumerWidget {
  const QueueJoinScreen({
    super.key,
    required this.outletCode,
    this.onJoined,
    this.onOpenStatus,
  });

  final String outletCode;

  /// Called with the new `publicToken`. Default: go to `/q/s/:publicToken`.
  final void Function(BuildContext context, String publicToken)? onJoined;

  /// Called for ALREADY_IN_QUEUE with the existing `publicToken`.
  final void Function(BuildContext context, String publicToken)? onOpenStatus;

  static void _goStatus(BuildContext context, String token) => context.go('/q/s/$token');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = publicJoinControllerProvider(outletCode);
    final state = ref.watch(provider);
    final l10n = AppLocalizations.of(context);
    final info = state.info;
    final title = info?.outletName;
    final subtitle = info == null ? null : l10n.queuePublicJoinAt(info.outletName);

    Widget body;
    if (info == null) {
      body = state.loading
          ? const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          : PublicNotice(
              icon: Icons.error_outline,
              tone: StatusTone.danger,
              title: state.offline ? l10n.queuePublicErrOffline : l10n.queuePublicErrGeneric,
              action: AppButton(
                key: const Key('queue-public-retry'),
                label: l10n.queuePublicRetry,
                icon: Icons.refresh,
                onPressed: () => ref.read(provider.notifier).load(),
              ),
            );
    } else if (!info.open) {
      body = PublicNotice(
        key: const Key('queue-public-paused'),
        icon: Icons.pause_circle_outline,
        tone: StatusTone.warning,
        title: l10n.queuePublicPausedTitle,
        body: l10n.queuePublicPausedBody,
      );
    } else if (!info.selfJoin) {
      body = PublicNotice(
        key: const Key('queue-public-self-join-off'),
        icon: Icons.person_off_outlined,
        title: l10n.queuePublicSelfJoinOffTitle,
        body: l10n.queuePublicSelfJoinOffBody,
      );
    } else {
      body = _JoinForm(
        outletCode: outletCode,
        info: info,
        onJoined: onJoined ?? _goStatus,
        onOpenStatus: onOpenStatus ?? _goStatus,
      );
    }
    return PublicQueueFrame(
      title: info == null ? null : title,
      subtitle: info == null || !info.canJoin ? null : subtitle,
      child: body,
    );
  }
}

class _JoinForm extends ConsumerStatefulWidget {
  const _JoinForm({
    required this.outletCode,
    required this.info,
    required this.onJoined,
    required this.onOpenStatus,
  });

  final String outletCode;
  final PublicQueueInfo info;
  final void Function(BuildContext context, String publicToken) onJoined;
  final void Function(BuildContext context, String publicToken) onOpenStatus;

  @override
  ConsumerState<_JoinForm> createState() => _JoinFormState();
}

class _JoinFormState extends ConsumerState<_JoinForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  int _party = 2;
  bool _sixPlus = false;
  String _area = '';
  bool _consent = false;

  /// Errors show after the first tap on "Join the queue", then follow edits.
  bool _attempted = false;
  String? _serverPhoneError;
  String? _serverMessage;
  String? _existingToken;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  List<JoinProblem> get _problems => joinProblems(
        name: _name.text,
        phone: _phone.text,
        partySize: _party,
        consent: _consent,
      );

  String _phoneMessage(AppLocalizations l10n) {
    final n = phoneDigits(_phone.text).length;
    return n == 0 ? l10n.queuePublicErrPhone : l10n.queuePublicErrPhoneCount(n);
  }

  String _messageFor(JoinProblem p, AppLocalizations l10n) => switch (p) {
        JoinProblem.name => l10n.queuePublicErrName,
        JoinProblem.phone => _phoneMessage(l10n),
        JoinProblem.party => l10n.queuePublicErrParty,
        JoinProblem.consent => l10n.queuePublicErrConsent,
      };

  Future<void> _submit() async {
    setState(() {
      _attempted = true;
      _serverPhoneError = null;
      _serverMessage = null;
      _existingToken = null;
    });
    if (_problems.isNotEmpty) return;
    final l10n = AppLocalizations.of(context);
    final outcome = await ref.read(publicJoinControllerProvider(widget.outletCode).notifier).join(
          guestName: _name.text,
          phone: phoneDigits(_phone.text),
          partySize: _party,
          areaId: _area.isEmpty ? null : _area,
        );
    if (!mounted) return;
    final result = outcome.result;
    if (result != null) {
      widget.onJoined(context, result.publicToken);
      return;
    }
    setState(() {
      switch (outcome.failure!) {
        case JoinFailure.alreadyInQueue:
          _existingToken = outcome.existingToken;
          _serverMessage = l10n.queuePublicAlreadyIn;
        case JoinFailure.phoneInvalid:
          _serverPhoneError = l10n.queuePublicErrPhone;
        case JoinFailure.consentRequired:
          _consent = false;
        case JoinFailure.offline:
          _serverMessage = l10n.queuePublicErrOffline;
        case JoinFailure.paused:
        case JoinFailure.selfJoinOff:
          break; // the page swaps to the paused / off notice
        case JoinFailure.other:
          _serverMessage = l10n.queuePublicErrGeneric;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    final ext = context.ext;
    final submitting = ref.watch(publicJoinControllerProvider(widget.outletCode)).submitting;
    final problems = _attempted ? _problems : const <JoinProblem>[];
    final nameErr = problems.contains(JoinProblem.name) ? l10n.queuePublicErrName : null;
    final phoneErr = problems.contains(JoinProblem.phone) ? _phoneMessage(l10n) : _serverPhoneError;
    final consentErr = problems.contains(JoinProblem.consent);
    final wait = widget.info.waitByGroup[partyGroup(_party)];
    final areas = widget.info.areas;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problems.isNotEmpty) ...[
          Container(
            key: const Key('queue-public-errors'),
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              color: ext.dangerSubtle,
              borderRadius: BorderRadius.circular(t.radius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.queuePublicFixThings(problems.length),
                  style: publicText(context, t.typography.body, ext.onDangerSubtle, weight: FontWeight.w700),
                ),
                for (final p in problems)
                  Padding(
                    padding: EdgeInsets.only(top: t.spacing.xs),
                    child: Text(
                      _messageFor(p, l10n),
                      style: publicText(context, t.typography.body, ext.onDangerSubtle),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.md),
        ],
        if (_serverMessage != null) ...[
          InlineAlert(
            key: const Key('queue-public-server-error'),
            message: _serverMessage!,
            tone: _existingToken != null ? StatusTone.warning : StatusTone.danger,
            actionLabel: _existingToken != null ? l10n.queuePublicViewStatus : null,
            onAction: _existingToken == null
                ? null
                : () => widget.onOpenStatus(context, _existingToken!),
          ),
          SizedBox(height: t.spacing.md),
        ],
        AppTextField(
          key: const Key('queue-public-name'),
          label: l10n.queuePublicNameLabel,
          controller: _name,
          errorText: nameErr,
          autofillHints: const [AutofillHints.givenName],
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const Key('queue-public-phone'),
          label: l10n.queuePublicPhoneLabel,
          controller: _phone,
          errorText: phoneErr,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          prefix: const Padding(
            padding: EdgeInsets.only(left: 12, right: 4),
            child: Text('+91'),
          ),
          onChanged: (_) => setState(() => _serverPhoneError = null),
        ),
        SizedBox(height: t.spacing.md),
        Text(
          l10n.queuePublicPartyLabel,
          style: publicText(context, t.typography.label, t.color.content.primary),
        ),
        SizedBox(height: t.spacing.sm),
        _PartyPicker(
          size: _party,
          sixPlus: _sixPlus,
          onChanged: (size, sixPlus) => setState(() {
            _party = size;
            _sixPlus = sixPlus;
          }),
        ),
        if (areas.isNotEmpty) ...[
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const Key('queue-public-area'),
            label: l10n.queuePublicAreaLabel,
            value: _area,
            items: [
              AppSelectItem('', l10n.queuePublicAreaAny),
              for (final a in areas) AppSelectItem(a.id, a.name),
            ],
            onChanged: (v) => setState(() => _area = v ?? ''),
          ),
        ],
        if (wait != null) ...[
          SizedBox(height: t.spacing.sm),
          Text(
            l10n.queuePublicWaitHint(wait),
            key: const Key('queue-public-wait-hint'),
            style: publicText(context, t.typography.caption, t.color.content.secondary),
          ),
        ],
        SizedBox(height: t.spacing.md),
        _ConsentRow(
          checked: _consent,
          error: consentErr,
          label: l10n.queuePublicConsent,
          onChanged: (v) => setState(() => _consent = v),
        ),
        SizedBox(height: t.spacing.lg),
        AppButton(
          key: const Key('queue-public-join'),
          label: l10n.queuePublicJoinButton,
          variant: AppButtonVariant.primary,
          loading: submitting,
          // Like the host form: once errors are showing the button stays off
          // until they are fixed.
          onPressed: _attempted && _problems.isNotEmpty ? null : _submit,
        ),
      ],
    );
  }
}

class _PartyPicker extends StatelessWidget {
  const _PartyPicker({required this.size, required this.sixPlus, required this.onChanged});

  final int size;
  final bool sixPlus;
  final void Function(int size, bool sixPlus) onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (var n = 1; n <= 5; n++)
              _Chip(
                key: Key('queue-public-party-$n'),
                label: '$n',
                selected: !sixPlus && size == n,
                onTap: () => onChanged(n, false),
              ),
            _Chip(
              key: const Key('queue-public-party-6plus'),
              label: l10n.queuePublicPartySixPlus,
              selected: sixPlus,
              onTap: () => onChanged(size < 6 ? 6 : size, true),
            ),
          ],
        ),
        if (sixPlus) ...[
          SizedBox(height: t.spacing.sm),
          Row(
            children: [
              AppIconButton(
                key: const Key('queue-public-party-minus'),
                icon: Icons.remove,
                tooltip: '-',
                onPressed: size > 6 ? () => onChanged(size - 1, true) : null,
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                child: Text(
                  l10n.queuePublicPartyGuests(size),
                  key: const Key('queue-public-party-count'),
                  style: publicText(context, t.typography.title, t.color.content.primary),
                ),
              ),
              AppIconButton(
                key: const Key('queue-public-party-plus'),
                icon: Icons.add,
                tooltip: '+',
                onPressed: size < 30 ? () => onChanged(size + 1, true) : null,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bg = selected ? t.color.background.accent : t.color.background.raised;
    final fg = selected ? t.color.content.onAccent : t.color.content.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(t.radius.md),
            border: Border.all(
              color: selected ? t.color.border.accent : t.color.border.strong,
              width: t.borderWidth.hairline,
            ),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Text(label, style: publicText(context, t.typography.label, fg, size: 16)),
          ),
        ),
      ),
    );
  }
}

class _ConsentRow extends StatelessWidget {
  const _ConsentRow({
    required this.checked,
    required this.error,
    required this.label,
    required this.onChanged,
  });

  final bool checked;
  final bool error;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final fg = error ? ext.onDangerSubtle : t.color.content.primary;
    return InkWell(
      key: const Key('queue-public-consent'),
      onTap: () => onChanged(!checked),
      borderRadius: BorderRadius.circular(t.radius.md),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm + 2),
        decoration: BoxDecoration(
          color: error ? ext.dangerSubtle : null,
          borderRadius: BorderRadius.circular(t.radius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: checked,
              onChanged: (v) => onChanged(v ?? false),
              activeColor: t.color.background.accent,
              checkColor: t.color.content.onAccent,
            ),
            SizedBox(width: t.spacing.xs),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(label, style: publicText(context, t.typography.body, fg)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
