import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/queue_models.dart';
import 'queue_l10n.dart';
import 'token_form.dart';

/// Side panel of the wide desk: "New walk-in token", or "Edit W-010" while a
/// row is being edited.
class QueueTokenPanel extends StatelessWidget {
  const QueueTokenPanel({
    super.key,
    this.editing,
    this.canEdit = true,
    this.onDone,
    this.onClose,
  });

  final QueueEntry? editing;
  final bool canEdit;
  final VoidCallback? onDone;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.queueL10n;
    final e = editing;
    return AppCard(
      key: const ValueKey('queue-token-panel'),
      // Tighter than the default 20 so the longest button label fits the 360 px column.
      padding: EdgeInsets.all(context.tokens.spacing.md),
      title: e == null ? l.queue_form_title_new : l.queue_form_title_edit(e.token),
      child: QueueTokenForm(
        // A new form state per entry, so the fields reload when another row is edited.
        key: ValueKey('token-form-${e?.id ?? 'new'}'),
        editing: e,
        canEdit: canEdit,
        onDone: onDone,
        onClose: onClose,
      ),
    );
  }
}

/// Full-screen "New walk-in token" for phones (board `MobileQueue`). Pushed on
/// the navigator from the desk; also used to edit a waiting party.
class NewTokenScreen extends StatelessWidget {
  const NewTokenScreen({super.key, this.editing, this.canEdit = true});

  final QueueEntry? editing;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final l = context.queueL10n;
    final t = context.tokens;
    final e = editing;
    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        key: const ValueKey('queue-new-token-screen'),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.xs, t.spacing.xs, t.spacing.md, 0),
                child: Row(
                  children: [
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: l.queue_close,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          e == null ? l.queue_form_title_new_phone : l.queue_form_title_edit(e.token),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: QueueTokenForm(
                  editing: e,
                  phoneLayout: true,
                  canEdit: canEdit,
                  onDone: () => Navigator.of(context).maybePop(),
                  onClose: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
