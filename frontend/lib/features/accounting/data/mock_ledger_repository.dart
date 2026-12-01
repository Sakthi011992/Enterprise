import 'dart:convert';

import '../../../core/auth/api_error.dart';
import '../domain/ledger_rules.dart';
import 'ledger_models.dart';
import 'ledger_repository.dart';

class _Line {
  _Line({
    required this.id,
    required this.accountId,
    this.debit = 0,
    this.credit = 0,
    this.memo,
    this.partyType,
    this.partyId,
    this.bankLineId,
  });

  final String id;
  final String accountId;
  final int debit;
  final int credit;
  final String? memo;
  final String? partyType;
  final String? partyId;
  String? bankLineId;
}

class _Journal {
  _Journal({
    required this.id,
    required this.number,
    required this.date,
    required this.source,
    required this.narration,
    required this.lines,
    this.reversalOfId,
  });

  final String id;
  final String number;
  final String date;
  final String source;
  final String narration;
  final List<_Line> lines;
  final String? reversalOfId;
  String? reversedById;
}

class _BankRow {
  _BankRow({
    required this.id,
    required this.date,
    required this.description,
    this.reference,
    this.debit = 0,
    this.credit = 0,
    this.status = BankStatuses.unmatched,
    this.matchedSummary,
  });

  final String id;
  final String date;
  final String description;
  final String? reference;
  final int debit;
  final int credit;
  String status;
  String? matchedSummary;
}

/// In-memory accounting ledger with the board's figures (the November demo
/// month: Food 1,20,000, Liquor 50,000, Beverage 10,000, COGS 54,000, expenses
/// 69,030, net profit 56,970) for `--dart-define=ACCOUNTING_MOCK=true` and the
/// widget tests. Everything (ledger, balances, P&L, trial balance) is worked
/// out from the same journals, so the reports always agree.
class MockLedgerRepository implements LedgerRepository {
  MockLedgerRepository({
    this.pageSize = 50,
    Set<String>? lockedDates,
  }) : lockedDates = lockedDates ?? {'2026-11-20'} {
    _seed();
  }

  /// Lines per ledger page.
  final int pageSize;

  /// Business dates the mock treats as locked (`DAY_LOCKED`).
  final Set<String> lockedDates;

  // Recorded calls, for tests.
  final List<String> log = [];
  JournalDraft? lastJournalDraft;
  String? lastReverseReason;
  Map<String, dynamic>? lastAccountChanges;
  AccountDraft? lastAccountDraft;
  LedgerConfig? lastSavedConfig;
  ({ExportFormat format, String from, String to})? lastExport;
  ({String id, List<String> journalLineIds})? lastMatch;
  ({String id, String category, String paidTo})? lastCreateExpense;
  LedgerQuery? lastLedgerQuery;
  String? lastPlFrom;
  String? lastPlTo;
  List<int>? lastImportBytes;

  /// Thrown once by the next call.
  Object? failNext;

  final List<LedgerAccount> _accounts = [];
  final List<_Journal> _journals = [];
  final List<_BankRow> _bank = [];
  late LedgerConfig _config;
  var _lineSeq = 0;
  var _journalSeq = 0;
  var _bankSeq = 0;

  void _maybeFail() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  // --- seed ----------------------------------------------------------------

  String _acc(String code) => _accounts.firstWhere((a) => a.code == code).id;

  void _addAccount(
    String code,
    String name,
    String type, {
    String? parent,
    bool group = false,
    String? key,
    String? tally,
  }) {
    _accounts.add(LedgerAccount(
      id: 'a-$code',
      code: code,
      name: name,
      type: type,
      parentId: parent == null ? null : 'a-$parent',
      isGroup: group,
      systemKey: key,
      tallyName: tally,
    ));
  }

  _Journal _post(
    String date,
    String source,
    String narration,
    List<(String code, String debit, String credit)> lines, {
    String? partyId,
    String? reversalOfId,
  }) {
    _journalSeq++;
    final number = 'JV-${_journalSeq.toString().padLeft(6, '0')}';
    final j = _Journal(
      id: 'j-$_journalSeq',
      number: number,
      date: date,
      source: source,
      narration: narration,
      reversalOfId: reversalOfId,
      lines: [
        for (final l in lines)
          _Line(
            id: 'jl-${++_lineSeq}',
            accountId: _acc(l.$1),
            debit: parsePaise(l.$2) ?? 0,
            credit: parsePaise(l.$3) ?? 0,
            partyType: partyId != null && l.$1 == '2010' ? 'VENDOR' : null,
            partyId: partyId != null && l.$1 == '2010' ? partyId : null,
          ),
      ],
    );
    _journals.add(j);
    return j;
  }

  void _seed() {
    _addAccount('1000', 'Current assets', AccountTypes.asset, group: true);
    _addAccount('1010', 'Cash in drawer', AccountTypes.asset, parent: '1000', key: 'CASH');
    _addAccount('1020', 'Petty cash', AccountTypes.asset, parent: '1000', key: 'PETTY_CASH');
    _addAccount('1030', 'Bank', AccountTypes.asset, parent: '1000', key: 'BANK');
    _addAccount('1040', 'Card clearing', AccountTypes.asset, parent: '1000', key: 'CARD_CLEARING');
    _addAccount('1050', 'UPI clearing', AccountTypes.asset, parent: '1000', key: 'UPI_CLEARING');
    _addAccount('1060', 'House accounts receivable', AccountTypes.asset, parent: '1000', key: 'AR_HOUSE');
    _addAccount('1100', 'Inventory — liquor', AccountTypes.asset, parent: '1000', key: 'INVENTORY_LIQUOR');
    _addAccount('1110', 'Inventory — food & other', AccountTypes.asset, parent: '1000', key: 'INVENTORY_OTHER');
    _addAccount('1200', 'GST input', AccountTypes.asset, parent: '1000', group: true);
    _addAccount('1201', 'GST input — CGST', AccountTypes.asset, parent: '1200', key: 'GST_INPUT_CGST');
    _addAccount('1202', 'GST input — SGST', AccountTypes.asset, parent: '1200', key: 'GST_INPUT_SGST');
    _addAccount('2000', 'Current liabilities', AccountTypes.liability, group: true);
    _addAccount('2010', 'Accounts payable', AccountTypes.liability, parent: '2000', key: 'AP');
    _addAccount('2020', 'GST output', AccountTypes.liability, parent: '2000', group: true);
    _addAccount('2021', 'GST output — CGST', AccountTypes.liability, parent: '2020', key: 'GST_OUTPUT_CGST');
    _addAccount('2022', 'GST output — SGST', AccountTypes.liability, parent: '2020', key: 'GST_OUTPUT_SGST');
    _addAccount('3000', 'Owner’s equity', AccountTypes.equity, key: 'EQUITY');
    _addAccount('3010', 'Opening balances', AccountTypes.equity, parent: '3000', key: 'OPENING');
    _addAccount('4000', 'Income', AccountTypes.income, group: true);
    _addAccount('4100', 'Food sales', AccountTypes.income, parent: '4000', key: 'SALES_FOOD', tally: 'Food Sales');
    _addAccount('4200', 'Liquor sales', AccountTypes.income, parent: '4000', key: 'SALES_LIQUOR');
    _addAccount('4300', 'Beverage sales', AccountTypes.income, parent: '4000', key: 'SALES_BEVERAGE');
    _addAccount('4900', 'Other sales', AccountTypes.income, parent: '4000', key: 'SALES_OTHER');
    _addAccount('5000', 'Cost of goods sold — liquor', AccountTypes.expense, key: 'COGS_LIQUOR');
    _addAccount('5010', 'Cost of goods sold — food & other', AccountTypes.expense, key: 'COGS_OTHER');
    _addAccount('6000', 'Operating expenses', AccountTypes.expense, group: true);
    _addAccount('6010', 'Utilities', AccountTypes.expense, parent: '6000', key: 'EXP_UTILITIES');
    _addAccount('6020', 'Rent', AccountTypes.expense, parent: '6000', key: 'EXP_RENT');
    _addAccount('6040', 'Repairs & maintenance', AccountTypes.expense, parent: '6000', key: 'EXP_REPAIRS');
    _addAccount('6050', 'Petty expenses', AccountTypes.expense, parent: '6000', key: 'EXP_PETTY_CASH');
    _addAccount('6100', 'Bank charges & card fees', AccountTypes.expense, parent: '6000', key: 'BANK_CHARGES');
    _addAccount('6110', 'Cash short / over', AccountTypes.expense, parent: '6000', key: 'CASH_SHORT_OVER');
    _addAccount('6200', 'Staff welfare', AccountTypes.expense, parent: '6000');

    _post('2026-10-01', 'OPENING', 'Opening balances', [
      ('1030', '225000.00', '0'),
      ('3010', '0', '225000.00'),
    ]);
    _post('2026-10-25', 'EXPENSE', 'Rent October', [
      ('6020', '25000.00', '0'),
      ('1030', '0', '25000.00'),
    ]);
    _post('2026-10-31', 'DAY_CLOSE', 'Day close 31 Oct', [
      ('1010', '50000.00', '0'),
      ('4100', '0', '40000.00'),
      ('4200', '0', '10000.00'),
    ]);
    _post('2026-10-31', 'COGS', 'COGS 31 Oct', [
      ('5010', '20000.00', '0'),
      ('1110', '0', '20000.00'),
    ]);
    _post('2026-11-12', 'BILL', 'BILL-0042 Sunrise Traders', [
      ('1110', '11800.00', '0'),
      ('1201', '1062.00', '0'),
      ('1202', '1062.00', '0'),
      ('2010', '0', '13924.00'),
    ], partyId: 'v-sunrise');
    _post('2026-11-16', 'VENDOR_PAYMENT', 'Vendor payment VP-0019 Sunrise Traders NEFT', [
      ('2010', '10000.00', '0'),
      ('1030', '0', '10000.00'),
    ], partyId: 'v-sunrise');
    _post('2026-11-18', 'EXPENSE', 'Electricity board Nov', [
      ('6010', '62400.00', '0'),
      ('1030', '0', '62400.00'),
    ]);
    _post('2026-11-19', 'EXPENSE', 'Beer line cleaning', [
      ('6040', '4500.00', '0'),
      ('1030', '0', '4500.00'),
    ]);
    _post('2026-11-20', 'DAY_CLOSE', 'Day close 20 Nov · EDC card batch', [
      ('1010', '38120.00', '0'),
      ('1040', '92300.00', '0'),
      ('1050', '61870.00', '0'),
      ('1060', '15500.00', '0'),
      ('6110', '330.00', '0'),
      ('4100', '0', '120000.00'),
      ('4200', '0', '50000.00'),
      ('4300', '0', '10000.00'),
      ('2021', '0', '14060.00'),
      ('2022', '0', '14060.00'),
    ]);
    _post('2026-11-20', 'COGS', 'COGS 20 Nov', [
      ('5000', '18000.00', '0'),
      ('5010', '36000.00', '0'),
      ('1100', '0', '18000.00'),
      ('1110', '0', '36000.00'),
    ]);
    _post('2026-11-20', 'EXPENSE', 'Ice supplier', [
      ('6050', '1800.00', '0'),
      ('1010', '0', '1800.00'),
    ]);
    // The beer line cleaning is already matched to its bank line.
    _journals[7].lines.firstWhere((l) => l.accountId == _acc('1030')).bankLineId = 'b5';

    void bank(String date, String desc, {String? ref, int debit = 0, int credit = 0, String? status, String? summary}) {
      _bank.add(_BankRow(
        id: 'b${++_bankSeq}',
        date: date,
        description: desc,
        reference: ref,
        debit: debit,
        credit: credit,
        status: status ?? BankStatuses.unmatched,
        matchedSummary: summary,
      ));
    }

    bank('2026-11-16', 'NEFT SUNRISE TRADERS', ref: 'NEFT123456', debit: 1000000);
    bank('2026-11-19', 'ELECTRICITY BOARD BILL PAYMENT', debit: 6240000);
    bank('2026-11-23', 'EDC SETTLEMENT HDFC 20NOV', credit: 9161000);
    bank('2026-11-21', 'UPI/CR/UNKNOWN PAYER', credit: 234000);
    bank('2026-11-19', 'CHQ DEBIT BEER LINE CLEANING',
        debit: 450000, status: BankStatuses.matched, summary: 'Beer line cleaning');
    bank('2026-11-22', 'SMS ALERT CHARGES', debit: 1180, status: BankStatuses.ignored);

    _config = LedgerConfig(
      financialYearStartMonth: 4,
      revenueAccountByTaxClass: const {},
      expenseCategories: [
        LedgerExpenseCategory(key: 'utilities', name: 'Utilities', accountId: _acc('6010')),
        LedgerExpenseCategory(key: 'rent', name: 'Rent', accountId: _acc('6020')),
        LedgerExpenseCategory(key: 'repairs', name: 'Repairs & maintenance', accountId: _acc('6040')),
        LedgerExpenseCategory(key: 'petty_cash', name: 'Petty cash', accountId: _acc('6050')),
      ],
      defaultPaymentTermsDays: 30,
      lockRequiresPin: true,
      cashDifferenceTolerance: '0',
      tallyCompanyName: 'Pegs & Bottles',
      tallySalesVoucherType: 'Sales',
      tallyPurchaseVoucherType: 'Purchase',
    );
  }

  // --- helpers --------------------------------------------------------------

  LedgerAccount _accountById(String id) => _accounts.firstWhere((a) => a.id == id);

  /// Natural-side balance of [id] (and its children) up to and including [asOf].
  int _balanceOf(String id, String? asOf) {
    final a = _accountById(id);
    var sum = 0;
    for (final child in _accounts.where((c) => c.parentId == id)) {
      sum += _balanceOf(child.id, asOf);
    }
    for (final j in _journals) {
      if (asOf != null && j.date.compareTo(asOf) > 0) continue;
      for (final l in j.lines) {
        if (l.accountId != id) continue;
        sum += isDebitNormal(a.type) ? l.debit - l.credit : l.credit - l.debit;
      }
    }
    return sum;
  }

  bool _hasPostings(String id) => _journals.any((j) => j.lines.any((l) => l.accountId == id));

  JournalView _view(_Journal j) {
    final original = j.reversalOfId == null ? null : _journals.firstWhere((o) => o.id == j.reversalOfId);
    return JournalView(
      id: j.id,
      number: j.number,
      date: j.date,
      source: j.source,
      narration: j.narration,
      reversalOfId: j.reversalOfId,
      reversalOfNumber: original?.number,
      reversedById: j.reversedById,
      lines: [
        for (final l in j.lines)
          JournalLineView(
            accountId: l.accountId,
            accountCode: _accountById(l.accountId).code,
            accountName: _accountById(l.accountId).name,
            debit: paiseText(l.debit),
            credit: paiseText(l.credit),
            memo: l.memo,
            partyType: l.partyType,
            partyId: l.partyId,
          ),
      ],
    );
  }

  String _nextNumber() {
    _journalSeq++;
    return 'JV-${_journalSeq.toString().padLeft(6, '0')}';
  }

  Never _fail(int status, String code, String message) =>
      throw ApiError(status: status, code: code, message: message);

  // --- accounts ---------------------------------------------------------------

  @override
  Future<List<LedgerAccount>> accounts({String? asOf}) async {
    log.add('accounts');
    _maybeFail();
    return [
      for (final a in _accounts) a.copyWith(balance: paiseText(_balanceOf(a.id, asOf))),
    ];
  }

  @override
  Future<LedgerAccount> createAccount(AccountDraft draft) async {
    log.add('createAccount');
    _maybeFail();
    lastAccountDraft = draft;
    if (_accounts.any((a) => a.code == draft.code)) {
      _fail(409, 'ACCOUNT_CODE_EXISTS', 'Account code ${draft.code} is already used');
    }
    final a = LedgerAccount(
      id: 'a-${draft.code}',
      code: draft.code,
      name: draft.name,
      type: draft.type,
      parentId: draft.parentId,
      tallyName: draft.tallyName == null || draft.tallyName!.isEmpty ? null : draft.tallyName,
    );
    _accounts.add(a);
    return a;
  }

  @override
  Future<LedgerAccount> updateAccount(String id, Map<String, dynamic> changes) async {
    log.add('updateAccount');
    _maybeFail();
    lastAccountChanges = changes;
    final i = _accounts.indexWhere((a) => a.id == id);
    if (i < 0) _fail(404, 'ACCOUNT_NOT_FOUND', 'Account not found');
    final a = _accounts[i];
    final type = changes['type'] as String?;
    if (type != null && type != a.type) {
      if (a.isSystem) _fail(409, 'SYSTEM_ACCOUNT', 'System accounts can’t change type');
      if (_hasPostings(id)) _fail(409, 'ACCOUNT_HAS_POSTINGS', 'Account has postings');
    }
    final active = changes['active'] as bool?;
    if (active == false && _balanceOf(id, null) != 0) {
      _fail(409, 'ACCOUNT_HAS_BALANCE', 'Account has a balance');
    }
    final tally = changes['tallyName'];
    _accounts[i] = a.copyWith(
      name: changes['name'] as String?,
      type: type,
      active: active,
      tallyName: tally is String && tally.isNotEmpty ? tally : null,
      clearTallyName: changes.containsKey('tallyName') && (tally == null || tally == ''),
    );
    return _accounts[i];
  }

  // --- ledger -------------------------------------------------------------------

  @override
  Future<LedgerPage> ledger(LedgerQuery query) async {
    log.add('ledger');
    _maybeFail();
    lastLedgerQuery = query;
    final account = _accountById(query.accountId);
    final debitNormal = isDebitNormal(account.type);
    final rows = <(_Journal, _Line)>[];
    for (final j in _journals) {
      for (final l in j.lines) {
        if (l.accountId != query.accountId) continue;
        if (query.partyId != null && l.partyId != query.partyId) continue;
        rows.add((j, l));
      }
    }
    rows.sort((a, b) {
      final c = a.$1.date.compareTo(b.$1.date);
      return c != 0 ? c : a.$1.number.compareTo(b.$1.number);
    });
    var opening = 0;
    final inRange = <(_Journal, _Line)>[];
    for (final r in rows) {
      if (query.from != null && r.$1.date.compareTo(query.from!) < 0) {
        opening += debitNormal ? r.$2.debit - r.$2.credit : r.$2.credit - r.$2.debit;
      } else if (query.to == null || r.$1.date.compareTo(query.to!) <= 0) {
        inRange.add(r);
      }
    }
    final balances = runningBalances(
      opening,
      [for (final r in inRange) (debit: r.$2.debit, credit: r.$2.credit)],
      debitNormal: debitNormal,
    );
    final lines = [
      for (var i = 0; i < inRange.length; i++)
        LedgerLine(
          id: inRange[i].$2.id,
          journalId: inRange[i].$1.id,
          number: inRange[i].$1.number,
          date: inRange[i].$1.date,
          narration: inRange[i].$1.narration,
          memo: inRange[i].$2.memo,
          debit: paiseText(inRange[i].$2.debit),
          credit: paiseText(inRange[i].$2.credit),
          balance: paiseText(balances[i]),
          partyType: inRange[i].$2.partyType,
          partyId: inRange[i].$2.partyId,
          partyName: inRange[i].$2.partyId == 'v-sunrise' ? 'Sunrise Traders' : null,
          bankLineId: inRange[i].$2.bankLineId,
        ),
    ];
    final start = (query.page - 1) * pageSize;
    final page = start >= lines.length ? <LedgerLine>[] : lines.sublist(start, (start + pageSize).clamp(0, lines.length).toInt());
    return LedgerPage(
      lines: page,
      openingBalance: paiseText(opening),
      closingBalance: paiseText(balances.isEmpty ? opening : balances.last),
      page: query.page,
      pageSize: pageSize,
      total: lines.length,
    );
  }

  // --- journals -------------------------------------------------------------------

  @override
  Future<JournalView> journal(String id) async {
    log.add('journal');
    _maybeFail();
    final j = _journals.where((j) => j.id == id);
    if (j.isEmpty) _fail(404, 'JOURNAL_NOT_FOUND', 'Journal not found');
    return _view(j.first);
  }

  @override
  Future<JournalView> createJournal(JournalDraft draft) async {
    log.add('createJournal');
    _maybeFail();
    lastJournalDraft = draft;
    var debit = 0;
    var credit = 0;
    for (final l in draft.lines) {
      debit += parsePaise(l.debit) ?? 0;
      credit += parsePaise(l.credit) ?? 0;
    }
    if (debit != credit || draft.lines.length < 2) {
      _fail(400, 'JOURNAL_UNBALANCED', 'Debits must equal credits');
    }
    if (lockedDates.contains(draft.date)) {
      _fail(409, 'DAY_LOCKED', 'That day is locked');
    }
    final j = _Journal(
      id: 'j-${_journalSeq + 1}',
      number: _nextNumber(),
      date: draft.date,
      source: JournalSources.manual,
      narration: draft.narration,
      lines: [
        for (final l in draft.lines)
          _Line(
            id: 'jl-${++_lineSeq}',
            accountId: l.accountId,
            debit: parsePaise(l.debit) ?? 0,
            credit: parsePaise(l.credit) ?? 0,
            memo: l.memo,
          ),
      ],
    );
    _journals.add(j);
    return _view(j);
  }

  @override
  Future<JournalView> reverseJournal(String id, String reason) async {
    log.add('reverseJournal');
    _maybeFail();
    lastReverseReason = reason;
    final original = _journals.firstWhere((j) => j.id == id);
    if (original.reversedById != null || original.reversalOfId != null) {
      _fail(409, 'ALREADY_REVERSED', 'This journal can’t be reversed');
    }
    if (lockedDates.contains(original.date)) _fail(409, 'DAY_LOCKED', 'That day is locked');
    final r = _Journal(
      id: 'j-${_journalSeq + 1}',
      number: _nextNumber(),
      date: original.date,
      source: original.source,
      narration: 'Reversal of ${original.number}: $reason',
      reversalOfId: original.id,
      lines: [
        for (final l in original.lines)
          _Line(
            id: 'jl-${++_lineSeq}',
            accountId: l.accountId,
            debit: l.credit,
            credit: l.debit,
            partyType: l.partyType,
            partyId: l.partyId,
          ),
      ],
    );
    original.reversedById = r.id;
    _journals.add(r);
    return _view(r);
  }

  // --- reports ----------------------------------------------------------------------

  PlReport _pl(String from, String to) {
    final income = <PlRow>[];
    final cogs = <PlRow>[];
    final expenses = <PlRow>[];
    for (final a in _accounts) {
      if (a.isGroup) continue;
      var debit = 0;
      var credit = 0;
      for (final j in _journals) {
        if (j.date.compareTo(from) < 0 || j.date.compareTo(to) > 0) continue;
        for (final l in j.lines) {
          if (l.accountId != a.id) continue;
          debit += l.debit;
          credit += l.credit;
        }
      }
      if (debit == 0 && credit == 0) continue;
      if (a.type == AccountTypes.income) {
        income.add(PlRow(code: a.code, name: a.name, amount: paiseText(credit - debit)));
      } else if (a.type == AccountTypes.expense) {
        final row = PlRow(code: a.code, name: a.name, amount: paiseText(debit - credit));
        (a.code.startsWith('5') ? cogs : expenses).add(row);
      }
    }
    int sum(List<PlRow> r) => r.fold(0, (s, e) => s + e.paise);
    final totalIncome = sum(income);
    final totalCogs = sum(cogs);
    final totalExpenses = sum(expenses);
    final gross = totalIncome - totalCogs;
    return PlReport(
      from: from,
      to: to,
      income: income,
      cogs: cogs,
      expenses: expenses,
      totalIncome: paiseText(totalIncome),
      totalCogs: paiseText(totalCogs),
      grossProfit: paiseText(gross),
      totalExpenses: paiseText(totalExpenses),
      netProfit: paiseText(gross - totalExpenses),
      grossMarginPct: marginPercent(gross, totalIncome),
    );
  }

  @override
  Future<PlReport> profitLoss({required String from, required String to}) async {
    log.add('profitLoss');
    _maybeFail();
    lastPlFrom = from;
    lastPlTo = to;
    final current = _pl(from, to);
    final f = parseIsoDate(from);
    final t = parseIsoDate(to);
    if (f == null || t == null) return current;
    final days = t.difference(f).inDays + 1;
    final prevTo = f.subtract(const Duration(days: 1));
    final prevFrom = prevTo.subtract(Duration(days: days - 1));
    final prev = _pl(isoDate(prevFrom), isoDate(prevTo));
    return PlReport(
      from: current.from,
      to: current.to,
      income: current.income,
      cogs: current.cogs,
      expenses: current.expenses,
      totalIncome: current.totalIncome,
      totalCogs: current.totalCogs,
      grossProfit: current.grossProfit,
      totalExpenses: current.totalExpenses,
      netProfit: current.netProfit,
      grossMarginPct: current.grossMarginPct,
      comparison: prev,
    );
  }

  @override
  Future<TrialBalance> trialBalance({required String asOf}) async {
    log.add('trialBalance');
    _maybeFail();
    final rows = <TrialBalanceRow>[];
    var totalDebit = 0;
    var totalCredit = 0;
    for (final a in _accounts) {
      if (a.isGroup) continue;
      var net = 0;
      for (final j in _journals) {
        if (j.date.compareTo(asOf) > 0) continue;
        for (final l in j.lines) {
          if (l.accountId == a.id) net += l.debit - l.credit;
        }
      }
      if (net == 0) continue;
      totalDebit += net > 0 ? net : 0;
      totalCredit += net < 0 ? -net : 0;
      rows.add(TrialBalanceRow(
        code: a.code,
        name: a.name,
        type: a.type,
        debit: paiseText(net > 0 ? net : 0),
        credit: paiseText(net < 0 ? -net : 0),
      ));
    }
    return TrialBalance(
      asOf: asOf,
      rows: rows,
      totalDebit: paiseText(totalDebit),
      totalCredit: paiseText(totalCredit),
    );
  }

  // --- bank ----------------------------------------------------------------------

  String _key(_BankRow r) => '${r.date}|${r.description}|${r.debit}|${r.credit}';

  @override
  Future<BankImportResult> importBankCsv(List<int> bytes, {String filename = 'statement.csv'}) async {
    log.add('importBankCsv');
    _maybeFail();
    lastImportBytes = bytes;
    final rows = const LineSplitter().convert(utf8.decode(bytes, allowMalformed: true));
    var imported = 0;
    var duplicates = 0;
    final errors = <String>[];
    for (var i = 1; i < rows.length; i++) {
      final text = rows[i].trim();
      if (text.isEmpty) continue;
      final c = text.split(',');
      final date = c.isNotEmpty ? parseIsoDate(c[0]) : null;
      if (date == null || c.length < 5) {
        errors.add('${i + 1}: Invalid date or columns');
        continue;
      }
      final row = _BankRow(
        id: 'b${++_bankSeq}',
        date: c[0].trim(),
        description: c[1].trim(),
        reference: c[2].trim().isEmpty ? null : c[2].trim(),
        debit: parsePaise(c[3]) ?? 0,
        credit: parsePaise(c[4]) ?? 0,
      );
      if (_bank.any((b) => _key(b) == _key(row))) {
        duplicates++;
        continue;
      }
      _bank.add(row);
      imported++;
    }
    return BankImportResult(imported: imported, duplicates: duplicates, errors: errors);
  }

  static Set<String> _tokens(String s) => {
        for (final t in s.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
          if (t.length > 2 && !{'neft', 'upi', 'the', 'for'}.contains(t)) t,
      };

  List<BankSuggestion> _candidates(_BankRow row, {required bool onlyScored}) {
    final out = <BankSuggestion>[];
    final bankDate = parseIsoDate(row.date);
    final rowAmount = row.credit > 0 ? row.credit : row.debit;
    final rowTokens = _tokens(row.description);
    for (final j in _journals) {
      for (final l in j.lines) {
        if (l.bankLineId != null) continue;
        final account = _accountById(l.accountId);
        final key = account.systemKey;
        final isClearing = clearingAccountKeys.contains(key);
        if (key != 'BANK' && !isClearing) continue;
        final paise = row.credit > 0 ? l.debit : (key == 'BANK' ? l.credit : 0);
        if (paise <= 0) continue;
        var score = 0;
        if (paise == rowAmount) {
          score += 50;
        } else if (isClearing && paise > rowAmount && (paise - rowAmount) * 50 <= paise) {
          score += 40;
        }
        final d = parseIsoDate(j.date);
        if (bankDate != null && d != null) {
          final diff = bankDate.difference(d).inDays.abs();
          if (diff <= 3) score += 30 - 5 * diff;
        }
        if (rowTokens.intersection(_tokens(j.narration)).isNotEmpty) score += 20;
        if (onlyScored && score < 40) continue;
        out.add(BankSuggestion(
          journalLineId: l.id,
          narration: j.narration,
          amount: paiseText(paise),
          score: onlyScored ? score : 0,
          date: j.date,
          accountKey: key,
          accountName: account.name,
        ));
      }
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return onlyScored && out.length > 3 ? out.sublist(0, 3) : out;
  }

  BankLine _bankView(_BankRow r) => BankLine(
        id: r.id,
        date: r.date,
        description: r.description,
        reference: r.reference,
        debit: paiseText(r.debit),
        credit: paiseText(r.credit),
        status: r.status,
        suggestions: r.status == BankStatuses.unmatched ? _candidates(r, onlyScored: true) : const [],
        matchedSummary: r.matchedSummary,
      );

  @override
  Future<List<BankLine>> bankLines() async {
    log.add('bankLines');
    _maybeFail();
    final rows = [..._bank]..sort((a, b) => b.date.compareTo(a.date));
    return [for (final r in rows) _bankView(r)];
  }

  @override
  Future<List<BankSuggestion>> bankCandidates(BankLine line) async {
    log.add('bankCandidates');
    _maybeFail();
    final row = _bank.firstWhere((b) => b.id == line.id);
    return _candidates(row, onlyScored: false);
  }

  _BankRow _row(String id) => _bank.firstWhere((b) => b.id == id);

  @override
  Future<void> matchBankLine(String id, List<String> journalLineIds) async {
    log.add('matchBankLine');
    _maybeFail();
    lastMatch = (id: id, journalLineIds: journalLineIds);
    final row = _row(id);
    final amount = row.credit > 0 ? row.credit : row.debit;
    final selected = <(_Journal, _Line)>[];
    for (final j in _journals) {
      for (final l in j.lines) {
        if (journalLineIds.contains(l.id)) selected.add((j, l));
      }
    }
    final check = checkBankMatch(amount, [
      for (final s in selected)
        (
          paise: row.credit > 0 ? s.$2.debit : s.$2.credit,
          accountKey: _accountById(s.$2.accountId).systemKey,
        ),
    ]);
    if (!check.ok) _fail(400, 'BANK_MATCH_MISMATCH', 'Amounts must add up to the bank amount');
    if (check.kind == BankMatchKind.clearingFee) {
      final clearing = selected.first.$2;
      _post(row.date, 'BANK_MATCH', 'Settlement ${row.description}', [
        ('1030', paiseText(amount), '0'),
        ('6100', paiseText(check.diffPaise), '0'),
        (_accountById(clearing.accountId).code, '0', paiseText(check.selectedPaise)),
      ]);
    }
    for (final s in selected) {
      s.$2.bankLineId = id;
    }
    row.status = BankStatuses.matched;
    row.matchedSummary = selected.map((s) => s.$1.narration).join(', ');
  }

  @override
  Future<void> unmatchBankLine(String id) async {
    log.add('unmatchBankLine');
    _maybeFail();
    for (final j in _journals) {
      for (final l in j.lines) {
        if (l.bankLineId == id) l.bankLineId = null;
      }
    }
    final row = _row(id);
    row.status = BankStatuses.unmatched;
    row.matchedSummary = null;
  }

  @override
  Future<void> ignoreBankLine(String id) async {
    log.add('ignoreBankLine');
    _maybeFail();
    _row(id).status = BankStatuses.ignored;
  }

  @override
  Future<void> createExpenseFromBankLine(String id, {required String category, required String paidTo}) async {
    log.add('createExpenseFromBankLine');
    _maybeFail();
    lastCreateExpense = (id: id, category: category, paidTo: paidTo);
    final row = _row(id);
    row.status = BankStatuses.matched;
    row.matchedSummary = paidTo;
  }

  // --- export / config ------------------------------------------------------------

  @override
  Future<ExportFile> exportFile({
    required ExportFormat format,
    required String from,
    required String to,
  }) async {
    log.add('exportFile');
    _maybeFail();
    lastExport = (format: format, from: from, to: to);
    final tally = format == ExportFormat.tally;
    return ExportFile(
      bytes: utf8.encode(tally
          ? '<ENVELOPE><!-- $from to $to --></ENVELOPE>'
          : 'date,number,source,account code,account name,debit,credit,party,narration\n'),
      filename: tally ? 'tally-$from-to-$to.xml' : 'journals-$from-to-$to.csv',
      mimeType: tally ? 'application/xml' : 'text/csv',
    );
  }

  @override
  Future<LedgerConfig> config() async {
    log.add('config');
    _maybeFail();
    return _config;
  }

  @override
  Future<LedgerConfig> saveConfig(LedgerConfig config) async {
    log.add('saveConfig');
    _maybeFail();
    lastSavedConfig = config;
    final keys = config.expenseCategories.map((c) => c.key).toList();
    if (keys.toSet().length != keys.length) {
      _fail(400, 'ACCOUNTING_CONFIG_INVALID', 'Duplicate expense category keys');
    }
    _config = config;
    return _config;
  }
}
