import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosDialogFrame;
import '../data/outlets_models.dart';
import '../data/outlets_repository.dart';
import 'outlet_form.dart';

/// Edit an outlet: details, kind, ownership, franchise terms and the active
/// switch. Pops `true` after a save.
class OutletEditDialog extends ConsumerStatefulWidget {
  const OutletEditDialog({super.key, required this.outlet});

  final Outlet outlet;

  @override
  ConsumerState<OutletEditDialog> createState() => _OutletEditDialogState();
}

class _OutletEditDialogState extends ConsumerState<OutletEditDialog> {
  late final OutletForm _form = OutletForm(outlet: widget.outlet);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.moL10n;
    final detailsOk = _form.validateDetails(l);
    final franchiseOk = !_form.isFranchise || _form.validateFranchise(l);
    if (!detailsOk || !franchiseOk) {
      setState(() => _error = null);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(outletsRepositoryProvider);
    try {
      // The franchise terms are their own call (PUT /outlets/:id/franchise).
      await repo.update(widget.outlet.id, _form.toInput(forUpdate: true, withFranchise: false));
      final agreement = _form.agreement(id: widget.outlet.franchise?.id);
      if (agreement != null) await repo.saveFranchise(widget.outlet.id, agreement);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = moErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    return PosDialogFrame(
      width: 640,
      title: l.mo_edit_title(widget.outlet.name),
      actions: [
        AppButton(
          key: const ValueKey('mo-edit-cancel'),
          label: l.mo_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('mo-edit-save'),
          label: l.mo_save,
          variant: AppButtonVariant.primary,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            InlineAlert(key: const ValueKey('mo-edit-error'), message: _error!),
            SizedBox(height: t.spacing.md),
          ],
          OutletDetailsFields(form: _form, keyPrefix: 'mo-edit'),
          SizedBox(height: t.spacing.lg),
          OutletTypeFields(form: _form, keyPrefix: 'mo-edit', onChanged: () => setState(() {})),
          if (_form.isFranchise) ...[
            SizedBox(height: t.spacing.lg),
            Text(l.mo_fr_terms_title, style: text.titleSmall),
            SizedBox(height: t.spacing.sm),
            OutletFranchiseFields(form: _form, keyPrefix: 'mo-edit'),
          ],
          SizedBox(height: t.spacing.lg),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.mo_form_active, style: text.titleSmall),
                    Text(
                      l.mo_form_active_help,
                      style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey('mo-edit-active'),
                value: _form.active,
                onChanged: (v) => setState(() => _form.active = v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
