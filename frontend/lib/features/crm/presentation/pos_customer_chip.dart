import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/data/pos_models.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../data/crm_models.dart';
import '../data/crm_repository.dart';
import '../domain/crm_rules.dart';
import 'crm_l10n.dart';
import 'crm_widgets.dart';

/// The Customer chip on the POS ticket (PLAN 2.7): add a customer by phone or
/// name, quick-create one, or remove the one on the bill. Calls
/// `PUT /orders/:id/customer` and hands the new order to [onOrder].
class PosCustomerChip extends ConsumerStatefulWidget {
  const PosCustomerChip({
    super.key,
    required this.orderId,
    required this.customer,
    required this.canChange,
    required this.canCreate,
    required this.onOrder,
  });

  final String orderId;
  final OrderCustomerInfo? customer;

  /// The order is open and the user may take orders.
  final bool canChange;

  /// EDIT on `crm.customers`: may quick-create a profile.
  final bool canCreate;
  final ValueChanged<OrderView> onOrder;

  @override
  ConsumerState<PosCustomerChip> createState() => _PosCustomerChipState();
}

class _PosCustomerChipState extends ConsumerState<PosCustomerChip> {
  bool _busy = false;

  Future<void> _set(String? customerId) async {
    final l = context.crmL10n;
    setState(() => _busy = true);
    try {
      final order = await ref.read(crmRepositoryProvider).setOrderCustomer(widget.orderId, customerId);
      if (!mounted) return;
      widget.onOrder(order);
    } catch (e) {
      if (mounted) showAppToast(context, crmErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick() async {
    final picked = await showCustomerPickerDialog(context, canCreate: widget.canCreate);
    if (picked == null || !mounted) return;
    await _set(picked.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.crmL10n;
    final c = widget.customer;
    if (c == null) {
      if (!widget.canChange) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: AppButton(
          key: const ValueKey('pos-customer-add'),
          label: l.crm_pos_add_customer,
          icon: Icons.person_add_alt_1_outlined,
          size: AppControlSize.sm,
          loading: _busy,
          onPressed: _busy ? null : _pick,
        ),
      );
    }
    final summary = [
      c.name,
      if (c.tier != null && c.tier!.isNotEmpty) c.tier!,
      l.crm_pos_points(formatCount(c.pointsBalance)),
    ].join(' · ');
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const ValueKey('pos-customer-chip'),
        padding: EdgeInsets.only(left: t.spacing.sm + 2, right: widget.canChange ? 0 : t.spacing.sm + 2),
        decoration: BoxDecoration(
          color: context.ext.accentSubtle,
          borderRadius: BorderRadius.circular(t.radius.pill),
          border: Border.all(color: context.ext.accentSubtleBorder, width: t.borderWidth.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_outline, size: 18, color: context.ext.onAccentSubtle),
            SizedBox(width: t.spacing.xs),
            Flexible(
              child: Text(
                summary,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, color: context.ext.onAccentSubtle),
              ),
            ),
            if (widget.canChange)
              _busy
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : IconButton(
                      key: const ValueKey('pos-customer-remove'),
                      tooltip: l.crm_pos_remove_customer,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => _set(null),
                    ),
          ],
        ),
      ),
    );
  }
}

/// Search by phone or name, with quick-create. Returns the chosen (or newly
/// created) customer, or null when closed.
Future<CrmCustomer?> showCustomerPickerDialog(BuildContext context, {required bool canCreate}) =>
    showDialog<CrmCustomer>(
      context: context,
      builder: (_) => _CustomerPickerDialog(canCreate: canCreate),
    );

class _CustomerPickerDialog extends ConsumerStatefulWidget {
  const _CustomerPickerDialog({required this.canCreate});

  final bool canCreate;

  @override
  ConsumerState<_CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends ConsumerState<_CustomerPickerDialog> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _birthday = TextEditingController();
  bool _whatsapp = false;
  bool _searching = false;
  bool _creating = false;
  String? _error;
  List<CrmCustomer> _results = const [];

  /// True once a search for the current text finished with no match.
  bool _searched = false;
  int _seq = 0;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _birthday.dispose();
    super.dispose();
  }

  bool get _isPhone => crmNormalisePhone(_search.text.trim()) != null;

  Future<void> _run(String text) async {
    final trimmed = text.trim();
    final seq = ++_seq;
    if (trimmed.isEmpty) {
      setState(() {
        _results = const [];
        _searched = false;
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    final l = context.crmL10n;
    try {
      final repo = ref.read(crmRepositoryProvider);
      final List<CrmCustomer> found;
      if (crmNormalisePhone(trimmed) != null) {
        final one = await repo.lookup(trimmed);
        found = one == null ? const [] : [one];
      } else {
        final page = await repo.customers(CrmCustomerQuery(q: trimmed, pageSize: 8));
        found = page.data;
      }
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = found;
        _searched = true;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _searching = false;
        _error = crmErrorMessage(l, e);
      });
    }
  }

  bool get _canQuickCreate =>
      widget.canCreate &&
      _isPhone &&
      _searched &&
      _results.isEmpty &&
      !_searching &&
      birthdayToWire(_birthday.text) != '';

  Future<void> _create() async {
    final l = context.crmL10n;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final created = await ref.read(crmRepositoryProvider).create(CrmCustomerInput(
            name: _name.text.trim(),
            phone: _search.text.trim(),
            birthday: birthdayToWire(_birthday.text),
            consent: CrmConsent(whatsapp: _whatsapp),
          ));
      if (!mounted) return;
      showAppToast(context, l.crm_created_toast(created.name));
      Navigator.of(context).pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = crmErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    final showCreate = widget.canCreate && _isPhone && _searched && _results.isEmpty && !_searching;
    return PosDialogFrame(
      title: l.crm_pick_title,
      subtitle: l.crm_pick_subtitle,
      width: 480,
      actions: [
        AppButton(
          label: l.crm_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (showCreate)
          AppButton(
            key: const ValueKey('crm-pick-create'),
            label: l.crm_pick_create,
            variant: AppButtonVariant.primary,
            loading: _creating,
            onPressed: _canQuickCreate && _name.text.trim().isNotEmpty && !_creating ? _create : null,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('crm-pick-search'),
            label: l.crm_pick_search_label,
            hint: l.crm_pick_search_hint,
            controller: _search,
            autofocus: true,
            keyboardType: TextInputType.text,
            prefix: const Icon(Icons.search),
            onChanged: _run,
          ),
          SizedBox(height: t.spacing.sm),
          if (_searching) const LinearProgressIndicator(),
          if (_error != null) InlineAlert(message: _error!),
          for (final c in _results)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: ListTile(
                key: ValueKey('crm-pick-${c.id}'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(t.radius.md),
                  side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
                ),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [c.phoneMasked ?? l.crm_no_phone, l.crm_pos_points(formatCount(c.pointsBalance))].join(' · '),
                ),
                trailing: CrmTierBadge(tier: c.tier),
                onTap: () => Navigator.of(context).pop(c),
              ),
            ),
          if (_searched && _results.isEmpty && !_searching && !showCreate)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.sm),
              child: Text(
                _isPhone ? l.crm_pick_no_permission : l.crm_pick_no_match,
                key: const ValueKey('crm-pick-empty'),
                style: TextStyle(color: t.color.content.secondary),
              ),
            ),
          if (showCreate) ...[
            SizedBox(height: t.spacing.sm),
            Text(l.crm_pick_not_found, style: TextStyle(color: t.color.content.secondary)),
            SizedBox(height: t.spacing.sm),
            AppTextField(
              key: const ValueKey('crm-pick-name'),
              label: l.crm_form_name,
              controller: _name,
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.sm),
            AppTextField(
              key: const ValueKey('crm-pick-birthday'),
              label: l.crm_form_birthday,
              hint: l.crm_form_birthday_hint,
              controller: _birthday,
              errorText: birthdayToWire(_birthday.text) == '' ? l.crm_err_field_invalid : null,
              onChanged: (_) => setState(() {}),
            ),
            CrmCheckRow(
              key: const ValueKey('crm-pick-whatsapp'),
              label: l.crm_consent_whatsapp,
              value: _whatsapp,
              onChanged: (v) => setState(() => _whatsapp = v),
            ),
          ],
        ],
      ),
    );
  }
}
