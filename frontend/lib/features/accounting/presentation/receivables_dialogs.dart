import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../crm/data/crm_models.dart';
import '../../crm/data/crm_repository.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../data/accounting_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';

// --- statement -------------------------------------------------------------------

/// A customer's house-account statement: every charge and settlement with a
/// running balance.
Future<void> showStatementDialog(BuildContext context, HouseAccount account) => showDialog<void>(
      context: context,
      builder: (_) => StatementDialog(account: account),
    );

class StatementDialog extends ConsumerWidget {
  const StatementDialog({super.key, required this.account});

  final HouseAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.accL10n;
    final t = context.tokens;
    final statement = ref.watch(houseStatementProvider(account.customerId));
    return PosDialogFrame(
      width: 640,
      title: l.acc_stmt_title(account.name),
      actions: [
        AppButton(
          key: const ValueKey('acc-stmt-close'),
          label: l.acc_close,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: statement.when(
        loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => ErrorState(
          message: accErrorMessage(l, e),
          onRetry: () => ref.invalidate(houseStatementProvider(account.customerId)),
        ),
        data: (s) {
          if (s.entries.isEmpty) {
            return EmptyState(title: l.acc_stmt_empty_title, message: l.acc_stmt_empty_body);
          }
          TextStyle style(bool head) => TextStyle(
                fontSize: head ? 12 : 14,
                fontWeight: head ? FontWeight.w600 : FontWeight.w400,
                color: head ? t.color.content.secondary : t.color.content.primary,
              );
          Widget cells(List<String> texts, {bool head = false, Key? key}) => Padding(
                key: key,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(flex: 2, child: Text(texts[0], style: style(head))),
                    Expanded(flex: 3, child: Text(texts[1], style: style(head))),
                    Expanded(flex: 2, child: Text(texts[2], textAlign: TextAlign.end, style: style(head))),
                    Expanded(flex: 2, child: Text(texts[3], textAlign: TextAlign.end, style: style(head))),
                  ],
                ),
              );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cells([l.acc_stmt_col_date, l.acc_stmt_col_entry, l.acc_stmt_col_amount, l.acc_stmt_col_balance],
                  head: true),
              const Divider(height: 1),
              for (var i = 0; i < s.entries.length; i++)
                cells(
                  [
                    accDate(s.entries[i].date),
                    [
                      accEntryKindLabel(l, s.entries[i].kind),
                      if (s.entries[i].mode != null) accSettleModeLabel(l, s.entries[i].mode!),
                      if (s.entries[i].reference != null) s.entries[i].reference!,
                    ].join(' · '),
                    accWire(s.entries[i].amount, paise: true),
                    accWire(s.entries[i].balance, paise: true),
                  ],
                  key: ValueKey('acc-stmt-row-$i'),
                ),
              const Divider(height: 1),
              SizedBox(height: t.spacing.sm),
              AccKeyValue(
                label: l.acc_stmt_closing,
                value: accWire(s.closingBalance, paise: true),
                strong: true,
                valueKey: const ValueKey('acc-stmt-closing'),
              ),
            ],
          );
        },
      ),
    );
  }
}

// --- settlement -------------------------------------------------------------------

/// Record a settlement against a house account. True when recorded.
Future<bool> showSettlementDialog(BuildContext context, HouseAccount account) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => SettlementDialog(account: account),
  );
  return ok ?? false;
}

class SettlementDialog extends ConsumerStatefulWidget {
  const SettlementDialog({super.key, required this.account});

  final HouseAccount account;

  @override
  ConsumerState<SettlementDialog> createState() => _SettlementDialogState();
}

class _SettlementDialogState extends ConsumerState<SettlementDialog> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  String _mode = SettlementModes.bank;
  String _date = '';
  bool _busy = false;
  String? _error;
  String? _amountError;

  @override
  void initState() {
    super.initState();
    final b = widget.account.balanceValue;
    _amount.text = b == b.roundToDouble() ? b.toStringAsFixed(0) : b.toStringAsFixed(2);
    _date = dateToWire(ref.read(accountingClockProvider)());
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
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

  Future<void> _save() async {
    final l = context.accL10n;
    final problem = validateSettlement(amountText: _amount.text, balance: widget.account.balanceValue);
    if (problem != null) {
      setState(() => _amountError = switch (problem) {
            SettlementError.amountInvalid => l.acc_settle_err_amount,
            SettlementError.exceedsBalance => l.acc_settle_err_exceeds(accWire(widget.account.balance, paise: true)),
          });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _amountError = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).settleHouse(
            widget.account.customerId,
            SettlementInput(
              date: _date,
              amount: wire2(parseRupeeInput(_amount.text)),
              mode: _mode,
              reference: _reference.text.trim(),
            ),
          );
      ref.invalidate(houseAccountsProvider);
      ref.invalidate(houseStatementProvider);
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
    return PosDialogFrame(
      width: 520,
      title: l.acc_settle_title,
      subtitle: l.acc_settle_subtitle(widget.account.name, accWire(widget.account.balance, paise: true)),
      actions: [
        AppButton(
          label: l.acc_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('acc-settle-save'),
          label: l.acc_settle_record,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('acc-settle-amount'),
            label: l.acc_settle_amount,
            controller: _amount,
            errorText: _amountError,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _amountError = null),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('acc-settle-mode'),
            label: l.acc_settle_mode,
            value: _mode,
            items: [for (final m in SettlementModes.all) AppSelectItem(m, accSettleModeLabel(l, m))],
            onChanged: (v) => setState(() => _mode = v ?? _mode),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-settle-reference'),
            label: l.acc_settle_reference,
            controller: _reference,
          ),
          SizedBox(height: t.spacing.md),
          Row(
            children: [
              Expanded(child: Text(l.acc_settle_date, style: const TextStyle(fontWeight: FontWeight.w500))),
              AppButton(
                key: const ValueKey('acc-settle-date'),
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
}

// --- enable and limit --------------------------------------------------------------

/// Turn a customer's house account on or off and set the credit limit. True
/// when saved. [account] is null for a customer without an account yet.
Future<bool> showHouseLimitDialog(
  BuildContext context, {
  required String customerId,
  required String name,
  HouseAccount? account,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => HouseLimitDialog(customerId: customerId, name: name, account: account),
  );
  return ok ?? false;
}

class HouseLimitDialog extends ConsumerStatefulWidget {
  const HouseLimitDialog({super.key, required this.customerId, required this.name, this.account});

  final String customerId;
  final String name;
  final HouseAccount? account;

  @override
  ConsumerState<HouseLimitDialog> createState() => _HouseLimitDialogState();
}

class _HouseLimitDialogState extends ConsumerState<HouseLimitDialog> {
  final _limit = TextEditingController();
  bool _enabled = true;
  bool _busy = false;
  String? _error;
  String? _limitError;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    if (a != null) {
      _enabled = a.enabled;
      final v = a.limitValue;
      if (v != null) _limit.text = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.accL10n;
    final (limit, problem) = parseCreditLimit(_limit.text);
    if (problem != null) {
      setState(() => _limitError = l.acc_limit_err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _limitError = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).setHouseAccount(
            widget.customerId,
            enabled: _enabled,
            creditLimit: limit,
          );
      ref.invalidate(houseAccountsProvider);
      ref.invalidate(customerHouseAccountProvider);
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
    return PosDialogFrame(
      width: 480,
      title: l.acc_limit_title,
      subtitle: widget.name,
      actions: [
        AppButton(
          label: l.acc_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('acc-limit-save'),
          label: l.acc_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const ValueKey('acc-limit-enabled'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.acc_limit_enabled),
              subtitle: Text(l.acc_limit_enabled_hint),
              value: _enabled,
              onChanged: _busy ? null : (v) => setState(() => _enabled = v),
            ),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('acc-limit-amount'),
            label: l.acc_limit_amount,
            helperText: l.acc_limit_amount_hint,
            controller: _limit,
            errorText: _limitError,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _limitError = null),
          ),
          AccErrorLine(_error),
        ],
      ),
    );
  }
}

// --- add an account ---------------------------------------------------------------

/// Pick a customer to give a house account. Resolves to the customer, or null.
Future<CrmCustomer?> showCustomerPickerDialog(BuildContext context) => showDialog<CrmCustomer>(
      context: context,
      builder: (_) => const CustomerPickerDialog(),
    );

class CustomerPickerDialog extends ConsumerStatefulWidget {
  const CustomerPickerDialog({super.key});

  @override
  ConsumerState<CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends ConsumerState<CustomerPickerDialog> {
  final _query = TextEditingController();
  List<CrmCustomer> _results = const [];
  bool _searched = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final l = context.accL10n;
    final q = _query.text.trim();
    if (q.length < 2) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await ref.read(crmRepositoryProvider).customers(CrmCustomerQuery(q: q));
      if (mounted) {
        setState(() {
          _results = [for (final c in page.data) if (!c.erased) c];
          _searched = true;
          _busy = false;
        });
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
    return PosDialogFrame(
      width: 520,
      title: l.acc_pick_title,
      subtitle: l.acc_pick_subtitle,
      actions: [
        AppButton(
          label: l.acc_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('acc-pick-search'),
            label: l.acc_pick_search,
            controller: _query,
            onSubmitted: (_) => _search(),
            suffix: IconButton(
              key: const ValueKey('acc-pick-go'),
              icon: const Icon(Icons.search),
              tooltip: l.acc_pick_go,
              onPressed: _busy ? null : _search,
            ),
          ),
          AccErrorLine(_error),
          SizedBox(height: t.spacing.sm),
          if (_searched && _results.isEmpty) Text(l.acc_pick_none, key: const ValueKey('acc-pick-none')),
          for (final c in _results)
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                key: ValueKey('acc-pick-${c.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(c.name),
                subtitle: c.phoneMasked == null ? null : Text(c.phoneMasked!),
                onTap: () => Navigator.of(context).pop(c),
              ),
            ),
        ],
      ),
    );
  }
}
