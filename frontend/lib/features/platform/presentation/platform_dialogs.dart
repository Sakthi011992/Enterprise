import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import 'platform_l10n.dart';
import 'platform_widgets.dart';

/// Asks for a reason and returns it, or null when cancelled. The confirm button stays off until the reason has
/// text (suspend, view-as request and the kill switch all need one).
Future<String?> showPltReasonDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
  String? fieldLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructive: destructive,
      fieldLabel: fieldLabel,
    ),
  );
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.destructive,
    this.fieldLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final bool destructive;
  final String? fieldLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final text = _reason.text.trim();
    return PltDialog(
      title: widget.title,
      width: 440,
      actions: [
        AppButton(
          key: const ValueKey('plt-reason-cancel'),
          label: l.plt_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('plt-reason-confirm'),
          label: widget.confirmLabel,
          variant: widget.destructive ? AppButtonVariant.danger : AppButtonVariant.primary,
          onPressed: text.isEmpty ? null : () => Navigator.of(context).pop(text),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.message, style: TextStyle(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('plt-reason'),
            label: widget.fieldLabel ?? l.plt_reason_label,
            controller: _reason,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}
