import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../data/accounting_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';

/// What the bill dialog tells the Payables tab when it closes.
enum BillDialogResult { none, changed, pay }

/// Bill detail: amounts, debit notes, payments, the GRN link, and (with
/// payables EDIT) editing GST and amounts.
Future<BillDialogResult> showBillDetailDialog(BuildContext context, String billId) async {
  final r = await showDialog<BillDialogResult>(
    context: context,
    builder: (_) => BillDetailDialog(billId: billId),
  );
  return r ?? BillDialogResult.none;
}

class BillDetailDialog extends ConsumerStatefulWidget {
  const BillDetailDialog({super.key, required this.billId});

  final String billId;

  @override
  ConsumerState<BillDetailDialog> createState() => _BillDetailDialogState();
}

class _BillDetailDialogState extends ConsumerState<BillDetailDialog> {
  bool _editing = false;
  bool _busy = false;
  bool _changed = false;
  String? _error;
  final _invoice = TextEditingController();
  final _taxable = TextEditingController();
  final _gst = TextEditingController();
  final _notes = TextEditingController();
  String _due = '';

  @override
  void dispose() {
    _invoice.dispose();
    _taxable.dispose();
    _gst.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String _plain(String wire) {
    final v = moneyNum(wire);
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  }

  void _startEdit(AccBill b) {
    _invoice.text = b.vendorInvoiceNo ?? '';
    _taxable.text = _plain(b.taxableValue);
    _gst.text = _plain(b.gstAmount);
    _notes.text = b.notes ?? '';
    _due = b.dueDate;
    setState(() {
      _editing = true;
      _error = null;
    });
  }

  Future<void> _pickDue() async {
    final today = ref.read(accountingClockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: wireToDate(_due) ?? today,
      firstDate: DateTime(2020),
      lastDate: DateTime(today.year + 2),
    );
    if (picked != null && mounted) setState(() => _due = dateToWire(picked));
  }

  Future<void> _save(AccBill b) async {
    final l = context.accL10n;
    final problem = validateBillEdit(
      taxableText: _taxable.text,
      gstText: _gst.text,
      paid: moneyNum(b.paid),
      debitNotes: moneyNum(b.debitNotes),
      billDate: b.billDate,
      dueDate: _due,
    );
    if (problem != null) {
      setState(() => _error = switch (problem) {
            BillEditError.amountInvalid => l.acc_bill_err_amount,
            BillEditError.gstInvalid => l.acc_bill_err_gst,
            BillEditError.belowPaid => l.acc_err_bill_below_paid,
            BillEditError.dueBeforeBill => l.acc_bill_err_due,
          });
      return;
    }
    final taxable = wire2(parseRupeeInput(_taxable.text));
    final gst = wire2(parseRupeeInput(_gst.text));
    final edit = BillEdit(
      vendorInvoiceNo: _invoice.text.trim() == (b.vendorInvoiceNo ?? '') ? null : _invoice.text.trim(),
      dueDate: _due == b.dueDate ? null : _due,
      taxableValue: taxable == b.taxableValue ? null : taxable,
      gstAmount: gst == b.gstAmount ? null : gst,
      notes: _notes.text.trim() == (b.notes ?? '') ? null : _notes.text.trim(),
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).updateBill(b.id, edit);
      ref.invalidate(billDetailProvider(b.id));
      ref.invalidate(billsProvider);
      if (mounted) {
        setState(() {
          _busy = false;
          _editing = false;
          _changed = true;
        });
        showAppToast(context, l.acc_bill_saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = accErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final detail = ref.watch(billDetailProvider(widget.billId));
    final canEdit = can(ref, Perm.accountingPayables, AccessLevel.edit);
    final now = ref.watch(accountingClockProvider)();

    return detail.when(
      loading: () => const PosDialogFrame(
        title: '',
        child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      ),
      error: (e, _) => PosDialogFrame(
        title: l.acc_bill_title,
        actions: [
          AppButton(label: l.acc_close, onPressed: () => Navigator.of(context).pop(BillDialogResult.none)),
        ],
        child: ErrorState(
          message: accErrorMessage(l, e),
          onRetry: () => ref.invalidate(billDetailProvider(widget.billId)),
        ),
      ),
      data: (d) {
        final b = d.bill;
        final result = _changed ? BillDialogResult.changed : BillDialogResult.none;
        return PosDialogFrame(
          width: 600,
          title: l.acc_bill_dialog_title(b.number),
          subtitle: b.vendorName,
          actions: [
            AppButton(
              key: const ValueKey('acc-bill-close'),
              label: l.acc_close,
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(context).pop(result),
            ),
            if (canEdit && !_editing && b.status != BillStatuses.cancelled)
              AppButton(
                key: const ValueKey('acc-bill-edit'),
                label: l.acc_bill_edit,
                onPressed: () => _startEdit(b),
              ),
            if (canEdit && !_editing && !b.isSettled)
              AppButton(
                key: const ValueKey('acc-bill-pay'),
                label: l.acc_bill_pay,
                variant: AppButtonVariant.primary,
                onPressed: () => Navigator.of(context).pop(BillDialogResult.pay),
              ),
            if (_editing) ...[
              AppButton(
                label: l.acc_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: _busy ? null : () => setState(() => _editing = false),
              ),
              AppButton(
                key: const ValueKey('acc-bill-save'),
                label: l.acc_save,
                variant: AppButtonVariant.primary,
                loading: _busy,
                onPressed: _busy ? null : () => _save(b),
              ),
            ],
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge(label: accBillStatusLabel(l, b.status), tone: accBillStatusTone(b.status)),
                  if (b.grnNumber != null) Text(l.acc_bill_grn(b.grnNumber!), key: const ValueKey('acc-bill-grn')),
                ],
              ),
              SizedBox(height: t.spacing.md),
              if (_editing) ..._editForm(b) else ..._summary(d, now),
              AccErrorLine(_error),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _summary(BillDetail d, DateTime now) {
    final l = context.accL10n;
    final t = context.tokens;
    final b = d.bill;
    return [
      AccKeyValue(label: l.acc_bill_invoice_no, value: b.vendorInvoiceNo ?? '—'),
      AccKeyValue(label: l.acc_bill_date, value: accDate(b.billDate)),
      AccKeyValue(label: l.acc_bill_due_date, value: accDate(b.dueDate)),
      const Divider(),
      AccKeyValue(label: l.acc_bill_taxable, value: accWire(b.taxableValue, paise: true)),
      AccKeyValue(
        label: l.acc_bill_gst,
        value: accWire(b.gstAmount, paise: true),
        valueKey: const ValueKey('acc-bill-gst'),
      ),
      AccKeyValue(label: l.acc_bill_total, value: accWire(b.total, paise: true), strong: true),
      if (moneyNum(b.debitNotes) > 0)
        AccKeyValue(label: l.acc_bill_debit_notes, value: accRupees(-moneyNum(b.debitNotes), paise: true)),
      if (moneyNum(b.paid) > 0)
        AccKeyValue(label: l.acc_bill_paid, value: accRupees(-moneyNum(b.paid), paise: true)),
      AccKeyValue(
        label: l.acc_bill_outstanding,
        value: accRupees(b.outstanding, paise: true),
        strong: true,
        valueKey: const ValueKey('acc-bill-outstanding'),
      ),
      if (d.debitNotes.isNotEmpty) ...[
        SizedBox(height: t.spacing.md),
        Text(l.acc_bill_debit_notes_title, style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final n in d.debitNotes)
          AccKeyValue(
            label: '${accDate(n.date)} · ${n.number ?? ''}${n.reason == null ? '' : ' · ${n.reason}'}',
            value: accWire(n.amount, paise: true),
          ),
      ],
      if (d.allocations.isNotEmpty) ...[
        SizedBox(height: t.spacing.md),
        Text(l.acc_bill_payments_title, style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final a in d.allocations)
          AccKeyValue(
            label: '${accDate(a.date)} · ${a.number ?? ''}'
                '${a.mode == null ? '' : ' · ${accPayModeLabel(l, a.mode!)}'}'
                '${a.reference == null ? '' : ' · ${a.reference}'}',
            value: accWire(a.amount, paise: true),
          ),
      ],
    ];
  }

  List<Widget> _editForm(AccBill b) {
    final l = context.accL10n;
    final t = context.tokens;
    return [
      Text(l.acc_bill_edit_hint, style: TextStyle(color: t.color.content.secondary)),
      SizedBox(height: t.spacing.md),
      AppTextField(
        key: const ValueKey('acc-bill-edit-invoice'),
        label: l.acc_bill_invoice_no,
        controller: _invoice,
      ),
      SizedBox(height: t.spacing.md),
      Wrap(
        spacing: t.spacing.md,
        runSpacing: t.spacing.md,
        children: [
          SizedBox(
            width: 240,
            child: AppTextField(
              key: const ValueKey('acc-bill-edit-taxable'),
              label: l.acc_bill_taxable,
              controller: _taxable,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ),
          SizedBox(
            width: 240,
            child: AppTextField(
              key: const ValueKey('acc-bill-edit-gst'),
              label: l.acc_bill_gst,
              controller: _gst,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ),
        ],
      ),
      SizedBox(height: t.spacing.md),
      Row(
        children: [
          Expanded(child: Text(l.acc_bill_due_date, style: const TextStyle(fontWeight: FontWeight.w500))),
          AppButton(
            key: const ValueKey('acc-bill-edit-due'),
            label: accDate(_due),
            icon: Icons.calendar_today_outlined,
            onPressed: _pickDue,
          ),
        ],
      ),
      SizedBox(height: t.spacing.md),
      AppTextField(
        key: const ValueKey('acc-bill-edit-notes'),
        label: l.acc_exp_notes,
        controller: _notes,
      ),
    ];
  }
}

// --- Pay bills -------------------------------------------------------------------

/// Pay bills: pick a vendor, spread the payment over their open bills (oldest
/// due first, or per bill), choose where it is paid from. True when paid.
Future<bool> showPayBillsDialog(
  BuildContext context, {
  required List<AccBill> bills,
  String? billId,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => PayBillsDialog(bills: bills, billId: billId),
  );
  return ok ?? false;
}

class PayBillsDialog extends ConsumerStatefulWidget {
  const PayBillsDialog({super.key, required this.bills, this.billId});

  /// Every bill the tab knows; settled ones are ignored.
  final List<AccBill> bills;

  /// A bill to pay in full to start with.
  final String? billId;

  @override
  ConsumerState<PayBillsDialog> createState() => _PayBillsDialogState();
}

class _PayBillsDialogState extends ConsumerState<PayBillsDialog> {
  late final List<AccBill> _open;
  late String _vendorId;
  final Map<String, TextEditingController> _alloc = {};
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  String _paidFrom = PayableSources.bank;
  String _mode = PayableModes.neft;
  String _date = '';
  bool _busy = false;
  String? _error;
  String? _amountError;

  @override
  void initState() {
    super.initState();
    _open = [
      for (final b in widget.bills)
        if (!b.isSettled && b.outstanding > 0) b,
    ];
    AccBill? first;
    if (widget.billId != null) {
      for (final b in _open) {
        if (b.id == widget.billId) first = b;
      }
    }
    first ??= _open.isEmpty ? null : _open.first;
    _vendorId = first?.vendorId ?? '';
    _date = dateToWire(ref.read(accountingClockProvider)());
    _buildAllocControllers();
    if (first != null && widget.billId != null) {
      _alloc[first.id]!.text = _plain(first.outstanding);
      _amount.text = _plain(first.outstanding);
    }
  }

  @override
  void dispose() {
    for (final c in _alloc.values) {
      c.dispose();
    }
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  List<AccBill> get _vendorBills => [
        for (final b in _open)
          if (b.vendorId == _vendorId) b,
      ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));

  void _buildAllocControllers() {
    for (final c in _alloc.values) {
      c.dispose();
    }
    _alloc
      ..clear()
      ..addEntries([
        for (final b in _vendorBills) MapEntry(b.id, TextEditingController()),
      ]);
  }

  double get _allocTotal =>
      paise(_alloc.values.fold<double>(0, (a, c) => a + parseRupeeInput(c.text)));

  /// The amount field drives the split: oldest due first.
  void _onAmount(String text) {
    final amount = parseRupeeInput(text);
    final split = allocateOldestFirst(
      amount,
      [for (final b in _vendorBills) PayableBill(id: b.id, outstanding: b.outstanding, dueDate: b.dueDate)],
    );
    setState(() {
      _error = null;
      if (split == null) {
        _amountError = context.accL10n.acc_pay_err_over(accRupees(_vendorTotal, paise: true));
        return;
      }
      _amountError = null;
      for (final b in _vendorBills) {
        final v = split[b.id];
        _alloc[b.id]!.text = v == null ? '' : _plain(v);
      }
    });
  }

  double get _vendorTotal => paise(_vendorBills.fold<double>(0, (a, b) => a + b.outstanding));

  /// A bill's own field drives the total.
  void _onAlloc() {
    setState(() {
      _error = null;
      _amountError = null;
      final total = _allocTotal;
      _amount.text = total <= 0 ? '' : _plain(total);
    });
  }

  void _setVendor(String id) {
    setState(() {
      _vendorId = id;
      _amount.clear();
      _amountError = null;
      _error = null;
      _buildAllocControllers();
    });
  }

  Future<void> _pickDate() async {
    final today = ref.read(accountingClockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: wireToDate(_date) ?? today,
      firstDate: DateTime(2020),
      lastDate: DateTime(today.year, today.month, today.day),
    );
    if (picked != null && mounted) setState(() => _date = dateToWire(picked));
  }

  Future<void> _pay() async {
    final l = context.accL10n;
    if (_amountError != null) return;
    final total = _allocTotal;
    final allocations = <BillAllocation>[];
    for (final b in _vendorBills) {
      final v = parseRupeeInput(_alloc[b.id]!.text);
      if (v <= 0) continue;
      if (v > b.outstanding + 0.001) {
        setState(() => _error = l.acc_err_overpayment);
        return;
      }
      allocations.add(BillAllocation(billId: b.id, amount: wire2(v)));
    }
    if (total <= 0 || allocations.isEmpty) {
      setState(() => _error = l.acc_pay_err_amount);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).payVendor(VendorPaymentInput(
            vendorId: _vendorId,
            date: _date,
            amount: wire2(total),
            paidFrom: _paidFrom,
            mode: _mode,
            reference: _reference.text.trim(),
            allocations: allocations,
          ));
      ref.invalidate(billsProvider);
      ref.invalidate(billDetailProvider);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = accErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final now = ref.watch(accountingClockProvider)();
    final vendors = <String, String>{};
    for (final b in _open) {
      vendors.putIfAbsent(b.vendorId, () => b.vendorName);
    }
    final total = _allocTotal;

    return PosDialogFrame(
      width: 640,
      title: l.acc_pay_title,
      subtitle: l.acc_pay_subtitle,
      actions: [
        AppButton(
          label: l.acc_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('acc-pay-submit'),
          label: l.acc_pay_submit(accRupees(total, paise: true)),
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy || total <= 0 ? null : _pay,
        ),
      ],
      child: vendors.isEmpty
          ? EmptyState(title: l.acc_pay_none_title, message: l.acc_pay_none_body)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSelect<String>(
                  key: const ValueKey('acc-pay-vendor'),
                  label: l.acc_pay_vendor,
                  value: _vendorId,
                  items: [for (final e in vendors.entries) AppSelectItem(e.key, e.value)],
                  onChanged: (v) {
                    if (v != null && v != _vendorId) _setVendor(v);
                  },
                ),
                SizedBox(height: t.spacing.md),
                AppTextField(
                  key: const ValueKey('acc-pay-amount'),
                  label: l.acc_pay_amount,
                  helperText: l.acc_pay_amount_hint,
                  controller: _amount,
                  errorText: _amountError,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: _onAmount,
                ),
                SizedBox(height: t.spacing.md),
                Text(l.acc_pay_allocations, style: const TextStyle(fontWeight: FontWeight.w600)),
                SizedBox(height: t.spacing.xs),
                for (final b in _vendorBills) _allocRow(b, now),
                SizedBox(height: t.spacing.md),
                Wrap(
                  spacing: t.spacing.md,
                  runSpacing: t.spacing.md,
                  children: [
                    SizedBox(
                      width: 240,
                      child: AppSelect<String>(
                        key: const ValueKey('acc-pay-from'),
                        label: l.acc_pay_from,
                        value: _paidFrom,
                        items: [for (final s in PayableSources.all) AppSelectItem(s, accPaidFromLabel(l, s))],
                        onChanged: (v) => setState(() {
                          _paidFrom = v ?? _paidFrom;
                          // Cash goes with the CASH mode; bank goes with NEFT.
                          if (_paidFrom == PayableSources.bank && _mode == PayableModes.cash) _mode = PayableModes.neft;
                          if (_paidFrom != PayableSources.bank) _mode = PayableModes.cash;
                        }),
                      ),
                    ),
                    SizedBox(
                      width: 240,
                      child: AppSelect<String>(
                        key: const ValueKey('acc-pay-mode'),
                        label: l.acc_pay_mode,
                        value: _mode,
                        items: [for (final m in PayableModes.all) AppSelectItem(m, accPayModeLabel(l, m))],
                        onChanged: (v) => setState(() => _mode = v ?? _mode),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: t.spacing.md),
                AppTextField(
                  key: const ValueKey('acc-pay-reference'),
                  label: l.acc_pay_reference,
                  controller: _reference,
                ),
                SizedBox(height: t.spacing.md),
                Row(
                  children: [
                    Expanded(child: Text(l.acc_pay_date, style: const TextStyle(fontWeight: FontWeight.w500))),
                    AppButton(
                      key: const ValueKey('acc-pay-date'),
                      label: accDate(_date),
                      icon: Icons.calendar_today_outlined,
                      onPressed: _pickDate,
                    ),
                  ],
                ),
                AccErrorLine(_error),
              ],
            ),
    );
  }

  Widget _allocRow(AccBill b, DateTime now) {
    final l = context.accL10n;
    final t = context.tokens;
    final overdue = daysPastDue(b.dueDate, now);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.number, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  overdue > 0
                      ? l.acc_pay_row_overdue(accDate(b.dueDate), accRupees(b.outstanding, paise: true))
                      : l.acc_pay_row_due(accDate(b.dueDate), accRupees(b.outstanding, paise: true)),
                  style: TextStyle(color: t.color.content.secondary, fontSize: 12),
                ),
              ],
            ),
          ),
          SizedBox(width: t.spacing.sm),
          Expanded(
            flex: 4,
            child: Semantics(
              label: l.acc_pay_alloc_semantic(b.number),
              textField: true,
              child: TextField(
                key: ValueKey('acc-alloc-${b.id}'),
                controller: _alloc[b.id],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => _onAlloc(),
                decoration: InputDecoration(
                  isDense: true,
                  prefixText: '₹',
                  contentPadding: EdgeInsets.symmetric(horizontal: t.spacing.sm + 2, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(t.radius.md)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
