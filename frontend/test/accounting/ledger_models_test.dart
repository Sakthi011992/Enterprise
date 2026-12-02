import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/accounting/data/ledger_models.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/ledger_l10n.dart';
import 'package:pos_billing/l10n/app_localizations_en.dart';

void main() {
  test('LedgerAccount.listFrom flattens nested children and sorts by code', () {
    final list = LedgerAccount.listFrom({
      'data': [
        {
          'id': 'g1',
          'code': '2000',
          'name': 'Current liabilities',
          'type': 'LIABILITY',
          'isGroup': true,
          'balance': '13924',
          'children': [
            {'id': 'ap', 'code': '2010', 'name': 'Accounts payable', 'type': 'LIABILITY', 'systemKey': 'AP', 'balance': 3924},
          ],
        },
        {'id': 'cash', 'code': '1010', 'name': 'Cash', 'type': 'ASSET', 'systemKey': 'CASH', 'tallyName': 'Cash-in-hand'},
      ],
    });
    expect(list.map((a) => a.code), ['1010', '2000', '2010']);
    expect(list[2].parentId, 'g1');
    expect(list[2].balance, '3924.00');
    expect(list[1].isGroup, isTrue);
    expect(list[0].isSystem, isTrue);
    expect(list[0].effectiveTallyName, 'Cash-in-hand');
    expect(list[1].effectiveTallyName, 'Current liabilities');
    expect(list[0].active, isTrue);
  });

  test('LedgerPage paging', () {
    final page = LedgerPage.fromJson({
      'openingBalance': '100',
      'closingBalance': '250.5',
      'page': 2,
      'pageSize': 2,
      'total': 5,
      'data': [
        {'id': 'l1', 'journalId': 'j1', 'number': 'JV-1', 'date': '2026-11-01T00:00:00.000Z', 'narration': 'x', 'debit': '150.50', 'credit': '0', 'balance': '250.50'},
      ],
    });
    expect(page.pageCount, 3);
    expect(page.hasPrevious, isTrue);
    expect(page.hasNext, isTrue);
    expect(page.openingBalance, '100.00');
    expect(page.lines.single.date, '2026-11-01');
    expect(page.lines.single.debitPaise, 15050);
    expect(const LedgerPage(lines: []).pageCount, 1);
  });

  test('PlReport works out missing totals, the margin and the comparison', () {
    final r = PlReport.fromJson({
      'from': '2026-11-01',
      'to': '2026-11-30',
      'income': [
        {'code': '4100', 'name': 'Food sales', 'amount': '120000'},
        {'account': {'code': '4200', 'name': 'Liquor sales'}, 'balance': '50000'},
      ],
      'cogs': [
        {'code': '5000', 'name': 'COGS', 'amount': '54000'},
      ],
      'expenses': [
        {'code': '6010', 'name': 'Utilities', 'amount': '62400'},
      ],
      'comparison': {
        'from': '2026-10-02',
        'to': '2026-10-31',
        'totalIncome': '50000',
        'totalCogs': '20000',
        'totalExpenses': '25000',
      },
    });
    expect(r.totalIncome, '170000.00');
    expect(r.income[1].name, 'Liquor sales');
    expect(r.grossProfit, '116000.00');
    expect(r.netProfit, '53600.00');
    expect(r.margin, '68.2');
    expect(r.comparison, isNotNull);
    expect(r.comparison!.grossProfit, '30000.00');
    expect(r.comparison!.margin, '60.0');
    expect(r.comparison!.comparison, isNull);
  });

  test('a server margin wins over the worked out one', () {
    final r = PlReport.fromJson({'totalIncome': '100', 'totalCogs': '40', 'grossMarginPct': '60.00'});
    expect(r.margin, '60.00');
  });

  test('TrialBalance decides balanced from its totals', () {
    final ok = TrialBalance.fromJson({
      'asOf': '2026-11-30',
      'rows': [
        {'code': '1010', 'name': 'Cash', 'type': 'ASSET', 'debit': '100', 'credit': '0'},
        {'code': '4100', 'name': 'Sales', 'type': 'INCOME', 'debit': '0', 'credit': '100'},
      ],
      'balanced': false,
    });
    expect(ok.balanced, isTrue);
    expect(ok.totalDebit, '100.00');
    final bad = TrialBalance.fromJson({'asOf': '2026-11-30', 'rows': const [], 'totalDebit': '100', 'totalCredit': '90'});
    expect(bad.balanced, isFalse);
    expect(bad.differencePaise, 1000);
  });

  test('BankLine direction, best suggestion and import errors', () {
    final line = BankLine.fromJson({
      'id': 'b1',
      'date': '2026-11-23',
      'description': 'EDC SETTLEMENT',
      'status': 'UNMATCHED',
      'credit': '91610',
      'suggestions': [
        {'journalLineId': 'x', 'score': 55, 'narration': 'Low', 'debit': '100'},
        {'journalLineId': 'y', 'score': 82, 'narration': 'High', 'amount': '92300', 'accountKey': 'CARD_CLEARING'},
      ],
    });
    expect(line.isMoneyIn, isTrue);
    expect(line.amountPaise, 9161000);
    expect(line.bestSuggestion!.journalLineId, 'y');
    expect(line.bestSuggestion!.isClearing, isTrue);
    expect(line.suggestions.first.amount, '100.00');
    final result = BankImportResult.fromJson({
      'imported': 3,
      'duplicates': 1,
      'errors': [
        {'line': 5, 'message': 'Bad date'},
        'Plain message',
      ],
    });
    expect(result.errors, ['5: Bad date', 'Plain message']);
  });

  test('LedgerConfig reads the contract and writes the full object back', () {
    final c = LedgerConfig.fromJson({
      'financialYearStartMonth': 4,
      'revenueAccountByTaxClass': {'tc-food': 'a-4100', 'tc-blank': ''},
      'expenseCategories': [
        {'key': 'utilities', 'name': 'Utilities', 'accountId': 'a-6010'},
      ],
      'cardFeeAccountKey': 'BANK_CHARGES',
      'defaultPaymentTermsDays': 15,
      'lockRequiresPin': false,
      'cashDifferenceTolerance': 50,
      'tally': {'companyName': 'Pegs', 'salesVoucherType': 'Sales', 'purchaseVoucherType': 'Purchase'},
    });
    expect(c.revenueAccountByTaxClass, {'tc-food': 'a-4100'});
    expect(c.cashDifferenceTolerance, '50');
    final json = c.toJson();
    expect(json['cardFeeAccountKey'], 'BANK_CHARGES');
    expect(json['defaultPaymentTermsDays'], 15);
    expect(json['lockRequiresPin'], false);
    expect(json['cashDifferenceTolerance'], 50);
    expect((json['tally'] as Map)['companyName'], 'Pegs');
    expect((json['expenseCategories'] as List).single, {'key': 'utilities', 'name': 'Utilities', 'accountId': 'a-6010'});
    expect(LedgerConfig.fromJson(json).toJson(), json);
  });

  test('JournalDraft wire format leaves out the unused side', () {
    const draft = JournalDraft(date: '2026-11-21', narration: 'Test', lines: [
      JournalDraftLine(accountId: 'a', debit: '10.00'),
      JournalDraftLine(accountId: 'b', credit: '10.00', memo: 'm'),
    ]);
    final json = draft.toJson();
    final lines = json['lines'] as List;
    expect(lines[0], {'accountId': 'a', 'debit': '10.00'});
    expect(lines[1], {'accountId': 'b', 'credit': '10.00', 'memo': 'm'});
  });

  test('journal view can be reversed only once and never a reversal', () {
    JournalView view({String? reversalOf, String? reversedBy}) =>
        JournalView(id: 'j', number: 'JV-1', date: '2026-11-01', source: 'MANUAL', narration: 'n', lines: const [], reversalOfId: reversalOf, reversedById: reversedBy);
    expect(view().canReverse, isTrue);
    expect(view(reversalOf: 'x').canReverse, isFalse);
    expect(view(reversedBy: 'y').canReverse, isFalse);
  });

  group('mock ledger', () {
    test('November matches the board: income, cost of goods, expenses, net profit', () async {
      final repo = MockLedgerRepository();
      final pl = await repo.profitLoss(from: '2026-11-01', to: '2026-11-30');
      expect(pl.totalIncome, '180000.00');
      expect(pl.totalCogs, '54000.00');
      expect(pl.grossProfit, '126000.00');
      expect(pl.margin, '70.0');
      expect(pl.totalExpenses, '69030.00');
      expect(pl.netProfit, '56970.00');
      expect(pl.income.map((r) => r.name), ['Food sales', 'Liquor sales', 'Beverage sales']);
      expect(pl.comparison!.from, '2026-10-02');
      expect(pl.comparison!.to, '2026-10-31');
      expect(pl.comparison!.totalIncome, '50000.00');
    });

    test('the trial balance balances at any date', () async {
      final repo = MockLedgerRepository();
      for (final asOf in ['2026-10-31', '2026-11-20', '2026-12-31']) {
        final tb = await repo.trialBalance(asOf: asOf);
        expect(tb.balanced, isTrue, reason: asOf);
        expect(tb.totalDebit, tb.totalCredit);
      }
    });

    test('an unbalanced or locked manual journal is refused', () async {
      final repo = MockLedgerRepository();
      const lines = [
        JournalDraftLine(accountId: 'a-1010', debit: '100.00'),
        JournalDraftLine(accountId: 'a-4900', credit: '90.00'),
      ];
      await expectLater(
        repo.createJournal(const JournalDraft(date: '2026-11-21', narration: 'x', lines: lines)),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'JOURNAL_UNBALANCED')),
      );
      const ok = [
        JournalDraftLine(accountId: 'a-1010', debit: '100.00'),
        JournalDraftLine(accountId: 'a-4900', credit: '100.00'),
      ];
      await expectLater(
        repo.createJournal(const JournalDraft(date: '2026-11-20', narration: 'x', lines: ok)),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'DAY_LOCKED')),
      );
    });
  });

  test('error codes map to friendly messages', () {
    final l = AppLocalizationsEn();
    String msg(String code, [int status = 400]) => ledgerErrorMessage(l, ApiError(status: status, code: code, message: 'raw'));
    expect(msg('JOURNAL_UNBALANCED'), 'Debits and credits must be equal');
    expect(msg('DAY_LOCKED', 409), contains('locked'));
    expect(msg('SYSTEM_ACCOUNT', 409), contains('System accounts'));
    expect(msg('SOMETHING_NEW'), 'raw');
    expect(msg('X', 403), 'You don’t have permission to do that');
    expect(ledgerErrorMessage(l, const ApiError(status: 0, message: 'offline')), contains('reach the server'));
    expect(ledgerErrorMessage(l, StateError('bug')), 'Something went wrong. Try again.');
  });
}
