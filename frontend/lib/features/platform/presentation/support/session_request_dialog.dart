import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/platform_models.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';

/// Asks why support needs a live session and for how long (the tenant admin still approves it).
Future<SessionRequest?> showSessionRequestDialog(
  BuildContext context, {
  required String tenantId,
  required String tenantName,
  String? ticketId,
}) =>
    showDialog<SessionRequest>(
      context: context,
      builder: (_) => _SessionRequestDialog(tenantId: tenantId, tenantName: tenantName, ticketId: ticketId),
    );

class _SessionRequestDialog extends StatefulWidget {
  const _SessionRequestDialog({required this.tenantId, required this.tenantName, this.ticketId});

  final String tenantId;
  final String tenantName;
  final String? ticketId;

  @override
  State<_SessionRequestDialog> createState() => _SessionRequestDialogState();
}

class _SessionRequestDialogState extends State<_SessionRequestDialog> {
  final _reason = TextEditingController();
  int _minutes = 30;
  bool _actions = true;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final reason = _reason.text.trim();
    return PltDialog(
      title: l.plt_session_title(widget.tenantName),
      width: 440,
      actions: [
        AppButton(
          key: const ValueKey('plt-session-cancel'),
          label: l.plt_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('plt-session-send'),
          label: l.plt_session_send,
          variant: AppButtonVariant.primary,
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.of(context).pop(SessionRequest(
                    tenantId: widget.tenantId,
                    ticketId: widget.ticketId,
                    reason: reason,
                    scope: _actions ? const ['LOGS', 'ACTIONS'] : const ['LOGS'],
                    minutes: _minutes,
                  )),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.plt_session_message, style: TextStyle(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('plt-session-reason'),
            label: l.plt_reason_label,
            controller: _reason,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<int>(
            key: const ValueKey('plt-session-minutes'),
            label: l.plt_session_minutes,
            value: _minutes,
            items: [
              AppSelectItem(15, l.plt_minutes(15)),
              AppSelectItem(30, l.plt_minutes(30)),
              AppSelectItem(60, l.plt_minutes(60)),
            ],
            onChanged: (v) => setState(() => _minutes = v ?? _minutes),
          ),
          Row(
            children: [
              Checkbox(
                key: const ValueKey('plt-session-actions'),
                value: _actions,
                onChanged: (v) => setState(() => _actions = v ?? true),
              ),
              Expanded(child: Text(l.plt_session_allow_actions)),
            ],
          ),
        ],
      ),
    );
  }
}
