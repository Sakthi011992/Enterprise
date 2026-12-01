import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../tax/data/tax_repository.dart';
import '../data/ledger_models.dart';
import '../data/ledger_providers.dart';
import '../data/ledger_repository.dart';
import '../domain/ledger_rules.dart';
import 'ledger_l10n.dart';
import 'ledger_widgets.dart';

/// `/settings/accounting`: every field of `AccountingConfigValue` (PLAN 2.2).
/// Needs `accounting.ledger`; EDIT to save.
class AccountingSettingsScreen extends ConsumerWidget {
  const AccountingSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final canView = can(ref, Perm.accountingLedger, AccessLevel.view);
    final canEdit = can(ref, Perm.accountingLedger, AccessLevel.edit);
    final config = ref.watch(ledgerConfigProvider);
    final accounts = ref.watch(ledgerAccountsProvider);
    final taxClasses = ref.watch(taxClassesProvider);
    final error = config.error ?? accounts.error ?? taxClasses.error;

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.acc_l_set_no_access);
    } else if (error != null) {
      body = ErrorState(
        message: ledgerErrorMessage(l, error),
        onRetry: () {
          ref.invalidate(ledgerConfigProvider);
          ref.invalidate(ledgerAccountsProvider);
          ref.invalidate(taxClassesProvider);
        },
      );
    } else if (config.hasValue && accounts.hasValue && taxClasses.hasValue) {
      body = AccountingSettingsForm(
        initial: config.requireValue,
        accounts: accounts.requireValue,
        taxClasses: taxClasses.requireValue,
        canEdit: canEdit,
      );
    } else {
      body = const DelayedSkeleton(child: SkeletonList());
    }

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: l.acc_l_set_title, breadcrumb: l.acc_l_set_breadcrumb),
            SizedBox(height: t.spacing.sm),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// An expense category being edited. [key] is null for a new row (made from
/// the name on save).
class _CatRow {
  _CatRow({this.key, required String name, required this.accountId}) : name = TextEditingController(text: name);

  final String? key;
  final TextEditingController name;
  String accountId;

  void dispose() => name.dispose();
}

class AccountingSettingsForm extends ConsumerStatefulWidget {
  const AccountingSettingsForm({
    super.key,
    required this.initial,
    required this.accounts,
    required this.taxClasses,
    this.canEdit = true,
  });

  final LedgerConfig initial;
  final List<LedgerAccount> accounts;
  final List<TaxClass> taxClasses;
  final bool canEdit;

  @override
  ConsumerState<AccountingSettingsForm> createState() => _AccountingSettingsFormState();
}

class _AccountingSettingsFormState extends ConsumerState<AccountingSettingsForm> {
  late LedgerConfig _saved = widget.initial;
  late Map<String, String> _revenue = Map.of(widget.initial.revenueAccountByTaxClass);
  late int _fyMonth = widget.initial.financialYearStartMonth;
  late bool _lockPin = widget.initial.lockRequiresPin;
  late List<_CatRow> _cats = _catsFrom(widget.initial);
  late final TextEditingController _terms =
      TextEditingController(text: '${widget.initial.defaultPaymentTermsDays}');
  late final TextEditingController _tolerance =
      TextEditingController(text: widget.initial.cashDifferenceTolerance);
  late final TextEditingController _company = TextEditingController(text: widget.initial.tallyCompanyName);
  late final TextEditingController _salesType =
      TextEditingController(text: widget.initial.tallySalesVoucherType);
  late final TextEditingController _purchaseType =
      TextEditingController(text: widget.initial.tallyPurchaseVoucherType);

  final Map<String, String?> _errors = {};
  final Map<int, String?> _catErrors = {};
  String? _formError;
  bool _saving = false;

  static List<_CatRow> _catsFrom(LedgerConfig c) => [
        for (final e in c.expenseCategories) _CatRow(key: e.key, name: e.name, accountId: e.accountId),
      ];

  @override
  void dispose() {
    for (final c in [_terms, _tolerance, _company, _salesType, _purchaseType]) {
      c.dispose();
    }
    for (final row in _cats) {
      row.dispose();
    }
    super.dispose();
  }

  List<LedgerAccount> get _incomeAccounts =>
      widget.accounts.where((a) => !a.isGroup && a.type == AccountTypes.income).toList();

  List<LedgerAccount> get _expenseAccounts =>
      widget.accounts.where((a) => !a.isGroup && a.type == AccountTypes.expense).toList();

  void _touch() => setState(() => _formError = null);

  void _cancel() => setState(() {
        _revenue = Map.of(_saved.revenueAccountByTaxClass);
        _fyMonth = _saved.financialYearStartMonth;
        _lockPin = _saved.lockRequiresPin;
        for (final row in _cats) {
          row.dispose();
        }
        _cats = _catsFrom(_saved);
        _terms.text = '${_saved.defaultPaymentTermsDays}';
        _tolerance.text = _saved.cashDifferenceTolerance;
        _company.text = _saved.tallyCompanyName;
        _salesType.text = _saved.tallySalesVoucherType;
        _purchaseType.text = _saved.tallyPurchaseVoucherType;
        _errors.clear();
        _catErrors.clear();
        _formError = null;
      });

  void _addCategory() {
    final first = _expenseAccounts;
    setState(() {
      _cats.add(_CatRow(name: '', accountId: first.isEmpty ? '' : first.first.id));
      _formError = null;
    });
  }

  void _removeCategory(int i) => setState(() {
        _cats.removeAt(i).dispose();
        _catErrors.clear();
        _formError = null;
      });

  /// Tolerance text as kept in the config: whole rupees without decimals.
  static String _toleranceText(int paise) => paise % 100 == 0 ? '${paise ~/ 100}' : paiseText(paise);

  bool _validate() {
    final l = context.accLedgerL10n;
    final errors = <String, String?>{};
    final catErrors = <int, String?>{};

    final terms = int.tryParse(_terms.text.trim());
    errors['terms'] = terms == null || terms < 0 || terms > 365 ? l.acc_l_set_err_range(0, 365) : null;

    final tol = parsePaise(_tolerance.text);
    errors['tolerance'] = tol == null || tol < 0 || tol > 10000000 ? l.acc_l_set_err_tolerance : null;

    errors['sales'] = _salesType.text.trim().isEmpty ? l.acc_l_set_err_required : null;
    errors['purchase'] = _purchaseType.text.trim().isEmpty ? l.acc_l_set_err_required : null;

    final seen = <String>{};
    for (var i = 0; i < _cats.length; i++) {
      final name = _cats[i].name.text.trim();
      if (name.isEmpty) {
        catErrors[i] = l.acc_l_set_err_cat_name;
      } else if (!seen.add(name.toLowerCase())) {
        catErrors[i] = l.acc_l_set_err_cat_duplicate;
      } else if (_cats[i].accountId.isEmpty) {
        catErrors[i] = l.acc_l_set_err_cat_account;
      }
    }
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _catErrors
        ..clear()
        ..addAll(catErrors);
    });
    return errors.values.every((e) => e == null) && catErrors.isEmpty;
  }

  LedgerConfig _build() {
    final taken = {for (final c in _cats) if (c.key != null) c.key!};
    final categories = <LedgerExpenseCategory>[];
    for (final c in _cats) {
      var key = c.key;
      if (key == null) {
        key = categoryKeyFor(c.name.text, taken);
        taken.add(key);
      }
      categories.add(LedgerExpenseCategory(key: key, name: c.name.text.trim(), accountId: c.accountId));
    }
    return LedgerConfig(
      financialYearStartMonth: _fyMonth,
      revenueAccountByTaxClass: {
        for (final e in _revenue.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      },
      expenseCategories: categories,
      defaultPaymentTermsDays: int.parse(_terms.text.trim()),
      lockRequiresPin: _lockPin,
      cashDifferenceTolerance: _toleranceText(parsePaise(_tolerance.text)!),
      tallyCompanyName: _company.text.trim(),
      tallySalesVoucherType: _salesType.text.trim(),
      tallyPurchaseVoucherType: _purchaseType.text.trim(),
    );
  }

  Future<void> _save() async {
    if (!_validate()) return;
    final l = context.accLedgerL10n;
    final next = _build();
    setState(() => _saving = true);
    try {
      final saved = await ref.read(ledgerRepositoryProvider).saveConfig(next);
      if (!mounted) return;
      setState(() => _saved = saved);
      ref.invalidate(ledgerConfigProvider);
      showAppToast(context, l.acc_l_set_saved);
    } catch (e) {
      if (mounted) setState(() => _formError = ledgerErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _monthName(AppLocalizations l, int m) => switch (m) {
        1 => l.acc_l_month_1,
        2 => l.acc_l_month_2,
        3 => l.acc_l_month_3,
        4 => l.acc_l_month_4,
        5 => l.acc_l_month_5,
        6 => l.acc_l_month_6,
        7 => l.acc_l_month_7,
        8 => l.acc_l_month_8,
        9 => l.acc_l_month_9,
        10 => l.acc_l_month_10,
        11 => l.acc_l_month_11,
        _ => l.acc_l_month_12,
      };

  Widget _field(String key, String label, TextEditingController c, {String? hint, String? errorKey, TextInputType? type}) =>
      Padding(
        padding: EdgeInsets.only(top: context.tokens.spacing.sm + 4),
        child: AppTextField(
          key: ValueKey('aset-$key'),
          label: label,
          helperText: hint,
          controller: c,
          errorText: _errors[errorKey ?? key],
          keyboardType: type,
          onChanged: (_) => _touch(),
        ),
      );

  Widget _section(String title, Widget child, {String? subtitle}) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return LedgerSurface(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.titleMedium),
          if (subtitle != null)
            Text(subtitle, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.sm),
          child,
        ],
      ),
    );
  }

  Widget _revenueSection(AppLocalizations l, bool edit) {
    final t = context.tokens;
    final income = _incomeAccounts;
    final items = <AppSelectItem<String>>[
      AppSelectItem('', l.acc_l_set_rev_default),
      for (final a in income) AppSelectItem(a.id, a.label),
    ];
    final ids = items.map((i) => i.value).toSet();
    return _section(
      l.acc_l_set_rev_title,
      subtitle: l.acc_l_set_rev_hint,
      widget.taxClasses.isEmpty
          ? Text(l.acc_l_set_rev_none, key: const ValueKey('aset-tax-none'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final tc in widget.taxClasses)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.spacing.sm),
                    child: AppSelect<String>(
                      key: ValueKey('aset-tax-${tc.id}'),
                      label: l.acc_l_set_rev_class(tc.name),
                      value: ids.contains(_revenue[tc.id] ?? '') ? (_revenue[tc.id] ?? '') : '',
                      items: items,
                      onChanged: edit
                          ? (v) => setState(() {
                                if (v == null || v.isEmpty) {
                                  _revenue.remove(tc.id);
                                } else {
                                  _revenue[tc.id] = v;
                                }
                                _formError = null;
                              })
                          : (_) {},
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _categoriesSection(AppLocalizations l, bool edit) {
    final t = context.tokens;
    final expense = _expenseAccounts;
    final items = [for (final a in expense) AppSelectItem(a.id, a.label)];
    final ids = items.map((i) => i.value).toSet();
    return _section(
      l.acc_l_set_cat_title,
      subtitle: l.acc_l_set_cat_hint,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _cats.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: t.spacing.sm),
              child: LedgerSurface(
                key: ValueKey('aset-cat-$i'),
                padding: EdgeInsets.all(t.spacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: AppTextField(
                            key: ValueKey('aset-cat-name-$i'),
                            label: l.acc_l_set_cat_name,
                            controller: _cats[i].name,
                            errorText: _catErrors[i],
                            onChanged: (_) => _touch(),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('aset-cat-remove-$i'),
                          tooltip: l.acc_l_set_cat_remove,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: edit ? () => _removeCategory(i) : null,
                        ),
                      ],
                    ),
                    SizedBox(height: t.spacing.xs),
                    AppSelect<String>(
                      key: ValueKey('aset-cat-account-$i'),
                      label: l.acc_l_set_cat_account,
                      value: ids.contains(_cats[i].accountId) ? _cats[i].accountId : null,
                      items: items,
                      onChanged: edit
                          ? (v) => setState(() {
                                _cats[i].accountId = v ?? '';
                                _formError = null;
                              })
                          : (_) {},
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('aset-cat-add'),
              label: l.acc_l_set_cat_add,
              icon: Icons.add,
              size: AppControlSize.sm,
              onPressed: edit ? _addCategory : null,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    final edit = widget.canEdit && !_saving;

    final cards = <Widget>[
      _revenueSection(l, edit),
      _categoriesSection(l, edit),
      _section(
        l.acc_l_set_general_title,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSelect<int>(
              key: const ValueKey('aset-fy'),
              label: l.acc_l_set_fy,
              value: _fyMonth,
              items: [for (var m = 1; m <= 12; m++) AppSelectItem(m, _monthName(l, m))],
              onChanged: edit ? (v) => setState(() => _fyMonth = v ?? _fyMonth) : (_) {},
            ),
            _field('terms', l.acc_l_set_terms, _terms,
                hint: l.acc_l_set_terms_hint, type: TextInputType.number),
            _field('tolerance', l.acc_l_set_tolerance, _tolerance,
                hint: l.acc_l_set_tolerance_hint, type: const TextInputType.numberWithOptions(decimal: true)),
            Padding(
              padding: EdgeInsets.only(top: t.spacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.acc_l_set_lock_pin, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        Text(l.acc_l_set_lock_pin_hint, style: text.bodySmall),
                      ],
                    ),
                  ),
                  Switch(
                    key: const ValueKey('aset-lock-pin'),
                    value: _lockPin,
                    onChanged: edit ? (v) => setState(() => _lockPin = v) : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      _section(
        l.acc_l_set_tally_title,
        subtitle: l.acc_l_set_tally_hint,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field('tally-company', l.acc_l_set_tally_company, _company, hint: l.acc_l_set_tally_company_hint),
            _field('tally-sales', l.acc_l_set_tally_sales, _salesType, errorKey: 'sales'),
            _field('tally-purchase', l.acc_l_set_tally_purchase, _purchaseType, errorKey: 'purchase'),
          ],
        ),
      ),
    ];

    return ListView(
      children: [
        LayoutBuilder(builder: (context, c) {
          if (c.maxWidth < 760) {
            return Column(
              children: [for (final card in cards) ...[card, SizedBox(height: t.spacing.md)]],
            );
          }
          final half = ((c.maxWidth - t.spacing.md) / 2).floorToDouble();
          return Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [for (final card in cards) SizedBox(width: half, child: card)],
          );
        }),
        if (_formError != null) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(key: const ValueKey('aset-error'), message: _formError!),
        ],
        SizedBox(height: t.spacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              key: const ValueKey('aset-cancel'),
              label: l.acc_l_cancel,
              onPressed: edit ? _cancel : null,
            ),
            SizedBox(width: t.spacing.sm),
            AppButton(
              key: const ValueKey('aset-save'),
              label: l.acc_l_save,
              variant: AppButtonVariant.primary,
              loading: _saving,
              onPressed: widget.canEdit && !_saving ? _save : null,
            ),
          ],
        ),
        SizedBox(height: t.spacing.md),
      ],
    );
  }
}
