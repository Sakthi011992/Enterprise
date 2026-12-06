import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire;
import '../../ho/presentation/mo_l10n.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../data/outlets_models.dart';

final _codeRe = RegExp(r'^[A-Za-z0-9-]{2,10}$');
final _prefixRe = RegExp(r'^[A-Z0-9]{1,8}$');
final _gstinRe = RegExp(r'^[0-9]{2}[A-Z0-9]{13}$');
final _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// The fields shared by the new-outlet wizard and the edit dialog. Owns the
/// controllers; [keyPrefix] makes every widget key unique per host
/// (`mo-wiz-name`, `mo-edit-name`).
class OutletForm {
  OutletForm({Outlet? outlet, DateTime? today})
      : name = TextEditingController(text: outlet?.name ?? ''),
        code = TextEditingController(text: outlet?.code ?? ''),
        prefix = TextEditingController(text: outlet?.invoicePrefix ?? ''),
        address = TextEditingController(text: outlet?.address ?? ''),
        timezone = TextEditingController(text: outlet?.timezone ?? 'Asia/Kolkata'),
        legalName = TextEditingController(text: outlet?.legalName ?? ''),
        gstin = TextEditingController(text: outlet?.gstin ?? ''),
        stateCode = TextEditingController(text: outlet?.stateCode ?? ''),
        phone = TextEditingController(text: outlet?.phone ?? ''),
        franchisee = TextEditingController(text: outlet?.franchise?.franchiseeName ?? ''),
        contact = TextEditingController(text: outlet?.franchise?.contactName ?? ''),
        frPhone = TextEditingController(text: outlet?.franchise?.phone ?? ''),
        frEmail = TextEditingController(text: outlet?.franchise?.email ?? ''),
        start = TextEditingController(
          text: outlet?.franchise?.startDate ?? dateToWire(today ?? DateTime.now()),
        ),
        royalty = TextEditingController(text: outlet?.franchise?.royaltyPercent ?? ''),
        marketing = TextEditingController(text: outlet?.franchise?.marketingFeePercent ?? '0'),
        markup = TextEditingController(text: outlet?.franchise?.supplyMarkupPercent ?? '0'),
        kind = outlet?.kind ?? OutletKind.outlet,
        ownership = outlet?.ownership ?? OutletOwnership.companyOwned,
        active = outlet?.isActive ?? true;

  final TextEditingController name;
  final TextEditingController code;
  final TextEditingController prefix;
  final TextEditingController address;
  final TextEditingController timezone;
  final TextEditingController legalName;
  final TextEditingController gstin;
  final TextEditingController stateCode;
  final TextEditingController phone;
  final TextEditingController franchisee;
  final TextEditingController contact;
  final TextEditingController frPhone;
  final TextEditingController frEmail;
  final TextEditingController start;
  final TextEditingController royalty;
  final TextEditingController marketing;
  final TextEditingController markup;

  OutletKind kind;
  OutletOwnership ownership;
  bool active;

  /// Field errors by key suffix (`name`, `code`, `prefix`, `gstin`, `state`,
  /// `fr-name`, `fr-royalty`, `fr-marketing`, `fr-markup`, `fr-start`).
  final Map<String, String> errors = {};

  bool get isFranchise => ownership == OutletOwnership.franchise;

  void dispose() {
    for (final c in [
      name, code, prefix, address, timezone, legalName, gstin, stateCode, phone,
      franchisee, contact, frPhone, frEmail, start, royalty, marketing, markup, //
    ]) {
      c.dispose();
    }
  }

  /// Validates the details step. Returns true when every field is fine.
  bool validateDetails(AppLocalizations l) {
    errors.removeWhere((k, _) => const {'name', 'code', 'prefix', 'gstin', 'state'}.contains(k));
    if (name.text.trim().isEmpty) errors['name'] = l.mo_form_err_name;
    if (!_codeRe.hasMatch(code.text.trim())) errors['code'] = l.mo_form_err_code;
    if (!_prefixRe.hasMatch(prefix.text.trim().toUpperCase())) errors['prefix'] = l.mo_form_err_prefix;
    final g = gstin.text.trim().toUpperCase();
    if (g.isNotEmpty && !_gstinRe.hasMatch(g)) errors['gstin'] = l.mo_form_err_gstin;
    final s = stateCode.text.trim();
    if (s.isNotEmpty && !RegExp(r'^[0-9]{2}$').hasMatch(s)) errors['state'] = l.mo_form_err_state;
    return !errors.keys.any(const {'name', 'code', 'prefix', 'gstin', 'state'}.contains);
  }

  static double? _pct(String v) => double.tryParse(v.trim());

  /// Validates the franchise terms. Returns true when every field is fine.
  bool validateFranchise(AppLocalizations l) {
    errors.removeWhere((k, _) => k.startsWith('fr-'));
    if (franchisee.text.trim().isEmpty) errors['fr-name'] = l.mo_form_err_franchisee;
    final r = _pct(royalty.text);
    if (r == null || r < 0 || r > 100) errors['fr-royalty'] = l.mo_form_err_percent;
    final m = _pct(marketing.text);
    if (m == null || m < 0 || m > 100) errors['fr-marketing'] = l.mo_form_err_percent;
    final u = _pct(markup.text);
    if (u == null || u < 0 || u > 1000) errors['fr-markup'] = l.mo_form_err_percent;
    if (!_dateRe.hasMatch(start.text.trim())) errors['fr-start'] = l.mo_form_err_date;
    return !errors.keys.any((k) => k.startsWith('fr-'));
  }

  String? _blank(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  FranchiseAgreement? agreement({String? id}) => isFranchise
      ? FranchiseAgreement(
          id: id,
          franchiseeName: franchisee.text.trim(),
          contactName: _blank(contact),
          phone: _blank(frPhone),
          email: _blank(frEmail),
          startDate: start.text.trim(),
          royaltyPercent: royalty.text.trim(),
          marketingFeePercent: marketing.text.trim().isEmpty ? '0' : marketing.text.trim(),
          supplyMarkupPercent: markup.text.trim().isEmpty ? '0' : markup.text.trim(),
        )
      : null;

  OutletInput toInput({bool forUpdate = false, bool withFranchise = true}) => OutletInput(
        name: name.text.trim(),
        code: code.text.trim().toUpperCase(),
        address: _blank(address),
        timezone: timezone.text.trim().isEmpty ? 'Asia/Kolkata' : timezone.text.trim(),
        kind: kind,
        ownership: ownership,
        legalName: _blank(legalName),
        gstin: gstin.text.trim().isEmpty ? null : gstin.text.trim().toUpperCase(),
        stateCode: _blank(stateCode),
        phone: _blank(phone),
        invoicePrefix: prefix.text.trim().toUpperCase(),
        franchise: withFranchise ? agreement() : null,
        isActive: forUpdate ? active : null,
      );
}

/// Details fields: names, codes, prefix, address and the legal identity.
class OutletDetailsFields extends StatelessWidget {
  const OutletDetailsFields({super.key, required this.form, required this.keyPrefix});

  final OutletForm form;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final gap = SizedBox(height: t.spacing.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          key: ValueKey('$keyPrefix-name'),
          label: l.mo_form_name,
          controller: form.name,
          errorText: form.errors['name'],
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-code'),
          label: l.mo_form_code,
          controller: form.code,
          errorText: form.errors['code'],
          helperText: l.mo_form_code_help,
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-prefix'),
          label: l.mo_form_prefix,
          controller: form.prefix,
          errorText: form.errors['prefix'],
          helperText: l.mo_form_prefix_help,
        ),
        gap,
        AppTextField(key: ValueKey('$keyPrefix-address'), label: l.mo_form_address, controller: form.address),
        gap,
        AppTextField(key: ValueKey('$keyPrefix-timezone'), label: l.mo_form_timezone, controller: form.timezone),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-legal'),
          label: l.mo_form_legal_name,
          controller: form.legalName,
          helperText: l.mo_form_legal_help,
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-gstin'),
          label: l.mo_form_gstin,
          controller: form.gstin,
          errorText: form.errors['gstin'],
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-state'),
          label: l.mo_form_state_code,
          controller: form.stateCode,
          errorText: form.errors['state'],
          helperText: l.mo_form_state_help,
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-phone'),
          label: l.mo_form_phone,
          controller: form.phone,
          keyboardType: TextInputType.phone,
        ),
      ],
    );
  }
}

/// Kind and ownership choosers.
class OutletTypeFields extends StatelessWidget {
  const OutletTypeFields({super.key, required this.form, required this.keyPrefix, required this.onChanged});

  final OutletForm form;
  final String keyPrefix;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.mo_form_kind, style: text.titleSmall),
        SizedBox(height: t.spacing.xs),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            PosChoiceChip(
              key: ValueKey('$keyPrefix-kind-${OutletKind.outlet.name}'),
              label: l.mo_outlet_kind_outlet,
              selected: form.kind == OutletKind.outlet,
              onTap: () {
                form.kind = OutletKind.outlet;
                onChanged();
              },
            ),
            PosChoiceChip(
              key: ValueKey('$keyPrefix-kind-${OutletKind.centralKitchen.name}'),
              label: l.mo_outlet_kind_ck,
              selected: form.kind == OutletKind.centralKitchen,
              onTap: () {
                form.kind = OutletKind.centralKitchen;
                onChanged();
              },
            ),
          ],
        ),
        SizedBox(height: t.spacing.xs),
        Text(
          form.kind == OutletKind.outlet ? l.mo_form_kind_outlet_help : l.mo_form_kind_ck_help,
          style: text.bodySmall?.copyWith(color: t.color.content.secondary),
        ),
        SizedBox(height: t.spacing.md),
        Text(l.mo_form_ownership, style: text.titleSmall),
        SizedBox(height: t.spacing.xs),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            PosChoiceChip(
              key: ValueKey('$keyPrefix-own-${OutletOwnership.companyOwned.name}'),
              label: l.mo_outlet_company,
              selected: form.ownership == OutletOwnership.companyOwned,
              onTap: () {
                form.ownership = OutletOwnership.companyOwned;
                onChanged();
              },
            ),
            PosChoiceChip(
              key: ValueKey('$keyPrefix-own-${OutletOwnership.franchise.name}'),
              label: l.mo_outlet_franchise,
              selected: form.ownership == OutletOwnership.franchise,
              onTap: () {
                form.ownership = OutletOwnership.franchise;
                onChanged();
              },
            ),
          ],
        ),
        SizedBox(height: t.spacing.xs),
        Text(
          form.isFranchise ? l.mo_form_own_franchise_help : l.mo_form_own_company_help,
          style: text.bodySmall?.copyWith(color: t.color.content.secondary),
        ),
      ],
    );
  }
}

/// The franchise agreement: franchisee, contact, royalty, marketing fee and supply markup.
class OutletFranchiseFields extends StatelessWidget {
  const OutletFranchiseFields({super.key, required this.form, required this.keyPrefix});

  final OutletForm form;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final gap = SizedBox(height: t.spacing.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          key: ValueKey('$keyPrefix-fr-name'),
          label: l.mo_fr_franchisee,
          controller: form.franchisee,
          errorText: form.errors['fr-name'],
        ),
        gap,
        AppTextField(key: ValueKey('$keyPrefix-fr-contact'), label: l.mo_fr_contact, controller: form.contact),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-fr-phone'),
          label: l.mo_fr_phone,
          controller: form.frPhone,
          keyboardType: TextInputType.phone,
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-fr-email'),
          label: l.mo_fr_email,
          controller: form.frEmail,
          keyboardType: TextInputType.emailAddress,
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-fr-start'),
          label: l.mo_fr_start,
          controller: form.start,
          hint: 'YYYY-MM-DD',
          errorText: form.errors['fr-start'],
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-fr-royalty'),
          label: l.mo_fr_royalty,
          controller: form.royalty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          errorText: form.errors['fr-royalty'],
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-fr-marketing'),
          label: l.mo_fr_marketing,
          controller: form.marketing,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          errorText: form.errors['fr-marketing'],
        ),
        gap,
        AppTextField(
          key: ValueKey('$keyPrefix-fr-markup'),
          label: l.mo_fr_markup,
          controller: form.markup,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          errorText: form.errors['fr-markup'],
          helperText: l.mo_fr_markup_help,
        ),
      ],
    );
  }
}
