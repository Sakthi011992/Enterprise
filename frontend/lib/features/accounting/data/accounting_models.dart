/// Accounting models for the day close, expenses, payables, receivables and
/// cash movement screens (PLAN 2.6, 2.7 and 2.8). Money keeps the wire form
/// (string, two decimals); dates are `YYYY-MM-DD` strings. Every `fromJson`
/// is tolerant of missing keys and of money sent as a number.
library;

import '../../pos/data/pos_models.dart';

/// `YYYY-MM-DD` from any ISO date or timestamp text. Empty when it is not one.
String wireDate(Object? v) {
  final s = v?.toString() ?? '';
  final m = RegExp(r'^\d{4}-\d{2}-\d{2}').firstMatch(s);
  return m == null ? '' : m.group(0)!;
}

/// `YYYY-MM-DD` for a local date.
String dateToWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Local midnight for a wire date, or null.
DateTime? wireToDate(String? wire) {
  if (wire == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(wire);
  if (m == null) return null;
  return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
}

double moneyNum(String? wire) => double.tryParse(wire ?? '') ?? 0;

// --- Z preview and lock ----------------------------------------------------

/// Payment methods as `GET /day-close/z-preview` names them.
abstract final class ZMethods {
  static const cash = 'CASH';
  static const card = 'CARD';
  static const upi = 'UPI';
  static const houseAccount = 'HOUSE_ACCOUNT';
}

class ZRow {
  const ZRow({required this.method, required this.expected, this.counted, this.difference});

  final String method;
  final String expected;

  /// Null when nothing is counted for the method (house accounts).
  final String? counted;
  final String? difference;

  factory ZRow.fromJson(Map<String, dynamic> j) => ZRow(
        method: readString(j, 'method'),
        expected: readMoney(j, 'expected'),
        counted: readMoneyOrNull(j, 'counted'),
        difference: readMoneyOrNull(j, 'difference'),
      );
}

/// `{amount, count}`: voids, discounts, comps and refunds on the Z report.
class ZAmount {
  const ZAmount({this.amount = '0.00', this.count = 0});

  final String amount;
  final int count;

  factory ZAmount.fromJson(Object? raw) {
    final j = asMap(raw);
    return ZAmount(amount: readMoney(j, 'amount'), count: readInt(j, 'count'));
  }
}

class ZPreview {
  const ZPreview({
    required this.date,
    this.status = 'OPEN',
    this.rows = const [],
    this.voids = const ZAmount(),
    this.discounts = const ZAmount(),
    this.comps = const ZAmount(),
    this.refunds = const ZAmount(),
    this.openingFloat = '0.00',
    this.paidIns = '0.00',
    this.paidOuts = '0.00',
    this.drawerExpenses = '0.00',
    this.warnings = const [],
  });

  final String date;

  /// `OPEN` or `LOCKED`.
  final String status;
  final List<ZRow> rows;
  final ZAmount voids;
  final ZAmount discounts;
  final ZAmount comps;
  final ZAmount refunds;
  final String openingFloat;
  final String paidIns;
  final String paidOuts;
  final String drawerExpenses;
  final List<String> warnings;

  bool get locked => status == 'LOCKED';

  ZRow? get cashRow {
    for (final r in rows) {
      if (r.method == ZMethods.cash) return r;
    }
    return null;
  }

  /// Cash the drawer should hold.
  double get cashExpected => moneyNum(cashRow?.expected);

  double get totalExpected => rows.fold(0.0, (a, r) => a + moneyNum(r.expected));

  /// Sum of the counted or settled column; rows with no count add nothing.
  double get totalCounted => rows.fold(0.0, (a, r) => a + moneyNum(r.counted));

  factory ZPreview.fromJson(Map<String, dynamic> j) => ZPreview(
        date: wireDate(j['date']),
        status: readString(j, 'status', 'OPEN'),
        rows: [for (final r in asMaps(j['rows'])) ZRow.fromJson(r)],
        voids: ZAmount.fromJson(j['voids']),
        discounts: ZAmount.fromJson(j['discounts']),
        comps: ZAmount.fromJson(j['comps']),
        refunds: ZAmount.fromJson(j['refunds']),
        openingFloat: readMoney(j, 'openingFloat'),
        paidIns: readMoney(j, 'paidIns'),
        paidOuts: readMoney(j, 'paidOuts'),
        drawerExpenses: readMoney(j, 'drawerExpenses'),
        warnings: asStrings(j['warnings']),
      );
}

/// Body of `POST /day-close/z-lock`.
class ZLockInput {
  const ZLockInput({
    required this.date,
    required this.denominations,
    this.differenceReason,
    required this.managerPin,
    required this.nextOpeningFloat,
  });

  final String date;

  /// `{ "500": 58, "200": 31, …, "coins": "120.00" }`.
  final Map<String, Object> denominations;
  final String? differenceReason;
  final String managerPin;
  final String nextOpeningFloat;

  Map<String, dynamic> toJson() => {
        'date': date,
        'denominations': denominations,
        if (differenceReason != null && differenceReason!.isNotEmpty) 'differenceReason': differenceReason,
        'managerPin': managerPin,
        'nextOpeningFloat': nextOpeningFloat,
      };
}

// --- config the screens need -----------------------------------------------

class ExpenseCategory {
  const ExpenseCategory({required this.key, required this.name});

  final String key;
  final String name;

  factory ExpenseCategory.fromJson(Map<String, dynamic> j) =>
      ExpenseCategory(key: readString(j, 'key'), name: readString(j, 'name'));
}

/// Defaults of the accounting config (PLAN 2.2), used when the config call fails.
const defaultExpenseCategories = [
  ExpenseCategory(key: 'utilities', name: 'Utilities'),
  ExpenseCategory(key: 'rent', name: 'Rent'),
  ExpenseCategory(key: 'salaries_advance', name: 'Salaries & advances'),
  ExpenseCategory(key: 'repairs', name: 'Repairs'),
  ExpenseCategory(key: 'petty_cash', name: 'Petty cash'),
  ExpenseCategory(key: 'marketing', name: 'Marketing'),
  ExpenseCategory(key: 'licences', name: 'Licences'),
  ExpenseCategory(key: 'consumables', name: 'Consumables'),
  ExpenseCategory(key: 'other', name: 'Other'),
];

/// The few `GET /accounting/config` values the A-E screens use.
class AccountingBasics {
  const AccountingBasics({
    this.categories = defaultExpenseCategories,
    this.cashDifferenceTolerance = 0,
    this.lockRequiresPin = true,
  });

  final List<ExpenseCategory> categories;
  final double cashDifferenceTolerance;
  final bool lockRequiresPin;

  String categoryName(String key) {
    for (final c in categories) {
      if (c.key == key) return c.name;
    }
    return key;
  }

  factory AccountingBasics.fromJson(Map<String, dynamic> j) {
    final cats = [for (final c in asMaps(j['expenseCategories'])) ExpenseCategory.fromJson(c)];
    final tol = j['cashDifferenceTolerance'];
    return AccountingBasics(
      categories: cats.isEmpty ? defaultExpenseCategories : cats,
      cashDifferenceTolerance: tol is num ? tol.toDouble() : (double.tryParse('$tol') ?? 0.0),
      lockRequiresPin: readBool(j, 'lockRequiresPin', true),
    );
  }
}

// --- expenses ---------------------------------------------------------------

abstract final class PaidFrom {
  static const cashDrawer = 'CASH_DRAWER';
  static const pettyCash = 'PETTY_CASH';
  static const bank = 'BANK';
  static const all = [cashDrawer, pettyCash, bank];
}

class AccExpense {
  const AccExpense({
    required this.id,
    required this.date,
    required this.category,
    required this.paidTo,
    required this.amount,
    this.gstAmount = '0.00',
    required this.paidFrom,
    this.reference,
    this.receiptUrl,
    this.notes,
  });

  final String id;
  final String date;
  final String category;
  final String paidTo;

  /// Total including GST.
  final String amount;
  final String gstAmount;
  final String paidFrom;
  final String? reference;
  final String? receiptUrl;
  final String? notes;

  bool get hasReceipt => receiptUrl != null && receiptUrl!.isNotEmpty;

  factory AccExpense.fromJson(Map<String, dynamic> j) => AccExpense(
        id: readString(j, 'id'),
        date: wireDate(j['date']),
        category: readString(j, 'category'),
        paidTo: readString(j, 'paidTo'),
        amount: readMoney(j, 'amount'),
        gstAmount: readMoney(j, 'gstAmount'),
        paidFrom: readString(j, 'paidFrom'),
        reference: readStringOrNull(j, 'reference'),
        receiptUrl: readStringOrNull(j, 'receiptUrl'),
        notes: readStringOrNull(j, 'notes'),
      );
}

/// Create and edit body.
class ExpenseInput {
  const ExpenseInput({
    required this.date,
    required this.category,
    required this.paidTo,
    required this.amount,
    this.gstAmount = '0.00',
    required this.paidFrom,
    this.reference,
    this.receiptUrl,
    this.notes,
  });

  final String date;
  final String category;
  final String paidTo;
  final String amount;
  final String gstAmount;
  final String paidFrom;
  final String? reference;
  final String? receiptUrl;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'date': date,
        'category': category,
        'paidTo': paidTo,
        'amount': amount,
        'gstAmount': gstAmount,
        'paidFrom': paidFrom,
        if (reference != null && reference!.isNotEmpty) 'reference': reference,
        if (receiptUrl != null && receiptUrl!.isNotEmpty) 'receiptUrl': receiptUrl,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
      };
}

/// Keys the expenses provider (value equality).
class ExpenseQuery {
  const ExpenseQuery({required this.from, required this.to, this.category = ''});

  final String from;
  final String to;
  final String category;

  Map<String, dynamic> toQuery() => {
        'from': from,
        'to': to,
        if (category.isNotEmpty) 'category': category,
      };

  @override
  bool operator ==(Object other) =>
      other is ExpenseQuery && other.from == from && other.to == to && other.category == category;

  @override
  int get hashCode => Object.hash(from, to, category);
}

class ExpensePage {
  const ExpensePage({this.data = const [], this.totalsByCategory = const {}});

  final List<AccExpense> data;
  final Map<String, String> totalsByCategory;

  factory ExpensePage.fromJson(Map<String, dynamic> j) {
    final totals = asMap(j['totalsByCategory']);
    return ExpensePage(
      data: [for (final e in asMaps(j['data'])) AccExpense.fromJson(e)],
      totalsByCategory: {for (final e in totals.entries) e.key: moneyText(e.value)},
    );
  }
}

// --- payables ---------------------------------------------------------------

abstract final class BillStatuses {
  static const open = 'OPEN';
  static const partlyPaid = 'PARTLY_PAID';
  static const paid = 'PAID';
  static const cancelled = 'CANCELLED';
}

class BillAgeing {
  const BillAgeing({
    this.current = '0.00',
    this.d1to30 = '0.00',
    this.d31to60 = '0.00',
    this.d61to90 = '0.00',
    this.d90plus = '0.00',
  });

  final String current;
  final String d1to30;
  final String d31to60;
  final String d61to90;
  final String d90plus;

  double get total =>
      moneyNum(current) + moneyNum(d1to30) + moneyNum(d31to60) + moneyNum(d61to90) + moneyNum(d90plus);

  factory BillAgeing.fromJson(Object? raw) {
    final j = asMap(raw);
    return BillAgeing(
      current: readMoney(j, 'current'),
      d1to30: readMoney(j, 'd1_30'),
      d31to60: readMoney(j, 'd31_60'),
      d61to90: readMoney(j, 'd61_90'),
      d90plus: readMoney(j, 'd90p'),
    );
  }
}

/// `BillView` (PLAN 2.6).
class AccBill {
  const AccBill({
    required this.id,
    required this.number,
    required this.vendorId,
    required this.vendorName,
    this.grnId,
    this.grnNumber,
    this.vendorInvoiceNo,
    required this.billDate,
    required this.dueDate,
    required this.taxableValue,
    this.gstAmount = '0.00',
    required this.total,
    this.debitNotes = '0.00',
    this.paid = '0.00',
    required this.status,
    this.notes,
  });

  final String id;
  final String number;
  final String vendorId;
  final String vendorName;
  final String? grnId;
  final String? grnNumber;
  final String? vendorInvoiceNo;
  final String billDate;
  final String dueDate;
  final String taxableValue;
  final String gstAmount;
  final String total;
  final String debitNotes;
  final String paid;
  final String status;
  final String? notes;

  /// What is still owed: total less debit notes less payments.
  double get outstanding {
    final v = moneyNum(total) - moneyNum(debitNotes) - moneyNum(paid);
    return v < 0 ? 0 : ((v * 100).round() / 100);
  }

  bool get isSettled => status == BillStatuses.paid || status == BillStatuses.cancelled;

  factory AccBill.fromJson(Map<String, dynamic> j) {
    final vendor = asMap(j['vendor']);
    final dn = j['debitNotes'];
    return AccBill(
      id: readString(j, 'id'),
      number: readString(j, 'number'),
      vendorId: readString(j, 'vendorId', readString(vendor, 'id')),
      vendorName: readString(j, 'vendorName', readString(vendor, 'name')),
      grnId: readStringOrNull(j, 'grnId'),
      grnNumber: readStringOrNull(j, 'grnNumber'),
      vendorInvoiceNo: readStringOrNull(j, 'vendorInvoiceNo'),
      billDate: wireDate(j['billDate']),
      dueDate: wireDate(j['dueDate']),
      taxableValue: readMoney(j, 'taxableValue'),
      gstAmount: readMoney(j, 'gstAmount'),
      total: readMoney(j, 'total'),
      // On the detail response `debitNotes` may be the list; the sum is then in `debitNotesTotal`.
      debitNotes: dn is List ? readMoney(j, 'debitNotesTotal') : moneyText(dn),
      paid: readMoney(j, 'paid'),
      status: readString(j, 'status', BillStatuses.open),
      notes: readStringOrNull(j, 'notes'),
    );
  }
}

class BillList {
  const BillList({this.data = const [], this.ageing = const BillAgeing()});

  final List<AccBill> data;
  final BillAgeing ageing;

  factory BillList.fromJson(Map<String, dynamic> j) => BillList(
        data: [for (final b in asMaps(j['data'])) AccBill.fromJson(b)],
        ageing: BillAgeing.fromJson(j['ageing']),
      );
}

class BillAllocationRow {
  const BillAllocationRow({
    required this.date,
    required this.amount,
    this.number,
    this.mode,
    this.reference,
  });

  final String date;
  final String amount;
  final String? number;
  final String? mode;
  final String? reference;

  factory BillAllocationRow.fromJson(Map<String, dynamic> j) {
    final p = asMap(j['payment']);
    return BillAllocationRow(
      date: wireDate(j['date'] ?? p['date']),
      amount: readMoney(j, 'amount'),
      number: readStringOrNull(j, 'paymentNumber') ?? readStringOrNull(p, 'number'),
      mode: readStringOrNull(j, 'mode') ?? readStringOrNull(p, 'mode'),
      reference: readStringOrNull(j, 'reference') ?? readStringOrNull(p, 'reference'),
    );
  }
}

class DebitNoteRow {
  const DebitNoteRow({required this.date, required this.amount, this.number, this.reason});

  final String date;
  final String amount;
  final String? number;
  final String? reason;

  factory DebitNoteRow.fromJson(Map<String, dynamic> j) => DebitNoteRow(
        date: wireDate(j['date'] ?? j['createdAt']),
        amount: readMoney(j, 'amount', readMoney(j, 'value')),
        number: readStringOrNull(j, 'number'),
        reason: readStringOrNull(j, 'reason'),
      );
}

/// `GET /accounting/bills/:id`.
class BillDetail {
  const BillDetail({
    required this.bill,
    this.allocations = const [],
    this.debitNotes = const [],
  });

  final AccBill bill;
  final List<BillAllocationRow> allocations;
  final List<DebitNoteRow> debitNotes;

  factory BillDetail.fromJson(Map<String, dynamic> j) {
    final dn = j['debitNotes'];
    final noteRows = dn is List ? dn : (j['debitNoteList'] as List? ?? const []);
    return BillDetail(
      bill: AccBill.fromJson(j),
      allocations: [for (final a in asMaps(j['allocations'])) BillAllocationRow.fromJson(a)],
      debitNotes: [for (final d in noteRows) DebitNoteRow.fromJson(asMap(d))],
    );
  }
}

/// `PATCH /accounting/bills/:id`; only set fields are sent.
class BillEdit {
  const BillEdit({
    this.vendorInvoiceNo,
    this.billDate,
    this.dueDate,
    this.taxableValue,
    this.gstAmount,
    this.notes,
  });

  final String? vendorInvoiceNo;
  final String? billDate;
  final String? dueDate;
  final String? taxableValue;
  final String? gstAmount;
  final String? notes;

  Map<String, dynamic> toJson() => {
        if (vendorInvoiceNo != null) 'vendorInvoiceNo': vendorInvoiceNo,
        if (billDate != null) 'billDate': billDate,
        if (dueDate != null) 'dueDate': dueDate,
        if (taxableValue != null) 'taxableValue': taxableValue,
        if (gstAmount != null) 'gstAmount': gstAmount,
        if (notes != null) 'notes': notes,
      };
}

/// Where a vendor payment comes from and how it was made (PLAN 2.1 `VendorPayment`).
abstract final class PayableSources {
  static const bank = 'BANK';
  static const cash = 'CASH';
  static const pettyCash = 'PETTY_CASH';
  static const all = [bank, cash, pettyCash];
}

abstract final class PayableModes {
  static const neft = 'NEFT';
  static const upi = 'UPI';
  static const cheque = 'CHEQUE';
  static const cash = 'CASH';
  static const all = [neft, upi, cheque, cash];
}

class BillAllocation {
  const BillAllocation({required this.billId, required this.amount});

  final String billId;
  final String amount;

  Map<String, dynamic> toJson() => {'billId': billId, 'amount': amount};
}

/// Body of `POST /accounting/vendor-payments`.
class VendorPaymentInput {
  const VendorPaymentInput({
    required this.vendorId,
    required this.date,
    required this.amount,
    required this.paidFrom,
    required this.mode,
    this.reference,
    this.allocations = const [],
  });

  final String vendorId;
  final String date;
  final String amount;
  final String paidFrom;
  final String mode;
  final String? reference;
  final List<BillAllocation> allocations;

  Map<String, dynamic> toJson() => {
        'vendorId': vendorId,
        'date': date,
        'amount': amount,
        'paidFrom': paidFrom,
        'mode': mode,
        if (reference != null && reference!.isNotEmpty) 'reference': reference,
        if (allocations.isNotEmpty) 'allocations': [for (final a in allocations) a.toJson()],
      };
}

class VendorPaymentResult {
  const VendorPaymentResult({this.id = '', this.number = '', this.amount = '0.00'});

  final String id;
  final String number;
  final String amount;

  factory VendorPaymentResult.fromJson(Map<String, dynamic> j) => VendorPaymentResult(
        id: readString(j, 'id'),
        number: readString(j, 'number'),
        amount: readMoney(j, 'amount'),
      );
}

// --- receivables -------------------------------------------------------------

/// One row of `GET /accounting/house-accounts`.
class HouseAccount {
  const HouseAccount({
    required this.customerId,
    required this.name,
    this.enabled = true,
    this.creditLimit,
    this.balance = '0.00',
    this.oldestUnpaid,
    this.ageing = const BillAgeing(),
  });

  final String customerId;
  final String name;
  final bool enabled;

  /// Null means no limit has been set.
  final String? creditLimit;
  final String balance;

  /// Date of the oldest unpaid charge, if any.
  final String? oldestUnpaid;
  final BillAgeing ageing;

  double get balanceValue => moneyNum(balance);
  double? get limitValue => creditLimit == null ? null : moneyNum(creditLimit);

  /// Credit left under the limit. Null when there is no limit.
  double? get headroom => limitValue == null ? null : limitValue! - balanceValue;

  bool get overLimit => headroom != null && headroom! < 0;

  factory HouseAccount.fromJson(Map<String, dynamic> j) {
    final c = asMap(j['customer']);
    return HouseAccount(
      customerId: readString(j, 'customerId', readString(c, 'id', readString(j, 'id'))),
      name: readString(j, 'name', readString(j, 'customerName', readString(c, 'name'))),
      enabled: readBool(j, 'enabled', readBool(j, 'houseAccountEnabled', true)),
      creditLimit: readMoneyOrNull(j, 'creditLimit'),
      balance: readMoney(j, 'balance', readMoney(j, 'houseBalance')),
      oldestUnpaid: j['oldestUnpaid'] == null ? null : wireDate(j['oldestUnpaid']),
      ageing: BillAgeing.fromJson(j['ageing']),
    );
  }
}

abstract final class HouseEntryKinds {
  static const charge = 'CHARGE';
  static const settlement = 'SETTLEMENT';
  static const adjustment = 'ADJUSTMENT';
}

class HouseEntry {
  const HouseEntry({
    required this.date,
    required this.kind,
    required this.amount,
    this.balance = '0.00',
    this.reference,
    this.mode,
  });

  final String date;
  final String kind;

  /// Positive for a charge, negative for a settlement.
  final String amount;

  /// Running balance after this row.
  final String balance;
  final String? reference;
  final String? mode;

  factory HouseEntry.fromJson(Map<String, dynamic> j) => HouseEntry(
        date: wireDate(j['date']),
        kind: readString(j, 'kind'),
        amount: readMoney(j, 'amount'),
        balance: readMoney(j, 'balance', readMoney(j, 'runningBalance')),
        reference: readStringOrNull(j, 'reference'),
        mode: readStringOrNull(j, 'mode'),
      );
}

class HouseStatement {
  const HouseStatement({
    required this.customerId,
    this.name = '',
    this.entries = const [],
    this.closingBalance = '0.00',
  });

  final String customerId;
  final String name;
  final List<HouseEntry> entries;
  final String closingBalance;

  factory HouseStatement.fromJson(Map<String, dynamic> j) {
    final entries = [for (final e in asMaps(j['entries'] ?? j['data'])) HouseEntry.fromJson(e)];
    final c = asMap(j['customer']);
    return HouseStatement(
      customerId: readString(j, 'customerId', readString(c, 'id')),
      name: readString(j, 'name', readString(c, 'name')),
      entries: entries,
      closingBalance: readMoney(
        j,
        'closingBalance',
        readMoney(j, 'balance', entries.isEmpty ? '0.00' : entries.last.balance),
      ),
    );
  }
}

abstract final class SettlementModes {
  static const cash = 'CASH';
  static const bank = 'BANK';
  static const upi = 'UPI';
  static const card = 'CARD';
  static const all = [bank, cash, upi, card];
}

class SettlementInput {
  const SettlementInput({required this.date, required this.amount, required this.mode, this.reference});

  final String date;
  final String amount;
  final String mode;
  final String? reference;

  Map<String, dynamic> toJson() => {
        'date': date,
        'amount': amount,
        'mode': mode,
        if (reference != null && reference!.isNotEmpty) 'reference': reference,
      };
}

/// What the Pay screen needs to know about the order customer's house account.
class HouseAccountInfo {
  const HouseAccountInfo({required this.customerId, this.enabled = false, this.creditLimit, this.balance = '0.00'});

  final String customerId;
  final bool enabled;
  final String? creditLimit;
  final String balance;

  double get balanceValue => moneyNum(balance);
  double? get limitValue => creditLimit == null ? null : moneyNum(creditLimit);

  /// Room left under the limit; null without a limit.
  double? get headroom => limitValue == null ? null : limitValue! - balanceValue;

  factory HouseAccountInfo.fromAccount(HouseAccount a) => HouseAccountInfo(
        customerId: a.customerId,
        enabled: a.enabled,
        creditLimit: a.creditLimit,
        balance: a.balance,
      );
}

// --- cash movements -----------------------------------------------------------

abstract final class CashMovementTypes {
  static const paidIn = 'PAID_IN';
  static const paidOut = 'PAID_OUT';
}

/// Body of `POST /accounting/cash-movements`.
class CashMovementInput {
  const CashMovementInput({
    required this.type,
    required this.amount,
    required this.reason,
    this.counterKey,
    this.refType,
    this.refId,
  });

  final String type;
  final String amount;
  final String reason;
  final String? counterKey;
  final String? refType;
  final String? refId;

  Map<String, dynamic> toJson() => {
        'type': type,
        'amount': amount,
        'reason': reason,
        if (counterKey != null) 'counterKey': counterKey,
        if (refType != null) 'refType': refType,
        if (refId != null) 'refId': refId,
      };
}
