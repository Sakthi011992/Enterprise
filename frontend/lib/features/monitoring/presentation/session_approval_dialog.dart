import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../subscription/presentation/subscription_format.dart';
import '../data/monitoring_models.dart';
import '../data/monitoring_providers.dart';
import '../data/monitoring_repository.dart';

/// Minutes the admin can grant.
const sessionMinuteChoices = [15, 30, 60];

/// Asks the admin to approve or decline a live support session. Resolves to true
/// when a decision was sent.
Future<bool> showSessionApprovalDialog(BuildContext context, SupportSessionRow session) async {
  final done = await showDialog<bool>(context: context, builder: (_) => _ApprovalDialog(session: session));
  return done ?? false;
}

String sessionScopeLabel(AppLocalizations l, String scope) => switch (scope) {
      'ACTIONS' => l.sub_scope_actions,
      'VIEW_AS' => l.sub_scope_view_as,
      _ => l.sub_scope_logs,
    };

class _ApprovalDialog extends ConsumerStatefulWidget {
  const _ApprovalDialog({required this.session});

  final SupportSessionRow session;

  @override
  ConsumerState<_ApprovalDialog> createState() => _ApprovalDialogState();
}

class _ApprovalDialogState extends ConsumerState<_ApprovalDialog> {
  late int _minutes = sessionMinuteChoices.contains(widget.session.minutes) ? widget.session.minutes : 30;
  bool _busy = false;
  String? _error;

  Future<void> _decide(bool approve) async {
    final l = context.subL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(monitoringRepositoryProvider)
          .decideSession(widget.session.id, approve: approve, minutes: approve ? _minutes : null);
      ref.invalidate(supportSessionsProvider);
      ref.invalidate(accessLogProvider);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = subErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final s = widget.session;
    return AlertDialog(
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      title: Text(l.sub_session_title, key: const ValueKey('sess-title')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.sub_session_body(s.requestedBy ?? l.sub_session_support)),
            if (s.reason.isNotEmpty) ...[
              SizedBox(height: t.spacing.sm),
              Text(s.reason, key: const ValueKey('sess-reason'), style: Theme.of(context).textTheme.bodyMedium),
            ],
            SizedBox(height: t.spacing.sm),
            Text(
              '${s.deviceName ?? l.sub_session_whole_venue} · ${[for (final x in s.scope) sessionScopeLabel(l, x)].join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            SizedBox(height: t.spacing.md),
            Text(l.sub_session_minutes),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.sm,
              children: [
                for (final m in sessionMinuteChoices)
                  AppButton(
                    key: ValueKey('sess-min-$m'),
                    label: l.sub_minutes(m),
                    variant: _minutes == m ? AppButtonVariant.primary : AppButtonVariant.secondary,
                    onPressed: _busy ? null : () => setState(() => _minutes = m),
                  ),
              ],
            ),
            if (_error != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(key: const ValueKey('sess-error'), message: _error!),
            ],
          ],
        ),
      ),
      actions: [
        AppButton(
          key: const ValueKey('sess-decline'),
          label: l.sub_session_decline,
          variant: AppButtonVariant.danger,
          onPressed: _busy ? null : () => _decide(false),
        ),
        AppButton(
          key: const ValueKey('sess-approve'),
          label: l.sub_session_approve,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : () => _decide(true),
        ),
      ],
    );
  }
}
