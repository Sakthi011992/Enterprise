import '../../../core/auth/api_error.dart';
import '../../../core/files/pick_file.dart';
import '../../reports/data/day_close_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_models.dart';
import 'gst_models.dart';
import 'accounting_repository.dart';

/// Manager PIN the mock accepts.
const mockManagerPin = '4321';

/// In-memory accounting API with the design board's figures: Z for Fri 20 Nov
/// (cash 38,450 expected, card 92,300, UPI 61,870, house accounts 15,500), the
/// three expenses, Sunrise Traders' bill, and Hotel Grand's house account.
/// Used by `--dart-define=ACCOUNTING_MOCK=true` and by widget tests. It records
/// what the screens sent so tests can check it.
class MockAccountingRepository implements AccountingRepository {
  MockAccountingRepository({
    DateTime? now,
    AccountingBasics? basics,
    List<HouseAccount>? houseAccounts,
    List<AccBill>? bills,
    this.openingFloat = '5000.00',
  }) {
    _now = now ?? DateTime(2026, 11, 20, 12);
    _basics = basics ?? const AccountingBasics();
    _house = List.of(houseAccounts ?? demoHouseAccounts());
    _expenses = List.of(demoExpenses());
    _bills = List.of(bills ?? demoBills());
    for (final a in _house) {
      _statements[a.customerId] = [
        if (a.balanceValue > 0)
          HouseEntry(
            date: '2026-11-20',
            kind: HouseEntryKinds.charge,
            amount: a.balance,
            balance: a.balance,
            reference: 'Bill A-118',
          ),
      ];
    }
  }

  late DateTime _now;
  late AccountingBasics _basics;
  late List<HouseAccount> _house;
  late List<AccExpense> _expenses;
  late List<AccBill> _bills;
  final Map<String, List<HouseEntry>> _statements = {};
  final Set<String> _lockedDates = {};
  final Map<String, DayCount> _lockedCounts = {};
  int _seq = 100;

  final String openingFloat;

  /// What the screens sent, newest only.
  ZLockInput? lastLock;

  /// Ledger warnings the lock answers with (A-D: `warnings: string[]`).
  List<String> lockWarnings = const [];
  ExpenseInput? lastExpenseInput;
  String? lastExpenseId;
  String? lastDeletedExpense;
  VendorPaymentInput? lastPayment;
  BillEdit? lastBillEdit;
  String? lastSettlementCustomer;
  SettlementInput? lastSettlement;
  CashMovementInput? lastCashMovement;
  String? lastUploadName;
  ({String customerId, bool enabled, String? creditLimit})? lastHouseSetting;
  String? lastBillsStatus;
  ExpenseQuery? lastExpenseQuery;

  /// Every call in order, for tests that check the sequence.
  final List<String> log = [];

  /// Makes the next call throw this once.
  ApiError? failNext;

  void _maybeFail() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  String get _today => dateToWire(_now);

  // --- demo data -----------------------------------------------------------

  static List<HouseAccount> demoHouseAccounts() => const [
        HouseAccount(
          customerId: 'c-hotel',
          name: 'Hotel Grand (corporate)',
          creditLimit: '50000.00',
          balance: '15500.00',
          oldestUnpaid: '2026-11-20',
          ageing: BillAgeing(current: '15500.00'),
        ),
        HouseAccount(
          customerId: 'c-sea',
          name: 'Sea View Caterers',
          creditLimit: '25000.00',
          balance: '26000.00',
          oldestUnpaid: '2026-09-28',
          ageing: BillAgeing(d31to60: '26000.00'),
        ),
        HouseAccount(customerId: 'c-nolimit', name: 'Anand Associates', balance: '0.00'),
      ];

  static List<AccExpense> demoExpenses() => const [
        AccExpense(
          id: 'e-1',
          date: '2026-11-20',
          category: 'petty_cash',
          paidTo: 'Ice supplier',
          amount: '1800.00',
          paidFrom: PaidFrom.cashDrawer,
          receiptUrl: '/uploads/receipts/demo-ice.jpg',
        ),
        AccExpense(
          id: 'e-2',
          date: '2026-11-19',
          category: 'repairs',
          paidTo: 'Beer line cleaning',
          amount: '4500.00',
          paidFrom: PaidFrom.bank,
          receiptUrl: '/uploads/receipts/demo-beer-line.jpg',
        ),
        AccExpense(
          id: 'e-3',
          date: '2026-11-18',
          category: 'utilities',
          paidTo: 'Electricity board',
          amount: '62400.00',
          paidFrom: PaidFrom.bank,
        ),
      ];

  static List<AccBill> demoBills() => const [
        AccBill(
          id: 'b-42',
          number: 'BILL-0042',
          vendorId: 'v-sunrise',
          vendorName: 'Sunrise Traders',
          grnId: 'g-101',
          grnNumber: 'GRN-0101',
          vendorInvoiceNo: 'ST/2291',
          billDate: '2026-11-20',
          dueDate: '2026-12-05',
          taxableValue: '11800.00',
          gstAmount: '2124.00',
          total: '13924.00',
          debitNotes: '590.00',
          status: BillStatuses.open,
        ),
        AccBill(
          id: 'b-40',
          number: 'BILL-0040',
          vendorId: 'v-metro',
          vendorName: 'Metro Produce',
          billDate: '2026-10-27',
          dueDate: '2026-11-10',
          taxableValue: '8400.00',
          total: '8400.00',
          status: BillStatuses.open,
        ),
        AccBill(
          id: 'b-38',
          number: 'BILL-0038',
          vendorId: 'v-sunrise',
          vendorName: 'Sunrise Traders',
          billDate: '2026-11-02',
          dueDate: '2026-11-17',
          taxableValue: '6000.00',
          total: '6000.00',
          paid: '6000.00',
          status: BillStatuses.paid,
        ),
      ];

  // --- day close -----------------------------------------------------------

  @override
  Future<GstSummary> gstSummary(String month) async {
    log.add('gstSummary');
    _maybeFail();
    return GstSummary.fromJson({
      'month': month,
      'bills': 1240,
      'rows': [
        {'key': 'GST5', 'name': 'GST 5% (restaurant)', 'rate': 5, 'isLiquor': false, 'taxable': 782400, 'cgst': 19560, 'sgst': 19560, 'igst': 0, 'other': 0, 'totalTax': 39120},
        {'key': 'GST18', 'name': 'GST 18% (service)', 'rate': 18, 'isLiquor': false, 'taxable': 110000, 'cgst': 9900, 'sgst': 9900, 'igst': 0, 'other': 0, 'totalTax': 19800},
        {'key': 'VAT_LIQUOR', 'name': 'VAT 20% (liquor)', 'rate': 20, 'isLiquor': true, 'taxable': 280000, 'cgst': 0, 'sgst': 0, 'igst': 0, 'other': 56000, 'totalTax': 56000},
      ],
      'totals': {'taxable': 892400, 'outputGst': 58920, 'cgst': 29460, 'sgst': 29460, 'igst': 0, 'nonGstTax': 56000, 'nonGstTaxable': 280000},
      'linesWithoutTax': 0,
    });
  }

  @override
  Future<ZPreview> zPreview({String? date}) async {
    log.add('zPreview');
    _maybeFail();
    final d = date ?? _today;
    final locked = _lockedDates.contains(d);
    final count = _lockedCounts[d];
    final cashExpected = 38450.0;
    final cashCounted = count?.total;
    return ZPreview(
      date: d,
      status: locked ? 'LOCKED' : 'OPEN',
      rows: [
        ZRow(
          method: ZMethods.cash,
          expected: wire2(cashExpected),
          counted: cashCounted == null ? null : wire2(cashCounted),
          difference: cashCounted == null ? null : wire2(cashDifference(cashCounted, cashExpected)),
        ),
        const ZRow(method: ZMethods.card, expected: '92300.00', counted: '92300.00', difference: '0.00'),
        const ZRow(method: ZMethods.upi, expected: '61870.00', counted: '61870.00', difference: '0.00'),
        const ZRow(method: ZMethods.houseAccount, expected: '15500.00'),
      ],
      voids: const ZAmount(amount: '1840.00', count: 3),
      discounts: const ZAmount(amount: '6210.00', count: 11),
      comps: const ZAmount(amount: '2300.00', count: 4),
      refunds: const ZAmount(amount: '840.00', count: 1),
      openingFloat: openingFloat,
      paidIns: '1500.00',
      paidOuts: '200.00',
      drawerExpenses: '1800.00',
    );
  }

  @override
  Future<ZPreview> zLock(ZLockInput input) async {
    log.add('zLock');
    _maybeFail();
    if (_lockedDates.contains(input.date)) {
      throw const ApiError(status: 409, code: 'DAY_LOCKED', message: 'This day is locked.');
    }
    final count = DayCount.fromWire(input.denominations);
    final diff = cashDifference(count.total, 38450);
    if (reasonRequired(diff, _basics.cashDifferenceTolerance) &&
        (input.differenceReason == null || input.differenceReason!.isEmpty)) {
      throw const ApiError(status: 400, code: 'REASON_REQUIRED', message: 'A reason is required.');
    }
    if (_basics.lockRequiresPin && input.managerPin != mockManagerPin) {
      throw const ApiError(status: 403, code: 'PIN_INVALID', message: 'PIN is not valid.');
    }
    lastLock = input;
    _lockedDates.add(input.date);
    _lockedCounts[input.date] = count;
    final locked = await zPreview(date: input.date);
    return ZPreview(
      date: locked.date,
      status: locked.status,
      rows: locked.rows,
      openingFloat: locked.openingFloat,
      warnings: lockWarnings,
    );
  }

  @override
  Future<AccountingBasics> basics() async {
    log.add('basics');
    _maybeFail();
    return _basics;
  }

  @override
  Future<DaySummary> xReport() async {
    log.add('xReport');
    _maybeFail();
    return DaySummary.fromJson({
      'businessDate': _today,
      'orders': {'paid': 142, 'void': 3, 'open': 2},
      'gross': '208120.00',
      'discounts': '6210.00',
      'serviceCharge': '0.00',
      'roundOff': '0.00',
      'net': '201910.00',
      'tips': '1240.00',
      'cashExpected': '38450.00',
      'tax': const [],
      'byPayment': [
        {'method': 'CASH', 'count': 61, 'amount': '38450.00'},
        {'method': 'CARD', 'count': 47, 'amount': '92300.00'},
        {'method': 'UPI', 'count': 31, 'amount': '61870.00'},
        {'method': 'HOUSE_ACCOUNT', 'count': 3, 'amount': '15500.00'},
      ],
      'voids': {'count': 3, 'amount': '1840.00'},
      'refunds': {'count': 1, 'amount': '840.00'},
    });
  }

  // --- expenses ------------------------------------------------------------

  void _assertExpenseOpen(String date) {
    if (_lockedDates.contains(date)) {
      throw const ApiError(status: 409, code: 'DAY_LOCKED', message: 'This day is locked.');
    }
  }

  @override
  Future<ExpensePage> expenses(ExpenseQuery query) async {
    log.add('expenses');
    _maybeFail();
    lastExpenseQuery = query;
    final rows = [
      for (final e in _expenses)
        if (e.date.compareTo(query.from) >= 0 &&
            e.date.compareTo(query.to) <= 0 &&
            (query.category.isEmpty || e.category == query.category))
          e,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final totals = <String, double>{};
    for (final e in rows) {
      totals[e.category] = (totals[e.category] ?? 0) + moneyNum(e.amount);
    }
    return ExpensePage(
      data: rows,
      totalsByCategory: {for (final e in totals.entries) e.key: wire2(e.value)},
    );
  }

  AccExpense _expenseFrom(String id, ExpenseInput i) => AccExpense(
        id: id,
        date: i.date,
        category: i.category,
        paidTo: i.paidTo,
        amount: i.amount,
        gstAmount: i.gstAmount,
        paidFrom: i.paidFrom,
        reference: i.reference,
        receiptUrl: i.receiptUrl,
        notes: i.notes,
      );

  @override
  Future<AccExpense> createExpense(ExpenseInput input) async {
    log.add('createExpense');
    _maybeFail();
    _assertExpenseOpen(input.date);
    lastExpenseInput = input;
    final e = _expenseFrom('e-${_seq++}', input);
    _expenses.add(e);
    return e;
  }

  @override
  Future<AccExpense> updateExpense(String id, ExpenseInput input) async {
    log.add('updateExpense');
    _maybeFail();
    final i = _expenses.indexWhere((e) => e.id == id);
    if (i < 0) throw const ApiError(status: 404, code: 'EXPENSE_NOT_FOUND', message: 'Not found.');
    _assertExpenseOpen(_expenses[i].date);
    _assertExpenseOpen(input.date);
    lastExpenseInput = input;
    lastExpenseId = id;
    final e = _expenseFrom(id, input);
    _expenses[i] = e;
    return e;
  }

  @override
  Future<void> deleteExpense(String id) async {
    log.add('deleteExpense');
    _maybeFail();
    final i = _expenses.indexWhere((e) => e.id == id);
    if (i < 0) return;
    _assertExpenseOpen(_expenses[i].date);
    lastDeletedExpense = id;
    _expenses.removeAt(i);
  }

  @override
  Future<String> uploadReceipt(PickedFileData file) async {
    log.add('uploadReceipt');
    _maybeFail();
    lastUploadName = file.name;
    return '/uploads/receipts/${file.name}';
  }

  // --- payables ------------------------------------------------------------

  @override
  Future<BillList> bills({String? status}) async {
    log.add('bills');
    _maybeFail();
    lastBillsStatus = status;
    final rows = [
      for (final b in _bills)
        if (status == null || status.isEmpty || b.status == status) b,
    ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    // Ageing always covers everything unpaid, whatever the list filter.
    return BillList(data: rows, ageing: ageingOf(_bills, _now));
  }

  @override
  Future<BillDetail> bill(String id) async {
    log.add('bill');
    _maybeFail();
    final b = _bills.firstWhere((x) => x.id == id);
    return BillDetail(
      bill: b,
      allocations: [
        if (moneyNum(b.paid) > 0)
          BillAllocationRow(date: '2026-11-17', amount: b.paid, number: 'VP-0018', mode: 'NEFT', reference: 'NEFT88123'),
      ],
      debitNotes: [
        if (moneyNum(b.debitNotes) > 0)
          DebitNoteRow(date: '2026-11-20', amount: b.debitNotes, number: 'DN-0007', reason: 'Damaged crates'),
      ],
    );
  }

  @override
  Future<AccBill> updateBill(String id, BillEdit edit) async {
    log.add('updateBill');
    _maybeFail();
    final i = _bills.indexWhere((b) => b.id == id);
    final old = _bills[i];
    final taxable = edit.taxableValue ?? old.taxableValue;
    final gst = edit.gstAmount ?? old.gstAmount;
    final total = wire2(moneyNum(taxable) + moneyNum(gst));
    if (moneyNum(total) < moneyNum(old.paid)) {
      throw const ApiError(status: 400, code: 'BILL_BELOW_PAID', message: 'Below paid.');
    }
    lastBillEdit = edit;
    final updated = AccBill(
      id: old.id,
      number: old.number,
      vendorId: old.vendorId,
      vendorName: old.vendorName,
      grnId: old.grnId,
      grnNumber: old.grnNumber,
      vendorInvoiceNo: edit.vendorInvoiceNo ?? old.vendorInvoiceNo,
      billDate: edit.billDate ?? old.billDate,
      dueDate: edit.dueDate ?? old.dueDate,
      taxableValue: taxable,
      gstAmount: gst,
      total: total,
      debitNotes: old.debitNotes,
      paid: old.paid,
      status: old.status,
      notes: edit.notes ?? old.notes,
    );
    _bills[i] = updated;
    return updated;
  }

  @override
  Future<VendorPaymentResult> payVendor(VendorPaymentInput input) async {
    log.add('payVendor');
    _maybeFail();
    final amount = moneyNum(input.amount);
    final allocations = input.allocations;
    var sum = 0.0;
    for (final a in allocations) {
      final b = _bills.firstWhere((x) => x.id == a.billId);
      if (moneyNum(a.amount) > b.outstanding + 0.001) {
        throw const ApiError(status: 400, code: 'OVERPAYMENT', message: 'More than is owed.');
      }
      sum += moneyNum(a.amount);
    }
    if (allocations.isNotEmpty && (sum - amount).abs() > 0.001) {
      throw const ApiError(status: 400, code: 'ALLOCATION_MISMATCH', message: 'Allocations differ.');
    }
    lastPayment = input;
    for (final a in allocations) {
      final i = _bills.indexWhere((x) => x.id == a.billId);
      final b = _bills[i];
      final paid = moneyNum(b.paid) + moneyNum(a.amount);
      final settled = paid + moneyNum(b.debitNotes) >= moneyNum(b.total) - 0.001;
      _bills[i] = AccBill(
        id: b.id,
        number: b.number,
        vendorId: b.vendorId,
        vendorName: b.vendorName,
        grnId: b.grnId,
        grnNumber: b.grnNumber,
        vendorInvoiceNo: b.vendorInvoiceNo,
        billDate: b.billDate,
        dueDate: b.dueDate,
        taxableValue: b.taxableValue,
        gstAmount: b.gstAmount,
        total: b.total,
        debitNotes: b.debitNotes,
        paid: wire2(paid),
        status: settled ? BillStatuses.paid : BillStatuses.partlyPaid,
        notes: b.notes,
      );
    }
    return VendorPaymentResult(id: 'vp-${_seq++}', number: 'VP-0019', amount: input.amount);
  }

  // --- receivables ---------------------------------------------------------

  @override
  Future<List<HouseAccount>> houseAccounts() async {
    log.add('houseAccounts');
    _maybeFail();
    return List.of(_house);
  }

  @override
  Future<HouseStatement> houseStatement(String customerId, {String? from, String? to}) async {
    log.add('houseStatement');
    _maybeFail();
    final a = _house.firstWhere((x) => x.customerId == customerId);
    final entries = _statements[customerId] ?? const <HouseEntry>[];
    return HouseStatement(
      customerId: customerId,
      name: a.name,
      entries: List.of(entries),
      closingBalance: a.balance,
    );
  }

  @override
  Future<void> settleHouse(String customerId, SettlementInput input) async {
    log.add('settleHouse');
    _maybeFail();
    final i = _house.indexWhere((x) => x.customerId == customerId);
    final a = _house[i];
    final amount = moneyNum(input.amount);
    if (amount > a.balanceValue + 0.001) {
      throw const ApiError(status: 400, code: 'SETTLEMENT_EXCEEDS_BALANCE', message: 'More than the balance.');
    }
    lastSettlementCustomer = customerId;
    lastSettlement = input;
    final balance = wire2(a.balanceValue - amount);
    _house[i] = HouseAccount(
      customerId: a.customerId,
      name: a.name,
      enabled: a.enabled,
      creditLimit: a.creditLimit,
      balance: balance,
      oldestUnpaid: moneyNum(balance) > 0 ? a.oldestUnpaid : null,
      ageing: moneyNum(balance) > 0 ? a.ageing : const BillAgeing(),
    );
    (_statements[customerId] ??= []).add(HouseEntry(
      date: input.date,
      kind: HouseEntryKinds.settlement,
      amount: '-${input.amount}',
      balance: balance,
      reference: input.reference,
      mode: input.mode,
    ));
  }

  @override
  Future<void> setHouseAccount(String customerId, {required bool enabled, String? creditLimit}) async {
    log.add('setHouseAccount');
    _maybeFail();
    lastHouseSetting = (customerId: customerId, enabled: enabled, creditLimit: creditLimit);
    final i = _house.indexWhere((x) => x.customerId == customerId);
    if (i < 0) {
      _house.add(HouseAccount(
        customerId: customerId,
        name: 'Customer $customerId',
        enabled: enabled,
        creditLimit: creditLimit,
      ));
      return;
    }
    final a = _house[i];
    _house[i] = HouseAccount(
      customerId: a.customerId,
      name: a.name,
      enabled: enabled,
      creditLimit: creditLimit,
      balance: a.balance,
      oldestUnpaid: a.oldestUnpaid,
      ageing: a.ageing,
    );
  }

  // --- cash movements and POS ---------------------------------------------

  @override
  Future<void> createCashMovement(CashMovementInput input) async {
    log.add('createCashMovement');
    _maybeFail();
    _assertExpenseOpen(_today);
    lastCashMovement = input;
  }

  @override
  Future<HouseAccountInfo?> houseAccountFor(String customerId) async {
    log.add('houseAccountFor');
    _maybeFail();
    for (final a in _house) {
      if (a.customerId == customerId) return HouseAccountInfo.fromAccount(a);
    }
    return null;
  }
}
