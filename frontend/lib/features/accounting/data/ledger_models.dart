import '../../pos/data/pos_models.dart' show asMap, asMaps;
import '../domain/ledger_rules.dart';

// Models for the ledger screens (PLAN 2.2, 2.5, 2.7). Money arrives as strings
// (Decimal) and is kept as 2-decimal strings; arithmetic goes through paise.

String _s(Object? v, [String fallback = '']) => v == null ? fallback : v.toString();

String? _sn(Object? v) {
  final s = v?.toString();
  return s == null || s.isEmpty ? null : s;
}

int _i(Object? v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

/// `YYYY-MM-DD` from a date or an ISO timestamp.
String _date(Object? v) {
  final s = _s(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

class AccountTypes {
  static const asset = 'ASSET';
  static const liability = 'LIABILITY';
  static const equity = 'EQUITY';
  static const income = 'INCOME';
  static const expense = 'EXPENSE';
  static const all = [asset, liability, equity, income, expense];
}

/// One ledger account (PLAN 2.1 `LedgerAccount`) with its balance as of the
/// requested date, on the account's normal side.
class LedgerAccount {
  const LedgerAccount({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    this.parentId,
    this.isGroup = false,
    this.systemKey,
    this.tallyName,
    this.active = true,
    this.balance = '0.00',
  });

  final String id;
  final String code;
  final String name;
  final String type;
  final String? parentId;
  final bool isGroup;
  final String? systemKey;
  final String? tallyName;
  final bool active;
  final String balance;

  bool get isSystem => systemKey != null;
  int get balancePaise => parsePaise(balance) ?? 0;

  /// The name Tally shows for this account (default: the name).
  String get effectiveTallyName => tallyName ?? name;

  String get label => '$code · $name';

  LedgerAccount copyWith({
    String? name,
    String? type,
    String? tallyName,
    bool clearTallyName = false,
    bool? active,
    String? balance,
  }) =>
      LedgerAccount(
        id: id,
        code: code,
        name: name ?? this.name,
        type: type ?? this.type,
        parentId: parentId,
        isGroup: isGroup,
        systemKey: systemKey,
        tallyName: clearTallyName ? null : (tallyName ?? this.tallyName),
        active: active ?? this.active,
        balance: balance ?? this.balance,
      );

  factory LedgerAccount.fromJson(Map<String, dynamic> j) => LedgerAccount(
        id: _s(j['id']),
        code: _s(j['code']),
        name: _s(j['name']),
        type: _s(j['type'], AccountTypes.asset),
        parentId: _sn(j['parentId']),
        isGroup: j['isGroup'] == true,
        systemKey: _sn(j['systemKey']),
        tallyName: _sn(j['tallyName']),
        active: j['active'] != false,
        balance: moneyText(j['balance']),
      );

  /// Flattens `GET /accounting/accounts`: a list, `{data: [...]}`, with or
  /// without nested `children`. Sorted by code.
  static List<LedgerAccount> listFrom(Object? body) {
    final raw = body is Map ? (body['data'] ?? body['accounts'] ?? body['items']) : body;
    final out = <LedgerAccount>[];
    void walk(List<Map<String, dynamic>> rows, String? parent) {
      for (final row in rows) {
        final a = LedgerAccount.fromJson(row);
        out.add(a.parentId == null && parent != null
            ? LedgerAccount(
                id: a.id,
                code: a.code,
                name: a.name,
                type: a.type,
                parentId: parent,
                isGroup: a.isGroup,
                systemKey: a.systemKey,
                tallyName: a.tallyName,
                active: a.active,
                balance: a.balance,
              )
            : a);
        walk(asMaps(row['children']), a.id);
      }
    }

    walk(asMaps(raw), null);
    out.sort((a, b) => a.code.compareTo(b.code));
    return out;
  }
}

/// Body of `POST /accounting/accounts`.
class AccountDraft {
  const AccountDraft({
    required this.code,
    required this.name,
    required this.type,
    this.parentId,
    this.tallyName,
  });

  final String code;
  final String name;
  final String type;
  final String? parentId;
  final String? tallyName;

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'type': type,
        if (parentId != null) 'parentId': parentId,
        if (tallyName != null && tallyName!.isNotEmpty) 'tallyName': tallyName,
      };
}

/// One posted line of an account with the running balance after it.
class LedgerLine {
  const LedgerLine({
    required this.id,
    required this.journalId,
    required this.number,
    required this.date,
    required this.narration,
    this.memo,
    this.debit = '0.00',
    this.credit = '0.00',
    this.balance = '0.00',
    this.partyType,
    this.partyId,
    this.partyName,
    this.bankLineId,
  });

  /// Journal line id (what bank matching refers to).
  final String id;
  final String journalId;
  final String number;
  final String date;
  final String narration;
  final String? memo;
  final String debit;
  final String credit;
  final String balance;
  final String? partyType;
  final String? partyId;
  final String? partyName;
  final String? bankLineId;

  int get debitPaise => parsePaise(debit) ?? 0;
  int get creditPaise => parsePaise(credit) ?? 0;

  factory LedgerLine.fromJson(Map<String, dynamic> j) {
    final entry = asMap(j['entry']);
    return LedgerLine(
      id: _s(j['id'] ?? j['lineId'] ?? j['journalLineId']),
      journalId: _s(j['journalId'] ?? j['entryId'] ?? entry['id']),
      number: _s(j['number'] ?? j['journalNumber'] ?? entry['number']),
      date: _date(j['date'] ?? entry['date']),
      narration: _s(j['narration'] ?? entry['narration']),
      memo: _sn(j['memo']),
      debit: moneyText(j['debit']),
      credit: moneyText(j['credit']),
      balance: moneyText(j['balance'] ?? j['runningBalance']),
      partyType: _sn(j['partyType']),
      partyId: _sn(j['partyId']),
      partyName: _sn(j['partyName']),
      bankLineId: _sn(j['bankLineId']),
    );
  }
}

/// A page of `GET /accounting/ledger`.
class LedgerPage {
  const LedgerPage({
    required this.lines,
    this.openingBalance = '0.00',
    this.closingBalance,
    this.page = 1,
    this.pageSize = 50,
    this.total = 0,
  });

  final List<LedgerLine> lines;
  final String openingBalance;
  final String? closingBalance;
  final int page;
  final int pageSize;
  final int total;

  int get pageCount => total <= 0 ? 1 : ((total + pageSize - 1) ~/ pageSize);
  bool get hasPrevious => page > 1;
  bool get hasNext => page < pageCount;

  factory LedgerPage.fromJson(Map<String, dynamic> j) {
    final lines = [for (final r in asMaps(j['data'] ?? j['lines'] ?? j['items'])) LedgerLine.fromJson(r)];
    final pageSize = _i(j['pageSize'] ?? j['limit'], 50);
    return LedgerPage(
      lines: lines,
      openingBalance: moneyText(j['openingBalance'] ?? j['opening']),
      closingBalance: j['closingBalance'] == null ? null : moneyText(j['closingBalance']),
      page: _i(j['page'], 1),
      pageSize: pageSize <= 0 ? 50 : pageSize,
      total: _i(j['total'], lines.length),
    );
  }
}

class JournalSources {
  static const manual = 'MANUAL';
  static const dayClose = 'DAY_CLOSE';
  static const bankMatch = 'BANK_MATCH';
}

class JournalLineView {
  const JournalLineView({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    this.debit = '0.00',
    this.credit = '0.00',
    this.memo,
    this.partyType,
    this.partyId,
  });

  final String accountId;
  final String accountCode;
  final String accountName;
  final String debit;
  final String credit;
  final String? memo;
  final String? partyType;
  final String? partyId;

  factory JournalLineView.fromJson(Map<String, dynamic> j) {
    final account = asMap(j['account']);
    return JournalLineView(
      accountId: _s(j['accountId'] ?? account['id']),
      accountCode: _s(j['accountCode'] ?? account['code']),
      accountName: _s(j['accountName'] ?? account['name']),
      debit: moneyText(j['debit']),
      credit: moneyText(j['credit']),
      memo: _sn(j['memo']),
      partyType: _sn(j['partyType']),
      partyId: _sn(j['partyId']),
    );
  }
}

/// A journal with its lines (`GET /accounting/journals/:id`).
class JournalView {
  const JournalView({
    required this.id,
    required this.number,
    required this.date,
    required this.source,
    required this.narration,
    required this.lines,
    this.reversalOfId,
    this.reversalOfNumber,
    this.reversedById,
  });

  final String id;
  final String number;
  final String date;
  final String source;
  final String narration;
  final List<JournalLineView> lines;
  final String? reversalOfId;
  final String? reversalOfNumber;
  final String? reversedById;

  int get totalDebitPaise => lines.fold(0, (a, l) => a + (parsePaise(l.debit) ?? 0));
  int get totalCreditPaise => lines.fold(0, (a, l) => a + (parsePaise(l.credit) ?? 0));

  /// A journal that is itself a reversal, or was already reversed, can't be
  /// reversed again.
  bool get canReverse => reversalOfId == null && reversedById == null;

  factory JournalView.fromJson(Map<String, dynamic> j) => JournalView(
        id: _s(j['id']),
        number: _s(j['number']),
        date: _date(j['date']),
        source: _s(j['source'], JournalSources.manual),
        narration: _s(j['narration']),
        lines: [for (final r in asMaps(j['lines'])) JournalLineView.fromJson(r)],
        reversalOfId: _sn(j['reversalOfId']),
        reversalOfNumber: _sn(j['reversalOfNumber']) ?? _sn(asMap(j['reversalOf'])['number']),
        reversedById: _sn(j['reversedById']) ?? _sn(asMap(j['reversedBy'])['id']),
      );
}

/// Body of `POST /accounting/journals`.
class JournalDraft {
  const JournalDraft({required this.date, required this.narration, required this.lines});

  final String date;
  final String narration;
  final List<JournalDraftLine> lines;

  Map<String, dynamic> toJson() => {
        'date': date,
        'narration': narration,
        'lines': [for (final l in lines) l.toJson()],
      };
}

class JournalDraftLine {
  const JournalDraftLine({required this.accountId, this.debit, this.credit, this.memo});

  final String accountId;

  /// 2-decimal strings; the side that is not used is null.
  final String? debit;
  final String? credit;
  final String? memo;

  Map<String, dynamic> toJson() => {
        'accountId': accountId,
        if (debit != null) 'debit': debit,
        if (credit != null) 'credit': credit,
        if (memo != null && memo!.isNotEmpty) 'memo': memo,
      };
}

// --- Reports ------------------------------------------------------------------

class PlRow {
  const PlRow({required this.code, required this.name, required this.amount});

  final String code;
  final String name;
  final String amount;

  int get paise => parsePaise(amount) ?? 0;

  factory PlRow.fromJson(Map<String, dynamic> j) {
    final account = asMap(j['account']);
    return PlRow(
      code: _s(j['code'] ?? account['code']),
      name: _s(j['name'] ?? account['name']),
      amount: moneyText(j['amount'] ?? j['balance'] ?? j['total']),
    );
  }

  static List<PlRow> listFrom(Object? raw) => [for (final r in asMaps(raw)) PlRow.fromJson(r)];
}

/// `GET /accounting/reports/pl`: `plFrom` plus a comparison to the previous
/// period (same shape, under `comparison`).
class PlReport {
  const PlReport({
    required this.from,
    required this.to,
    required this.income,
    required this.cogs,
    required this.expenses,
    required this.totalIncome,
    required this.totalCogs,
    required this.grossProfit,
    required this.totalExpenses,
    required this.netProfit,
    this.grossMarginPct,
    this.comparison,
  });

  final String from;
  final String to;
  final List<PlRow> income;
  final List<PlRow> cogs;
  final List<PlRow> expenses;
  final String totalIncome;
  final String totalCogs;
  final String grossProfit;
  final String totalExpenses;
  final String netProfit;

  /// From the server when given, else worked out from the amounts.
  final String? grossMarginPct;
  final PlReport? comparison;

  int get totalIncomePaise => parsePaise(totalIncome) ?? 0;
  int get grossProfitPaise => parsePaise(grossProfit) ?? 0;
  int get netProfitPaise => parsePaise(netProfit) ?? 0;

  String get margin => grossMarginPct ?? marginPercent(grossProfitPaise, totalIncomePaise);

  factory PlReport.fromJson(Map<String, dynamic> j, {bool withComparison = true}) {
    final income = PlRow.listFrom(j['income']);
    final cogs = PlRow.listFrom(j['cogs']);
    final expenses = PlRow.listFrom(j['expenses']);
    int sum(List<PlRow> rows) => rows.fold(0, (a, r) => a + r.paise);
    final totalIncome = j['totalIncome'] != null ? moneyText(j['totalIncome']) : paiseText(sum(income));
    final totalCogs = j['totalCogs'] != null ? moneyText(j['totalCogs']) : paiseText(sum(cogs));
    final totalExpenses =
        j['totalExpenses'] != null ? moneyText(j['totalExpenses']) : paiseText(sum(expenses));
    final gross = j['grossProfit'] != null
        ? moneyText(j['grossProfit'])
        : paiseText((parsePaise(totalIncome) ?? 0) - (parsePaise(totalCogs) ?? 0));
    final net = j['netProfit'] != null
        ? moneyText(j['netProfit'])
        : paiseText((parsePaise(gross) ?? 0) - (parsePaise(totalExpenses) ?? 0));
    final prev = asMap(j['comparison'] ?? j['previous']);
    return PlReport(
      from: _date(j['from']),
      to: _date(j['to']),
      income: income,
      cogs: cogs,
      expenses: expenses,
      totalIncome: totalIncome,
      totalCogs: totalCogs,
      grossProfit: gross,
      totalExpenses: totalExpenses,
      netProfit: net,
      grossMarginPct: j['grossMarginPct'] == null ? null : _s(j['grossMarginPct']),
      comparison: withComparison && prev.isNotEmpty ? PlReport.fromJson(prev, withComparison: false) : null,
    );
  }
}

class TrialBalanceRow {
  const TrialBalanceRow({
    required this.code,
    required this.name,
    required this.type,
    this.debit = '0.00',
    this.credit = '0.00',
  });

  final String code;
  final String name;
  final String type;
  final String debit;
  final String credit;

  factory TrialBalanceRow.fromJson(Map<String, dynamic> j) {
    final account = asMap(j['account']);
    return TrialBalanceRow(
      code: _s(j['code'] ?? account['code']),
      name: _s(j['name'] ?? account['name']),
      type: _s(j['type'] ?? account['type']),
      debit: moneyText(j['debit']),
      credit: moneyText(j['credit']),
    );
  }
}

class TrialBalance {
  const TrialBalance({
    required this.asOf,
    required this.rows,
    required this.totalDebit,
    required this.totalCredit,
  });

  final String asOf;
  final List<TrialBalanceRow> rows;
  final String totalDebit;
  final String totalCredit;

  int get totalDebitPaise => parsePaise(totalDebit) ?? 0;
  int get totalCreditPaise => parsePaise(totalCredit) ?? 0;

  /// Always worked out here from the totals, whatever the server flag says.
  bool get balanced => totalDebitPaise == totalCreditPaise;
  int get differencePaise => totalDebitPaise - totalCreditPaise;

  factory TrialBalance.fromJson(Map<String, dynamic> j) {
    final rows = [for (final r in asMaps(j['rows'] ?? j['data'])) TrialBalanceRow.fromJson(r)];
    int sum(String Function(TrialBalanceRow) f) => rows.fold(0, (a, r) => a + (parsePaise(f(r)) ?? 0));
    return TrialBalance(
      asOf: _date(j['asOf']),
      rows: rows,
      totalDebit: j['totalDebit'] != null ? moneyText(j['totalDebit']) : paiseText(sum((r) => r.debit)),
      totalCredit: j['totalCredit'] != null ? moneyText(j['totalCredit']) : paiseText(sum((r) => r.credit)),
    );
  }
}

// --- Bank -----------------------------------------------------------------------

class BankStatuses {
  static const unmatched = 'UNMATCHED';
  static const matched = 'MATCHED';
  static const ignored = 'IGNORED';
}

/// A ledger line the bank line could match: a suggestion with its score, or a
/// candidate the user can pick by hand (score 0).
class BankSuggestion {
  const BankSuggestion({
    required this.journalLineId,
    required this.narration,
    required this.amount,
    this.score = 0,
    this.date = '',
    this.accountKey,
    this.accountName,
  });

  final String journalLineId;
  final String narration;

  /// The ledger line's amount (its debit or credit, whichever is set).
  final String amount;
  final int score;
  final String date;

  /// System key of the account the line sits on ("BANK", "CARD_CLEARING", ...).
  final String? accountKey;
  final String? accountName;

  int get paise => parsePaise(amount) ?? 0;
  bool get isClearing => clearingAccountKeys.contains(accountKey);

  factory BankSuggestion.fromJson(Map<String, dynamic> j) {
    final debit = parsePaise(j['debit']?.toString()) ?? 0;
    final credit = parsePaise(j['credit']?.toString()) ?? 0;
    final amount = j['amount'] != null ? moneyText(j['amount']) : paiseText(debit > 0 ? debit : credit);
    return BankSuggestion(
      journalLineId: _s(j['journalLineId'] ?? j['id']),
      narration: _s(j['narration']),
      amount: amount,
      score: _i(j['score']),
      date: _date(j['date']),
      accountKey: _sn(j['accountKey'] ?? j['systemKey']),
      accountName: _sn(j['accountName']),
    );
  }
}

class BankLine {
  const BankLine({
    required this.id,
    required this.date,
    required this.description,
    required this.status,
    this.reference,
    this.debit = '0.00',
    this.credit = '0.00',
    this.balance,
    this.suggestions = const [],
    this.matchedSummary,
  });

  final String id;
  final String date;
  final String description;
  final String status;
  final String? reference;

  /// Money out of the account.
  final String debit;

  /// Money into the account.
  final String credit;
  final String? balance;
  final List<BankSuggestion> suggestions;

  /// What the line is matched to, when it is (for display).
  final String? matchedSummary;

  int get debitPaise => parsePaise(debit) ?? 0;
  int get creditPaise => parsePaise(credit) ?? 0;
  bool get isMoneyIn => creditPaise > 0;

  /// The line's amount, always positive.
  int get amountPaise => isMoneyIn ? creditPaise : debitPaise;

  bool get isUnmatched => status == BankStatuses.unmatched;
  bool get isMatched => status == BankStatuses.matched;
  bool get isIgnored => status == BankStatuses.ignored;

  BankSuggestion? get bestSuggestion {
    if (suggestions.isEmpty) return null;
    final sorted = [...suggestions]..sort((a, b) => b.score.compareTo(a.score));
    return sorted.first;
  }

  factory BankLine.fromJson(Map<String, dynamic> j) => BankLine(
        id: _s(j['id']),
        date: _date(j['date']),
        description: _s(j['description']),
        status: _s(j['status'], BankStatuses.unmatched),
        reference: _sn(j['reference']),
        debit: moneyText(j['debit']),
        credit: moneyText(j['credit']),
        balance: j['balance'] == null ? null : moneyText(j['balance']),
        suggestions: [for (final r in asMaps(j['suggestions'])) BankSuggestion.fromJson(r)],
        matchedSummary: _sn(j['matchedSummary']) ?? _sn(asMap(j['match'])['narration']),
      );
}

class BankImportResult {
  const BankImportResult({this.imported = 0, this.duplicates = 0, this.errors = const []});

  final int imported;
  final int duplicates;

  /// One readable message per rejected row.
  final List<String> errors;

  factory BankImportResult.fromJson(Map<String, dynamic> j) => BankImportResult(
        imported: _i(j['imported']),
        duplicates: _i(j['duplicates']),
        errors: [
          for (final e in (j['errors'] as List? ?? const []))
            if (e is Map)
              (e['line'] != null ? '${e['line']}: ' : '') + _s(e['message'])
            else
              e.toString(),
        ],
      );
}

// --- Export ---------------------------------------------------------------------

enum ExportFormat { tally, csv }

class ExportFile {
  const ExportFile({required this.bytes, required this.filename, required this.mimeType});

  final List<int> bytes;
  final String filename;
  final String mimeType;
}

// --- Config -----------------------------------------------------------------------

/// One expense category: a key the expenses carry, its label and the ledger
/// account its expenses post to.
class LedgerExpenseCategory {
  const LedgerExpenseCategory({required this.key, required this.name, required this.accountId});

  final String key;
  final String name;
  final String accountId;

  LedgerExpenseCategory copyWith({String? name, String? accountId}) => LedgerExpenseCategory(
        key: key,
        name: name ?? this.name,
        accountId: accountId ?? this.accountId,
      );

  factory LedgerExpenseCategory.fromJson(Map<String, dynamic> j) => LedgerExpenseCategory(
        key: _s(j['key']),
        name: _s(j['name']),
        accountId: _s(j['accountId']),
      );

  Map<String, dynamic> toJson() => {'key': key, 'name': name, 'accountId': accountId};
}

/// `AccountingConfigValue` (PLAN 2.2).
class LedgerConfig {
  const LedgerConfig({
    this.financialYearStartMonth = 4,
    this.revenueAccountByTaxClass = const {},
    this.expenseCategories = const [],
    this.defaultPaymentTermsDays = 30,
    this.lockRequiresPin = true,
    this.cashDifferenceTolerance = '0',
    this.tallyCompanyName = '',
    this.tallySalesVoucherType = 'Sales',
    this.tallyPurchaseVoucherType = 'Purchase',
  });

  final int financialYearStartMonth;
  final Map<String, String> revenueAccountByTaxClass;
  final List<LedgerExpenseCategory> expenseCategories;
  final int defaultPaymentTermsDays;
  final bool lockRequiresPin;

  /// Rupees, as a decimal string ("0", "50", "10.50").
  final String cashDifferenceTolerance;
  final String tallyCompanyName;
  final String tallySalesVoucherType;
  final String tallyPurchaseVoucherType;

  LedgerConfig copyWith({
    int? financialYearStartMonth,
    Map<String, String>? revenueAccountByTaxClass,
    List<LedgerExpenseCategory>? expenseCategories,
    int? defaultPaymentTermsDays,
    bool? lockRequiresPin,
    String? cashDifferenceTolerance,
    String? tallyCompanyName,
    String? tallySalesVoucherType,
    String? tallyPurchaseVoucherType,
  }) =>
      LedgerConfig(
        financialYearStartMonth: financialYearStartMonth ?? this.financialYearStartMonth,
        revenueAccountByTaxClass: revenueAccountByTaxClass ?? this.revenueAccountByTaxClass,
        expenseCategories: expenseCategories ?? this.expenseCategories,
        defaultPaymentTermsDays: defaultPaymentTermsDays ?? this.defaultPaymentTermsDays,
        lockRequiresPin: lockRequiresPin ?? this.lockRequiresPin,
        cashDifferenceTolerance: cashDifferenceTolerance ?? this.cashDifferenceTolerance,
        tallyCompanyName: tallyCompanyName ?? this.tallyCompanyName,
        tallySalesVoucherType: tallySalesVoucherType ?? this.tallySalesVoucherType,
        tallyPurchaseVoucherType: tallyPurchaseVoucherType ?? this.tallyPurchaseVoucherType,
      );

  factory LedgerConfig.fromJson(Map<String, dynamic> j) {
    final tally = asMap(j['tally']);
    final byClass = asMap(j['revenueAccountByTaxClass']);
    return LedgerConfig(
      financialYearStartMonth: _i(j['financialYearStartMonth'], 4),
      revenueAccountByTaxClass: {
        for (final e in byClass.entries)
          if (e.value != null && e.value.toString().isNotEmpty) e.key: e.value.toString(),
      },
      expenseCategories: [
        for (final r in asMaps(j['expenseCategories'])) LedgerExpenseCategory.fromJson(r),
      ],
      defaultPaymentTermsDays: _i(j['defaultPaymentTermsDays'], 30),
      lockRequiresPin: j['lockRequiresPin'] != false,
      cashDifferenceTolerance: _s(j['cashDifferenceTolerance'], '0'),
      tallyCompanyName: _s(tally['companyName']),
      tallySalesVoucherType: _s(tally['salesVoucherType'], 'Sales'),
      tallyPurchaseVoucherType: _s(tally['purchaseVoucherType'], 'Purchase'),
    );
  }

  /// The full object `PUT /accounting/config` expects.
  Map<String, dynamic> toJson() => {
        'financialYearStartMonth': financialYearStartMonth,
        'revenueAccountByTaxClass': revenueAccountByTaxClass,
        'expenseCategories': [for (final c in expenseCategories) c.toJson()],
        'cardFeeAccountKey': 'BANK_CHARGES',
        'defaultPaymentTermsDays': defaultPaymentTermsDays,
        'lockRequiresPin': lockRequiresPin,
        'cashDifferenceTolerance': num.tryParse(cashDifferenceTolerance) ?? 0,
        'tally': {
          'companyName': tallyCompanyName,
          'salesVoucherType': tallySalesVoucherType,
          'purchaseVoucherType': tallyPurchaseVoucherType,
        },
      };
}
