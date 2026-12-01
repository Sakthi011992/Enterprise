import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/crm_models.dart';
import '../data/crm_repository.dart';
import '../domain/crm_rules.dart';
import 'crm_l10n.dart';
import 'crm_widgets.dart';

/// The edit/new customer drawer (board `Edit customer`). Pass a [customer]
/// to edit, or null to create. The parent should give it a key per customer
/// id so the fields reset when another row is picked.
class CustomerFormPanel extends ConsumerStatefulWidget {
  const CustomerFormPanel({
    super.key,
    this.customer,
    this.canEdit = true,
    this.canLoyalty = false,
    required this.onSaved,
    required this.onClose,
    this.onAdjustPoints,
    this.onErase,
    this.onVisitHistory,
  });

  final CrmCustomer? customer;

  /// EDIT on `crm.customers`. Without it the form is read-only.
  final bool canEdit;

  /// EDIT on `crm.loyalty`: adjust points and erase.
  final bool canLoyalty;
  final ValueChanged<CrmCustomer> onSaved;
  final VoidCallback onClose;
  final VoidCallback? onAdjustPoints;
  final VoidCallback? onErase;
  final VoidCallback? onVisitHistory;

  @override
  ConsumerState<CustomerFormPanel> createState() => _CustomerFormPanelState();
}

class _CustomerFormPanelState extends ConsumerState<CustomerFormPanel> {
  late final TextEditingController _name;
  final _phone = TextEditingController();
  late final TextEditingController _email;
  late final TextEditingController _birthday;
  late final TextEditingController _notes;
  late CrmConsent _consent;
  bool _touched = false;
  bool _saving = false;
  String? _serverError;

  CrmCustomer? get _c => widget.customer;
  bool get _editing => _c != null;
  bool get _erased => _c?.erased ?? false;
  bool get _readOnly => !widget.canEdit || _erased;

  @override
  void initState() {
    super.initState();
    final c = _c;
    _name = TextEditingController(text: c?.name ?? '');
    _email = TextEditingController(text: c?.email ?? '');
    _birthday = TextEditingController(text: birthdayFieldText(c?.birthday));
    _notes = TextEditingController(text: c?.notes ?? '');
    _consent = c?.consent ?? const CrmConsent();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _birthday.dispose();
    _notes.dispose();
    super.dispose();
  }

  CustomerFormErrors get _errors => validateCustomerForm(
        name: _name.text,
        phone: _phone.text,
        email: _email.text,
        birthday: _birthday.text,
        notes: _notes.text,
        editing: _editing,
      );

  void _changed() => setState(() {
        _touched = true;
        _serverError = null;
      });

  /// Fields that differ from the saved customer (edit), or every filled field (new).
  CrmCustomerInput _input() {
    final c = _c;
    final phone = _phone.text.trim();
    final email = _email.text.trim();
    final notes = _notes.text.trim();
    final birthday = birthdayToWire(_birthday.text);
    if (c == null) {
      return CrmCustomerInput(
        name: _name.text.trim(),
        phone: phone.isEmpty ? null : phone,
        email: email.isEmpty ? null : email,
        birthday: birthday,
        notes: notes.isEmpty ? null : notes,
        consent: _consent,
      );
    }
    final consentChanged = _consent.whatsapp != c.consent.whatsapp ||
        _consent.sms != c.consent.sms ||
        _consent.email != c.consent.email;
    return CrmCustomerInput(
      name: _name.text.trim() == c.name ? null : _name.text.trim(),
      phone: phone.isEmpty ? null : phone,
      email: email == (c.email ?? '') ? null : email,
      birthday: birthday == null || birthday == c.birthday ? null : birthday,
      notes: notes == (c.notes ?? '') ? null : notes,
      consent: consentChanged ? _consent : null,
    );
  }

  Future<void> _save() async {
    setState(() => _touched = true);
    if (_errors.hasErrors || _name.text.trim().isEmpty) return;
    final l = context.crmL10n;
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      final repo = ref.read(crmRepositoryProvider);
      final saved = _editing ? await repo.update(_c!.id, _input()) : await repo.create(_input());
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(context, _editing ? l.crm_saved_toast(saved.name) : l.crm_created_toast(saved.name));
      widget.onSaved(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _serverError = crmErrorMessage(l, e);
      });
    }
  }

  String? _fieldError(CustomerFieldError? e) {
    if (!_touched || e == null) return null;
    return crmFieldError(context.crmL10n, e);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.crmL10n;
    final theme = Theme.of(context);
    final c = _c;
    final errors = _errors;
    final canSave = !_readOnly && !_saving && !errors.hasErrors && _name.text.trim().isNotEmpty;
    final phoneHint = c?.phoneMasked == null ? l.crm_form_phone_hint : l.crm_form_phone_keep(c!.phoneMasked!);

    return AppCard(
      key: const ValueKey('crm-customer-form'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_editing ? l.crm_form_edit_title : l.crm_form_new_title, style: theme.textTheme.titleMedium),
              ),
              AppIconButton(icon: Icons.close, tooltip: l.crm_close, onPressed: widget.onClose),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          if (_erased) ...[
            InlineAlert(message: l.crm_form_erased_notice, tone: StatusTone.info),
            SizedBox(height: t.spacing.sm),
          ],
          AppTextField(
            key: const ValueKey('crm-field-name'),
            label: l.crm_form_name,
            controller: _name,
            onChanged: _readOnly ? null : (_) => _changed(),
            errorText: _fieldError(errors.name),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('crm-field-phone'),
            label: l.crm_form_phone,
            controller: _phone,
            hint: phoneHint,
            keyboardType: TextInputType.phone,
            onChanged: _readOnly ? null : (_) => _changed(),
            errorText: _fieldError(errors.phone),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('crm-field-email'),
            label: l.crm_form_email,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            onChanged: _readOnly ? null : (_) => _changed(),
            errorText: _fieldError(errors.email),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('crm-field-birthday'),
            label: l.crm_form_birthday,
            controller: _birthday,
            hint: l.crm_form_birthday_hint,
            onChanged: _readOnly ? null : (_) => _changed(),
            errorText: _fieldError(errors.birthday),
          ),
          if (c != null) ...[
            SizedBox(height: t.spacing.sm),
            Row(
              children: [
                Expanded(child: _ReadOnlyField(label: l.crm_form_tier, child: CrmTierBadge(tier: c.tier))),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: _ReadOnlyField(
                    label: l.crm_form_points,
                    child: Text(
                      formatCount(c.pointsBalance),
                      key: const ValueKey('crm-form-points'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('crm-field-notes'),
            label: l.crm_form_notes,
            controller: _notes,
            onChanged: _readOnly ? null : (_) => _changed(),
            errorText: _fieldError(errors.notes),
          ),
          SizedBox(height: t.spacing.md),
          Text(l.crm_form_consent, style: theme.textTheme.titleSmall),
          Wrap(
            spacing: t.spacing.md,
            children: [
              SizedBox(
                width: 170,
                child: CrmCheckRow(
                  key: const ValueKey('crm-consent-whatsapp'),
                  label: l.crm_consent_whatsapp,
                  value: _consent.whatsapp,
                  onChanged: _readOnly ? null : (v) => setState(() => _consent = _consent.copyWith(whatsapp: v)),
                ),
              ),
              SizedBox(
                width: 110,
                child: CrmCheckRow(
                  key: const ValueKey('crm-consent-sms'),
                  label: l.crm_consent_sms,
                  value: _consent.sms,
                  onChanged: _readOnly ? null : (v) => setState(() => _consent = _consent.copyWith(sms: v)),
                ),
              ),
              SizedBox(
                width: 130,
                child: CrmCheckRow(
                  key: const ValueKey('crm-consent-email'),
                  label: l.crm_consent_email,
                  value: _consent.email,
                  onChanged: _readOnly ? null : (v) => setState(() => _consent = _consent.copyWith(email: v)),
                ),
              ),
            ],
          ),
          if (c != null && !_erased)
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                if (widget.onVisitHistory != null)
                  AppButton(
                    key: const ValueKey('crm-visit-history'),
                    label: l.crm_visit_history,
                    size: AppControlSize.sm,
                    onPressed: widget.onVisitHistory,
                  ),
                if (widget.canLoyalty && widget.onAdjustPoints != null)
                  AppButton(
                    key: const ValueKey('crm-adjust-points'),
                    label: l.crm_adjust_points,
                    size: AppControlSize.sm,
                    onPressed: widget.onAdjustPoints,
                  ),
              ],
            ),
          if (_serverError != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: _serverError!),
          ],
          SizedBox(height: t.spacing.md),
          Divider(color: t.color.border.standard, height: 1),
          SizedBox(height: t.spacing.md),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: t.spacing.sm,
            spacing: t.spacing.sm,
            children: [
              if (c != null && widget.canLoyalty && !_erased && widget.onErase != null)
                AppButton(
                  key: const ValueKey('crm-erase'),
                  label: l.crm_erase_button,
                  variant: AppButtonVariant.danger,
                  onPressed: widget.onErase,
                )
              else
                const SizedBox.shrink(),
              Wrap(
                spacing: t.spacing.sm,
                children: [
                  AppButton(label: l.crm_cancel, variant: AppButtonVariant.ghost, onPressed: widget.onClose),
                  if (!_readOnly)
                    AppButton(
                      key: const ValueKey('crm-save'),
                      label: _editing ? l.crm_save : l.crm_create,
                      variant: AppButtonVariant.primary,
                      loading: _saving,
                      onPressed: canSave ? _save : null,
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: t.color.content.secondary, fontSize: 13)),
        SizedBox(height: t.spacing.xs),
        Align(alignment: Alignment.centerLeft, child: child),
      ],
    );
  }
}
