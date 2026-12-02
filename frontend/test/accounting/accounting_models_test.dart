import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';

void main() {
  test('Z preview parses the contract and totals the columns', () {
    final p = ZPreview.fromJson({
      'date': '2026-11-20',
      'status': 'OPEN',
      'rows': [
        {'method': 'CASH', 'expected': '38450.00', 'counted': null, 'difference': null},
        {'method': 'CARD', 'expected': 92300, 'counted': '92300.00', 'difference': '0.00'},
        {'method': 'UPI', 'expected': '61870.00', 'counted': '61870.00', 'difference': '0.00'},
        {'method': 'HOUSE_ACCOUNT', 'expected': '15500.00'},
      ],
      'voids': {'amount': '1840.00', 'count': 3},
      'discounts': {'amount': '6210.00', 'count': 11},
      'comps': {'amount': '2300.00', 'count': 4},
      'refunds': {'amount': '840.00', 'count': 1},
      'openingFloat': '5000.00',
      'paidIns': '1500.00',
      'paidOuts': '200.00',
      'drawerExpenses': '1800.00',
    });
    expect(p.locked, isFalse);
    expect(p.cashExpected, 38450);
    expect(p.totalExpected, 208120);
    expect(p.totalCounted, 154170);
    expect(p.rows[1].expected, '92300.00');
    expect(p.rows[0].counted, isNull);
    expect(p.rows[3].counted, isNull);
    expect(p.voids.count, 3);
    expect(p.discounts.amount, '6210.00');
    expect(p.refunds.count, 1);
    expect(p.paidIns, '1500.00');
  });

  test('a locked preview says so', () {
    expect(ZPreview.fromJson({'date': '2026-11-20', 'status': 'LOCKED', 'rows': []}).locked, isTrue);
  });

  test('the lock body carries only what is set', () {
    const input = ZLockInput(
      date: '2026-11-20',
      denominations: {'500': 58, 'coins': '120.00'},
      differenceReason: 'Change given wrongly',
      managerPin: '4321',
      nextOpeningFloat: '5000.00',
    );
    expect(input.toJson(), {
      'date': '2026-11-20',
      'denominations': {'500': 58, 'coins': '120.00'},
      'differenceReason': 'Change given wrongly',
      'managerPin': '4321',
      'nextOpeningFloat': '5000.00',
    });
    const none = ZLockInput(date: 'd', denominations: {}, managerPin: '1', nextOpeningFloat: '0.00');
    expect(none.toJson().containsKey('differenceReason'), isFalse);
  });

  test('accounting config keeps categories, tolerance and the PIN rule', () {
    final b = AccountingBasics.fromJson({
      'expenseCategories': [
        {'key': 'utilities', 'name': 'Utilities', 'accountId': 'a'},
        {'key': 'repairs', 'name': 'Repairs', 'accountId': 'b'},
      ],
      'cashDifferenceTolerance': 50,
      'lockRequiresPin': false,
    });
    expect(b.categories.length, 2);
    expect(b.categoryName('repairs'), 'Repairs');
    expect(b.categoryName('mystery'), 'mystery');
    expect(b.cashDifferenceTolerance, 50);
    expect(b.lockRequiresPin, isFalse);
    final d = AccountingBasics.fromJson({});
    expect(d.categories, defaultExpenseCategories);
    expect(d.cashDifferenceTolerance, 0);
    expect(d.lockRequiresPin, isTrue);
  });

  test('an expense reads its receipt state and money', () {
    final e = AccExpense.fromJson({
      'id': 'e-1',
      'date': '2026-11-20T00:00:00.000Z',
      'category': 'petty_cash',
      'paidTo': 'Ice supplier',
      'amount': 1800,
      'gstAmount': '0',
      'paidFrom': 'CASH_DRAWER',
      'receiptUrl': '/uploads/receipts/x.jpg',
    });
    expect(e.date, '2026-11-20');
    expect(e.amount, '1800.00');
    expect(e.hasReceipt, isTrue);
    expect(AccExpense.fromJson({'id': 'e-3', 'paidFrom': 'BANK'}).hasReceipt, isFalse);
  });

  test('expense input leaves out empty optional fields', () {
    const i = ExpenseInput(
      date: '2026-11-20',
      category: 'petty_cash',
      paidTo: 'Ice supplier',
      amount: '1800.00',
      paidFrom: 'CASH_DRAWER',
      reference: '',
    );
    expect(i.toJson(), {
      'date': '2026-11-20',
      'category': 'petty_cash',
      'paidTo': 'Ice supplier',
      'amount': '1800.00',
      'gstAmount': '0.00',
      'paidFrom': 'CASH_DRAWER',
    });
  });

  test('the expense query has value equality and sends the category only when set', () {
    const a = ExpenseQuery(from: '2026-11-16', to: '2026-11-22');
    const b = ExpenseQuery(from: '2026-11-16', to: '2026-11-22');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.toQuery(), {'from': '2026-11-16', 'to': '2026-11-22'});
    expect(const ExpenseQuery(from: 'a', to: 'b', category: 'rent').toQuery()['category'], 'rent');
    expect(a == const ExpenseQuery(from: 'a', to: 'b'), isFalse);
  });

  test('a bill owes total less debit notes less payments', () {
    final b = AccBill.fromJson({
      'id': 'b-42',
      'number': 'BILL-0042',
      'vendorId': 'v-1',
      'vendorName': 'Sunrise Traders',
      'billDate': '2026-11-20',
      'dueDate': '2026-12-05',
      'taxableValue': '11800.00',
      'gstAmount': '2124.00',
      'total': '13924.00',
      'debitNotes': '590.00',
      'paid': '10000.00',
      'status': 'PARTLY_PAID',
    });
    expect(b.outstanding, 3334);
    expect(b.isSettled, isFalse);
    expect(AccBill.fromJson({'status': 'PAID', 'total': '10.00', 'paid': '10.00'}).isSettled, isTrue);
    expect(AccBill.fromJson({'total': '10.00', 'paid': '25.00'}).outstanding, 0);
  });

  test('bill detail reads payments and debit notes whichever way they come', () {
    final d = BillDetail.fromJson({
      'id': 'b-42',
      'number': 'BILL-0042',
      'vendor': {'id': 'v-1', 'name': 'Sunrise Traders'},
      'total': '13924.00',
      'debitNotes': [
        {'number': 'DN-0007', 'amount': '590.00', 'reason': 'Damaged crates', 'date': '2026-11-20'},
      ],
      'debitNotesTotal': '590.00',
      'allocations': [
        {'amount': '10000.00', 'payment': {'number': 'VP-0019', 'date': '2026-11-27', 'mode': 'NEFT', 'reference': 'N1'}},
      ],
    });
    expect(d.bill.vendorName, 'Sunrise Traders');
    expect(d.bill.debitNotes, '590.00');
    expect(d.debitNotes.single.number, 'DN-0007');
    expect(d.allocations.single.number, 'VP-0019');
    expect(d.allocations.single.reference, 'N1');
  });

  test('the bill list carries the ageing', () {
    final l = BillList.fromJson({
      'data': [
        {'id': 'b-1', 'number': 'BILL-1', 'total': '100.00'},
      ],
      'ageing': {'current': '3334.00', 'd1_30': '8400.00', 'd31_60': 0, 'd61_90': '0', 'd90p': null},
    });
    expect(l.data.length, 1);
    expect(l.ageing.current, '3334.00');
    expect(l.ageing.d1to30, '8400.00');
    expect(l.ageing.d90plus, '0.00');
    expect(l.ageing.total, 11734);
  });

  test('bill edit and vendor payment bodies', () {
    expect(const BillEdit(gstAmount: '2124.00').toJson(), {'gstAmount': '2124.00'});
    const pay = VendorPaymentInput(
      vendorId: 'v-1',
      date: '2026-11-27',
      amount: '10000.00',
      paidFrom: 'BANK',
      mode: 'NEFT',
      reference: 'N1',
      allocations: [BillAllocation(billId: 'b-42', amount: '10000.00')],
    );
    expect(pay.toJson(), {
      'vendorId': 'v-1',
      'date': '2026-11-27',
      'amount': '10000.00',
      'paidFrom': 'BANK',
      'mode': 'NEFT',
      'reference': 'N1',
      'allocations': [
        {'billId': 'b-42', 'amount': '10000.00'},
      ],
    });
  });

  test('a house account knows its headroom and when it is over the limit', () {
    final a = HouseAccount.fromJson({
      'customerId': 'c-1',
      'name': 'Hotel Grand (corporate)',
      'creditLimit': '50000',
      'balance': '15500',
      'oldestUnpaid': '2026-11-20T00:00:00Z',
      'ageing': {'current': '15500.00'},
    });
    expect(a.headroom, 34500);
    expect(a.overLimit, isFalse);
    expect(a.oldestUnpaid, '2026-11-20');
    expect(a.enabled, isTrue);
    final over = HouseAccount.fromJson({'customerId': 'c-2', 'creditLimit': '25000', 'balance': '26000'});
    expect(over.overLimit, isTrue);
    expect(over.headroom, -1000);
    final none = HouseAccount.fromJson({'customerId': 'c-3', 'balance': '10'});
    expect(none.headroom, isNull);
    expect(none.overLimit, isFalse);
  });

  test('a statement keeps running balances and closes on the last one', () {
    final s = HouseStatement.fromJson({
      'customer': {'id': 'c-1', 'name': 'Hotel Grand (corporate)'},
      'entries': [
        {'date': '2026-11-20', 'kind': 'CHARGE', 'amount': '15500.00', 'balance': '15500.00', 'reference': 'A-118'},
        {'date': '2026-11-27', 'kind': 'SETTLEMENT', 'amount': '-15500.00', 'balance': '0.00', 'mode': 'BANK'},
      ],
    });
    expect(s.customerId, 'c-1');
    expect(s.entries.length, 2);
    expect(s.entries.last.mode, 'BANK');
    expect(s.closingBalance, '0.00');
  });

  test('settlement and cash movement bodies', () {
    expect(
      const SettlementInput(date: '2026-11-27', amount: '15500.00', mode: 'BANK', reference: 'N9').toJson(),
      {'date': '2026-11-27', 'amount': '15500.00', 'mode': 'BANK', 'reference': 'N9'},
    );
    expect(
      const CashMovementInput(type: 'PAID_IN', amount: '1500.00', reason: 'Reservation deposit', counterKey: 'CUSTOMER_DEPOSITS')
          .toJson(),
      {'type': 'PAID_IN', 'amount': '1500.00', 'reason': 'Reservation deposit', 'counterKey': 'CUSTOMER_DEPOSITS'},
    );
    expect(
      const CashMovementInput(type: 'PAID_OUT', amount: '200.00', reason: 'Courier').toJson().containsKey('counterKey'),
      isFalse,
    );
  });

  test('dates convert both ways', () {
    expect(wireDate('2026-11-20T10:00:00Z'), '2026-11-20');
    expect(wireDate(null), '');
    expect(wireDate('nope'), '');
    expect(dateToWire(DateTime(2026, 1, 5)), '2026-01-05');
    expect(wireToDate('2026-11-20'), DateTime(2026, 11, 20));
    expect(wireToDate('bad'), isNull);
  });
}
