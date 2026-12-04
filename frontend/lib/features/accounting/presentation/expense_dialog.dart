import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/files/pick_file.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../data/accounting_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';

/// Opens the Record expense dialog (or Edit when [existing] is given).
/// Resolves to true when an expense was saved. [receiptPicker] replaces the
/// file picker in tests.
Future<bool> showExpenseDialog(
  BuildContext context, {
  AccExpense? existing,
  Future<PickedFileData?> Function()? receiptPicker,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => ExpenseDialog(existing: existing, receiptPicker: receiptPicker),
  );
  return saved ?? false;
}

/// Record or edit one expense: category, paid to, amount, GST, paid from,
/// receipt photo (uploaded the way GRN invoice photos are).
class ExpenseDialog extends ConsumerStatefulWidget {
  const ExpenseDialog({super.key, this.existing, this.receiptPicker});

  final AccExpense? existing;
  final Future<PickedFileData?> Function()? receiptPicker;

  @override
  ConsumerState<ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<ExpenseDialog> {
  final _paidTo = TextEditingController();
  final _amount = TextEditingController();
  final _gst = TextEditingController();
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  String? _category;
  String _paidFrom = PaidFrom.cashDrawer;
  String _date = '';
  String? _receiptUrl;
  String? _receiptName;
  bool _uploading = false;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _paidTo.text = e.paidTo;
      _amount.text = _plain(moneyNum(e.amount));
      _gst.text = moneyNum(e.gstAmount) > 0 ? _plain(moneyNum(e.gstAmount)) : '';
      _reference.text = e.reference ?? '';
      _notes.text = e.notes ?? '';
      _category = e.category;
      _paidFrom = e.paidFrom;
      _date = e.date;
      _receiptUrl = e.receiptUrl;
    } else {
      _date = dateToWire(ref.read(accountingClockProvider)());
    }
  }

  @override
  void dispose() {
    _paidTo.dispose();
    _amount.dispose();
    _gst.dispose();
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  bool get _fullAccess => can(ref, Perm.accountingExpenses, AccessLevel.edit);

  Map<ExpenseField, ExpenseFieldError> get _errors => validateExpense(
        category: _category,
        paidTo: _paidTo.text,
        amountText: _amount.text,
        gstText: _gst.text,
      );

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

  Future<void> _pickReceipt() async {
    final picker =
        widget.receiptPicker ?? () => pickImageFile(allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf']);
    final picked = await picker();
    if (picked == null || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await ref.read(accountingRepositoryProvider).uploadReceipt(picked);
      if (mounted) {
        setState(() {
          _receiptUrl = url;
          _receiptName = picked.name;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = accErrorMessage(context.accL10n, e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (_errors.isNotEmpty) return;
    final amount = parseRupeeInput(_amount.text);
    final gst = parseRupeeInput(_gst.text);
    final input = ExpenseInput(
      date: _date,
      category: _category!,
      paidTo: _paidTo.text.trim(),
      amount: wire2(amount),
      gstAmount: wire2(gst),
      paidFrom: _paidFrom,
      reference: _reference.text.trim(),
      receiptUrl: _receiptUrl,
      notes: _notes.text.trim(),
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(accountingRepositoryProvider);
      final e = widget.existing;
      if (e == null) {
        await repo.createExpense(input);
      } else {
        await repo.updateExpense(e.id, input);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = accErrorMessage(context.accL10n, e);
        });
      }
    }
  }

  String? _fieldMessage(ExpenseField f) {
    if (!_tried) return null;
    final l = context.accL10n;
    return switch (_errors[f]) {
      ExpenseFieldError.required => l.acc_exp_err_required,
      ExpenseFieldError.invalid => l.acc_exp_err_amount,
      ExpenseFieldError.gstTooHigh => l.acc_exp_err_gst,
      null => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final basics = ref.watch(accountingBasicsProvider).valueOrNull ?? const AccountingBasics();
    final full = _fullAccess;
    final sources = paidFromOptionsFor(full, widget.existing?.paidFrom);
    final amount = parseRupeeInput(_amount.text);
    final gst = parseRupeeInput(_gst.text);
    final editing = widget.existing != null;

    return PosDialogFrame(
      width: 560,
      title: editing ? l.acc_exp_edit_title : l.acc_exp_title,
      subtitle: l.acc_exp_subtitle,
      actions: [
        AppButton(
          label: l.acc_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('acc-exp-save'),
          label: editing ? l.acc_save : l.acc_exp_record,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy || _uploading ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l.acc_exp_date, style: const TextStyle(fontWeight: FontWeight.w500))),
              if (full)
                AppButton(
                  key: const ValueKey('acc-exp-date'),
                  label: accDate(_date),
                  icon: Icons.calendar_today_outlined,
                  onPressed: _pickDate,
                )
              else
                Text(accDate(_date), key: const ValueKey('acc-exp-date')),
            ],
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('acc-exp-category'),
            label: l.acc_exp_category,
            value: _category,
            errorText: _fieldMessage(ExpenseField.category),
            items: [for (final c in basics.categories) AppSelectItem(c.key, c.name)],
            onChanged: (v) => setState(() => _category = v),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-exp-paid-to'),
            label: l.acc_exp_paid_to,
            controller: _paidTo,
            errorText: _fieldMessage(ExpenseField.paidTo),
            onChanged: (_) => setState(() {}),
          ),
          SizedBox(height: t.spacing.md),
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            children: [
              SizedBox(
                width: 240,
                child: AppTextField(
                  key: const ValueKey('acc-exp-amount'),
                  label: l.acc_exp_amount,
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  errorText: _fieldMessage(ExpenseField.amount),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: 240,
                child: AppTextField(
                  key: const ValueKey('acc-exp-gst'),
                  label: l.acc_exp_gst,
                  controller: _gst,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  errorText: _fieldMessage(ExpenseField.gst),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (amount > 0 && gst > 0 && gst <= amount)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: Text(
                l.acc_exp_net(accRupees(amount - gst, paise: true)),
                key: const ValueKey('acc-exp-net'),
                style: TextStyle(color: t.color.content.secondary, fontSize: 12),
              ),
            ),
          SizedBox(height: t.spacing.md),
          if (sources.length == 1)
            AccKeyValue(label: l.acc_exp_paid_from, value: accPaidFromLabel(l, sources.first))
          else
            AppSelect<String>(
              key: const ValueKey('acc-exp-paid-from'),
              label: l.acc_exp_paid_from,
              value: sources.contains(_paidFrom) ? _paidFrom : sources.first,
              items: [for (final p in sources) AppSelectItem(p, accPaidFromLabel(l, p))],
              onChanged: (v) => setState(() => _paidFrom = v ?? _paidFrom),
            ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-exp-reference'),
            label: l.acc_exp_reference,
            controller: _reference,
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-exp-notes'),
            label: l.acc_exp_notes,
            controller: _notes,
          ),
          SizedBox(height: t.spacing.md),
          Text(l.acc_exp_receipt, style: const TextStyle(fontWeight: FontWeight.w500)),
          SizedBox(height: t.spacing.xs),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                key: const ValueKey('acc-exp-attach'),
                label: _receiptUrl == null ? l.acc_exp_attach : l.acc_exp_replace,
                icon: Icons.photo_camera_outlined,
                loading: _uploading,
                onPressed: _busy || _uploading ? null : _pickReceipt,
              ),
              if (_receiptUrl != null)
                AppButton(
                  key: const ValueKey('acc-exp-remove-receipt'),
                  label: l.acc_exp_remove,
                  variant: AppButtonVariant.ghost,
                  onPressed: _busy || _uploading ? null : () => setState(() {
                        _receiptUrl = null;
                        _receiptName = null;
                      }),
                ),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            _receiptUrl == null
                ? l.acc_exp_receipt_none
                : (_receiptName == null ? l.acc_exp_receipt_attached : l.acc_exp_receipt_named(_receiptName!)),
            key: const ValueKey('acc-exp-receipt-state'),
            style: TextStyle(color: t.color.content.secondary, fontSize: 12),
          ),
          AccErrorLine(_error),
        ],
      ),
    );
  }
}

/// Paid-from choices: everything for full access, the cash drawer only for a
/// cashier. An existing expense keeps its own source in the list.
List<String> paidFromOptionsFor(bool fullAccess, String? current) {
  final base = paidFromOptions(fullAccess: fullAccess);
  if (current != null && !base.contains(current) && PaidFrom.all.contains(current)) {
    return [...base, current];
  }
  return base;
}
