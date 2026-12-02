import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/domain/accounting_rules.dart';

AccBill bill(String id, String due, String total, {String paid = '0.00', String debit = '0.00', String status = 'OPEN'}) =>
    AccBill(
      id: id,
      number: id.toUpperCase(),
      vendorId: 'v',
      vendorName: 'Vendor',
      billDate: '2026-10-01',
      dueDate: due,
      taxableValue: total,
      total: total,
      paid: paid,
      debitNotes: debit,
      status: status,
    );

void main() {
  group('denomination count', () {
    test('adds notes times face and the coins', () {
      final c = DayCount(notes: {500: 58, 200: 31, 100: 24, 50: 8}, coins: 120);
      expect(c.amountOf(500), 29000);
      expect(c.amountOf(200), 6200);
      expect(c.amountOf(100), 2400);
      expect(c.amountOf(50), 400);
      expect(c.total, 38120);
      expect(c.isEmpty, isFalse);
    });

    test('an empty count is empty', () {
      expect(const DayCount().total, 0);
      expect(const DayCount().isEmpty, isTrue);
    });

    test('goes on the wire as the lock body expects', () {
      final c = DayCount(notes: {500: 58, 200: 31, 100: 24, 50: 8}, coins: 120);
      expect(c.toWire(), {'500': 58, '200': 31, '100': 24, '50': 8, 'coins': '120.00'});
    });

    test('reads the wire form back', () {
      final c = DayCount.fromWire({'500': 58, '200': '31', '100': 24, '50': 8, 'coins': '120.00'});
      expect(c.total, 38120);
    });

    test('typed counts: digits only, bad input is zero', () {
      expect(parseNoteCount('58'), 58);
      expect(parseNoteCount(' 7 '), 7);
      expect(parseNoteCount('-3'), 0);
      expect(parseNoteCount('4.5'), 0);
      expect(parseNoteCount('abc'), 0);
      expect(parseCoins('120'), 120);
      expect(parseCoins('1,250.50'), 1250.5);
      expect(parseCoins('-5'), 0);
      expect(parseCoins('x'), 0);
    });
  });

  group('difference and reason', () {
    test('counted minus expected, negative is short', () {
      expect(cashDifference(38120, 38450), -330);
      expect(cashDifference(38450, 38450), 0);
      expect(cashDifference(38500.5, 38450), 50.5);
    });

    test('a reason is needed only above the tolerance', () {
      expect(reasonRequired(-330, 0), isTrue);
      expect(reasonRequired(330, 0), isTrue);
      expect(reasonRequired(0, 0), isFalse);
      expect(reasonRequired(-330, 500), isFalse);
      expect(reasonRequired(-500, 500), isFalse);
      expect(reasonRequired(-500.5, 500), isTrue);
    });

    test('the stored reason is the chip, with the note after it', () {
      expect(buildDifferenceReason(ZReasons.changeWrong, ''), 'Change given wrongly');
      expect(buildDifferenceReason(ZReasons.changeWrong, ' two 500s '), 'Change given wrongly: two 500s');
      expect(buildDifferenceReason(ZReasons.other, 'Bank run'), 'Bank run');
      expect(buildDifferenceReason(ZReasons.other, ''), 'Other');
      expect(buildDifferenceReason(null, ''), isNull);
      expect(buildDifferenceReason(null, 'note only'), 'note only');
    });
  });

  group('lock block', () {
    final counted = DayCount(notes: {500: 58, 200: 31, 100: 24, 50: 8}, coins: 120);

    LockBlock block({
      DayCount? count,
      double diff = -330,
      double tol = 0,
      String? chip,
      String note = '',
      String pin = '',
      bool pinRequired = true,
    }) =>
        lockBlock(
          count: count ?? counted,
          difference: diff,
          tolerance: tol,
          chip: chip,
          note: note,
          pin: pin,
          pinRequired: pinRequired,
        );

    test('nothing counted blocks first', () {
      expect(block(count: const DayCount()), LockBlock.noCount);
    });

    test('a difference above tolerance needs a chip', () {
      expect(block(pin: '4321'), LockBlock.reasonMissing);
      expect(block(chip: ZReasons.changeWrong, pin: '4321'), LockBlock.none);
    });

    test('Other needs a note', () {
      expect(block(chip: ZReasons.other, pin: '4321'), LockBlock.noteMissing);
      expect(block(chip: ZReasons.other, note: 'Bank run', pin: '4321'), LockBlock.none);
    });

    test('within tolerance no reason is needed', () {
      expect(block(tol: 500, pin: '4321'), LockBlock.none);
    });

    test('the PIN is needed when the config asks for it', () {
      expect(block(chip: ZReasons.changeWrong), LockBlock.pinMissing);
      expect(block(chip: ZReasons.changeWrong, pin: '12'), LockBlock.pinMissing);
      expect(block(chip: ZReasons.changeWrong, pinRequired: false), LockBlock.none);
    });
  });

  group('expense form', () {
    test('a good form has no errors', () {
      expect(
        validateExpense(category: 'utilities', paidTo: 'Electricity board', amountText: '62,400', gstText: ''),
        isEmpty,
      );
    });

    test('flags the empty fields', () {
      final e = validateExpense(category: null, paidTo: ' ', amountText: '', gstText: '');
      expect(e[ExpenseField.category], ExpenseFieldError.required);
      expect(e[ExpenseField.paidTo], ExpenseFieldError.required);
      expect(e[ExpenseField.amount], ExpenseFieldError.invalid);
      expect(e.containsKey(ExpenseField.gst), isFalse);
    });

    test('GST is optional but cannot exceed the amount', () {
      expect(
        validateExpense(category: 'rent', paidTo: 'x', amountText: '1000', gstText: '180')[ExpenseField.gst],
        isNull,
      );
      expect(
        validateExpense(category: 'rent', paidTo: 'x', amountText: '1000', gstText: '1200')[ExpenseField.gst],
        ExpenseFieldError.gstTooHigh,
      );
      expect(
        validateExpense(category: 'rent', paidTo: 'x', amountText: '1000', gstText: 'abc')[ExpenseField.gst],
        ExpenseFieldError.invalid,
      );
    });

    test('a cashier may only pay from the drawer', () {
      expect(paidFromOptions(fullAccess: false), [PaidFrom.cashDrawer]);
      expect(paidFromOptions(fullAccess: true), [PaidFrom.cashDrawer, PaidFrom.pettyCash, PaidFrom.bank]);
    });
  });

  group('periods', () {
    test('the week holding Fri 20 Nov 2026 is Mon 16 to Sun 22', () {
      expect(weekRange(DateTime(2026, 11, 20, 12)), ('2026-11-16', '2026-11-22'));
      expect(weekRange(DateTime(2026, 11, 22)), ('2026-11-16', '2026-11-22'));
      expect(weekRange(DateTime(2026, 11, 16)), ('2026-11-16', '2026-11-22'));
    });

    test('last week and the month', () {
      expect(weekRange(DateTime(2026, 11, 20), weeksBack: 1), ('2026-11-09', '2026-11-15'));
      expect(monthRange(DateTime(2026, 11, 20)), ('2026-11-01', '2026-11-30'));
      expect(monthRange(DateTime(2026, 2, 3)), ('2026-02-01', '2026-02-28'));
    });
  });

  group('ageing', () {
    final asOf = DateTime(2026, 11, 20, 15);

    test('buckets by days past due', () {
      expect(ageBucket('2026-12-05', asOf), AgeBucket.current);
      expect(ageBucket('2026-11-20', asOf), AgeBucket.current);
      expect(ageBucket('2026-11-19', asOf), AgeBucket.d1to30);
      expect(ageBucket('2026-10-21', asOf), AgeBucket.d1to30);
      expect(ageBucket('2026-10-20', asOf), AgeBucket.d31to60);
      expect(ageBucket('2026-09-21', asOf), AgeBucket.d31to60);
      expect(ageBucket('2026-09-20', asOf), AgeBucket.d61to90);
      expect(ageBucket('2026-08-01', asOf), AgeBucket.d90plus);
    });

    test('days past due is negative before the due date', () {
      expect(daysPastDue('2026-12-05', asOf), -15);
      expect(daysPastDue('2026-11-10', asOf), 10);
    });

    test('sums unpaid bills only, net of debit notes and payments', () {
      final a = ageingOf([
        bill('b1', '2026-12-05', '13924.00', debit: '590.00', paid: '10000.00', status: 'PARTLY_PAID'),
        bill('b2', '2026-11-10', '8400.00'),
        bill('b3', '2026-11-17', '6000.00', paid: '6000.00', status: 'PAID'),
      ], asOf);
      expect(a.current, '3334.00');
      expect(a.d1to30, '8400.00');
      expect(a.total, 11734);
    });
  });

  group('allocate a payment', () {
    final bills = [
      const PayableBill(id: 'late', outstanding: 5000, dueDate: '2026-11-10'),
      const PayableBill(id: 'soon', outstanding: 7000, dueDate: '2026-12-01'),
    ];

    test('oldest due first', () {
      expect(allocateOldestFirst(6000, bills), {'late': 5000, 'soon': 1000});
      expect(allocateOldestFirst(3000, bills), {'late': 3000});
    });

    test('does not depend on the order given', () {
      expect(allocateOldestFirst(6000, bills.reversed.toList()), {'late': 5000, 'soon': 1000});
    });

    test('the full amount clears everything', () {
      expect(allocateOldestFirst(12000, bills), {'late': 5000, 'soon': 7000});
    });

    test('more than is owed is refused', () {
      expect(allocateOldestFirst(12000.01, bills), isNull);
    });

    test('zero allocates nothing', () {
      expect(allocateOldestFirst(0, bills), isEmpty);
    });
  });

  group('bill edit', () {
    String? check({String taxable = '11800', String gst = '2124', double paid = 0, String due = '2026-12-05'}) {
      final e = validateBillEdit(
        taxableText: taxable,
        gstText: gst,
        paid: paid,
        debitNotes: 0,
        billDate: '2026-11-20',
        dueDate: due,
      );
      return e?.name;
    }

    test('a good edit passes', () => expect(check(), isNull));
    test('taxable must be above zero', () => expect(check(taxable: '0'), 'amountInvalid'));
    test('GST must be a number of zero or more', () {
      expect(check(gst: '-1'), 'gstInvalid');
      expect(check(gst: ''), isNull);
    });
    test('the total cannot fall below what is paid', () => expect(check(paid: 20000), 'belowPaid'));
    test('due cannot be before the bill date', () => expect(check(due: '2026-11-01'), 'dueBeforeBill'));
  });

  group('house account', () {
    test('fits under the limit', () {
      expect(fitsHouseLimit(balance: 15500, limit: 50000, amount: 34500), isTrue);
      expect(fitsHouseLimit(balance: 15500, limit: 50000, amount: 34500.01), isFalse);
      expect(fitsHouseLimit(balance: 15500, limit: null, amount: 1e9), isTrue);
    });

    test('a settlement cannot exceed the balance', () {
      expect(validateSettlement(amountText: '15500', balance: 15500), isNull);
      expect(validateSettlement(amountText: '15500.01', balance: 15500), SettlementError.exceedsBalance);
      expect(validateSettlement(amountText: '0', balance: 15500), SettlementError.amountInvalid);
      expect(validateSettlement(amountText: '', balance: 15500), SettlementError.amountInvalid);
    });

    test('credit limit: empty is no limit, otherwise above zero', () {
      expect(parseCreditLimit(''), (null, null));
      expect(parseCreditLimit('50,000'), ('50000.00', null));
      expect(parseCreditLimit('0').$2, LimitError.invalid);
      expect(parseCreditLimit('abc').$2, LimitError.invalid);
    });
  });

  group('cash movement', () {
    test('needs an amount and a reason of 3 characters', () {
      expect(validateCashMovement(amountText: '1500', reason: 'Reservation deposit · Arjun N'), isNull);
      expect(validateCashMovement(amountText: '', reason: 'Courier'), CashError.amountInvalid);
      expect(validateCashMovement(amountText: '0', reason: 'Courier'), CashError.amountInvalid);
      expect(validateCashMovement(amountText: '200', reason: 'ab'), CashError.reasonMissing);
    });
  });

  test('money goes out with two decimals', () {
    expect(wire2(1800), '1800.00');
    expect(wire2(0.1 + 0.2), '0.30');
  });
}
