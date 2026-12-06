import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosDialogFrame;
import '../data/outlets_models.dart';
import '../data/outlets_repository.dart';
import 'outlet_form.dart';

/// Steps of the new-outlet wizard. `franchise` only exists for a franchise.
enum OutletWizardStep { details, type, franchise, copy, review }

/// Localised name of a clone part (`CloneSetupPart`).
String cloneSetupPartLabel(AppLocalizations l, String part) => switch (part) {
      'settings' => l.mo_part_settings,
      'tax' => l.mo_part_tax,
      'floor' => l.mo_part_floor,
      'printers' => l.mo_part_printers,
      'stockLocations' => l.mo_part_stock_locations,
      'menu' => l.mo_part_menu,
      'priceRules' => l.mo_part_price_rules,
      'hrConfig' => l.mo_part_hr_config,
      'stations' => l.mo_part_stations,
      'shiftTemplates' => l.mo_part_shift_templates,
      _ => part,
    };

/// "Copied: floor 27, printers 3" for the toast after create. Empty when nothing was copied.
String clonedSummary(AppLocalizations l, Map<String, int> cloned) {
  final parts = [
    for (final p in cloneSetupParts)
      if ((cloned[p] ?? 0) > 0)
        if (p == 'floor' && cloned.containsKey('areas'))
          '${cloneSetupPartLabel(l, p)}: ${l.mo_wiz_copied_floor(cloned['areas']!, cloned[p]!)}'
        else
          '${cloneSetupPartLabel(l, p)} ${cloned[p]}',
  ];
  return parts.isEmpty ? '' : l.mo_wiz_copied(parts.join(', '));
}

/// New outlet: details, type and ownership, franchise terms (franchise only),
/// copy setup from an existing outlet, review. Pops a [CreateOutletResult] on success.
class OutletWizardDialog extends ConsumerStatefulWidget {
  const OutletWizardDialog({super.key, required this.outlets});

  /// Existing outlets, the sources for "copy setup from".
  final List<Outlet> outlets;

  @override
  ConsumerState<OutletWizardDialog> createState() => _OutletWizardDialogState();
}

class _OutletWizardDialogState extends ConsumerState<OutletWizardDialog> {
  final OutletForm _form = OutletForm();
  int _index = 0;
  bool _saving = false;
  String? _error;
  String? _sourceId;
  final Set<String> _parts = {...cloneSetupParts};

  @override
  void initState() {
    super.initState();
    final currentId = ref.read(sessionProvider).session?.outlet.id;
    final outlets = widget.outlets;
    if (outlets.isNotEmpty) {
      _sourceId = outlets.any((o) => o.id == currentId) ? currentId : outlets.first.id;
    }
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  List<OutletWizardStep> get _steps => [
        OutletWizardStep.details,
        OutletWizardStep.type,
        if (_form.isFranchise) OutletWizardStep.franchise,
        OutletWizardStep.copy,
        OutletWizardStep.review,
      ];

  OutletWizardStep get _step => _steps[_index.clamp(0, _steps.length - 1)];

  String _stepLabel(AppLocalizations l, OutletWizardStep s) => switch (s) {
        OutletWizardStep.details => l.mo_wiz_step_details,
        OutletWizardStep.type => l.mo_wiz_step_type,
        OutletWizardStep.franchise => l.mo_wiz_step_franchise,
        OutletWizardStep.copy => l.mo_wiz_step_copy,
        OutletWizardStep.review => l.mo_wiz_step_review,
      };

  void _next() {
    final l = context.moL10n;
    final ok = switch (_step) {
      OutletWizardStep.details => _form.validateDetails(l),
      OutletWizardStep.franchise => _form.validateFranchise(l),
      _ => true,
    };
    setState(() {
      _error = null;
      if (ok && _index < _steps.length - 1) _index++;
    });
  }

  void _back() => setState(() {
        _error = null;
        if (_index > 0) _index--;
      });

  Future<void> _create() async {
    final l = context.moL10n;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final copy = _sourceId != null && _parts.isNotEmpty;
      final result = await ref.read(outletsRepositoryProvider).create(
            _form.toInput(),
            cloneFrom: copy ? CloneRequest(outletId: _sourceId!, parts: [
              for (final p in cloneSetupParts)
                if (_parts.contains(p)) p,
            ]) : null,
          );
      if (mounted) Navigator.of(context).pop(result);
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
    final steps = _steps;
    final last = _index >= steps.length - 1;
    return PosDialogFrame(
      width: 640,
      title: l.mo_wiz_title,
      subtitle: l.mo_wiz_step_of(_index + 1, steps.length, _stepLabel(l, _step)),
      actions: [
        AppButton(
          key: const ValueKey('mo-wiz-cancel'),
          label: l.mo_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        if (_index > 0)
          AppButton(
            key: const ValueKey('mo-wiz-back'),
            label: l.mo_wiz_back,
            onPressed: _saving ? null : _back,
          ),
        if (!last)
          AppButton(
            key: const ValueKey('mo-wiz-next'),
            label: l.mo_wiz_next,
            variant: AppButtonVariant.primary,
            onPressed: _next,
          )
        else
          AppButton(
            key: const ValueKey('mo-wiz-create'),
            label: l.mo_wiz_create,
            variant: AppButtonVariant.primary,
            loading: _saving,
            onPressed: _saving ? null : _create,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.xs,
            runSpacing: t.spacing.xs,
            children: [
              for (final s in steps)
                StatusBadge(
                  key: ValueKey('mo-wiz-step-${s.name}'),
                  label: _stepLabel(l, s),
                  tone: s == _step ? StatusTone.info : StatusTone.neutral,
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          if (_error != null) ...[
            InlineAlert(key: const ValueKey('mo-wiz-error'), message: _error!),
            SizedBox(height: t.spacing.md),
          ],
          switch (_step) {
            OutletWizardStep.details => OutletDetailsFields(form: _form, keyPrefix: 'mo-wiz'),
            OutletWizardStep.type =>
              OutletTypeFields(form: _form, keyPrefix: 'mo-wiz', onChanged: () => setState(() {})),
            OutletWizardStep.franchise => OutletFranchiseFields(form: _form, keyPrefix: 'mo-wiz'),
            OutletWizardStep.copy => _copyStep(context),
            OutletWizardStep.review => _reviewStep(context),
          },
        ],
      ),
    );
  }

  Widget _copyStep(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.mo_wiz_copy_intro, style: Theme.of(context).textTheme.bodyMedium),
        SizedBox(height: t.spacing.md),
        AppSelect<String>(
          key: const ValueKey('mo-wiz-copy-source'),
          label: l.mo_wiz_copy_from,
          value: _sourceId ?? '',
          items: [
            AppSelectItem<String>('', l.mo_wiz_copy_none),
            for (final o in widget.outlets) AppSelectItem<String>(o.id, '${o.name} (${o.code})'),
          ],
          onChanged: (v) => setState(() => _sourceId = (v == null || v.isEmpty) ? null : v),
        ),
        if (_sourceId != null) ...[
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.xs,
            children: [
              for (final p in cloneSetupParts)
                SizedBox(
                  width: 250,
                  child: Row(
                    children: [
                      Checkbox(
                        key: ValueKey('mo-wiz-part-$p'),
                        value: _parts.contains(p),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _parts.add(p);
                          } else {
                            _parts.remove(p);
                          }
                        }),
                      ),
                      Expanded(child: Text(cloneSetupPartLabel(l, p))),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            l.mo_wiz_copy_never,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary),
          ),
        ],
      ],
    );
  }

  Widget _reviewStep(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final f = _form;
    Widget line(String label, String value) => Padding(
          padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 150,
                child: Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary)),
              ),
              Expanded(child: Text(value)),
            ],
          ),
        );
    String orDash(String v) => v.trim().isEmpty ? '—' : v.trim();
    Outlet? source;
    for (final o in widget.outlets) {
      if (o.id == _sourceId) source = o;
    }
    return Column(
      key: const ValueKey('mo-wiz-review'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line(l.mo_form_name, f.name.text.trim()),
        line(l.mo_form_code, f.code.text.trim().toUpperCase()),
        line(l.mo_form_prefix, f.prefix.text.trim().toUpperCase()),
        line(l.mo_form_legal_name, orDash(f.legalName.text)),
        line(l.mo_form_gstin, orDash(f.gstin.text)),
        line(l.mo_form_kind, f.kind == OutletKind.outlet ? l.mo_outlet_kind_outlet : l.mo_outlet_kind_ck),
        line(l.mo_form_ownership, f.isFranchise ? l.mo_outlet_franchise : l.mo_outlet_company),
        if (f.isFranchise) ...[
          line(l.mo_fr_franchisee, f.franchisee.text.trim()),
          line(l.mo_fr_start, f.start.text.trim()),
          line(
            l.mo_fr_terms,
            l.mo_fr_terms_value(f.royalty.text.trim(), f.marketing.text.trim(), f.markup.text.trim()),
          ),
        ],
        line(
          l.mo_wiz_step_copy,
          source == null || _parts.isEmpty
              ? l.mo_wiz_copy_none
              : l.mo_wiz_review_copy(source.name, _parts.length),
        ),
      ],
    );
  }
}
