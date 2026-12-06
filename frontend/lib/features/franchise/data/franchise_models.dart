/// Models of the Franchise screen (PLAN 2.6): royalty statements, receipts
/// and the statement of account. Money arrives as strings and stays strings;
/// the `...Num` getters are for display and previews only.
library;

import '../../inventory/data/json_read.dart';

abstract final class FrStatus {
  static const draft = 'DRAFT';
  static const issued = 'ISSUED';
  static const paid = 'PAID';
  static const voided = 'VOID';
}

abstract final class FrMethod {
  static const bank = 'BANK';
  static const cash = 'CASH';
  static const upi = 'UPI';
  static const all = [bank, cash, upi];
}

/// Row kinds of the statement of account.
abstract final class FrKind {
  static const supply = 'SUPPLY';
  static const statement = 'STATEMENT';
  static const receipt = 'RECEIPT';
}

class FrReceipt {
  const FrReceipt({
    required this.id,
    required this.date,
    required this.amount,
    required this.method,
    this.reference,
    this.statementId,
    this.indentId,
  });

  final String id;
  final String date;
  final String amount;
  final String method;
  final String? reference;
  final String? statementId;
  final String? indentId;

  factory FrReceipt.fromJson(Map<String, dynamic> j) => FrReceipt(
        id: jsonStr(j, 'id'),
        date: jsonStr(j, 'date').length >= 10 ? jsonStr(j, 'date').substring(0, 10) : jsonStr(j, 'date'),
        amount: jsonDecimal(j, 'amount', '0.00'),
        method: jsonStr(j, 'method', FrMethod.bank),
        reference: jsonStrOrNull(j, 'reference'),
        statementId: jsonStrOrNull(j, 'statementId'),
        indentId: jsonStrOrNull(j, 'indentId'),
      );
}

/// A royalty statement. The list sends it without [receipts].
class FrStatement {
  const FrStatement({
    required this.id,
    required this.outletId,
    required this.outletName,
    required this.number,
    required this.month,
    required this.periodStart,
    required this.periodEnd,
    required this.netSales,
    required this.royaltyPercent,
    required this.royaltyAmount,
    required this.marketingPercent,
    required this.marketingAmount,
    required this.gstPercent,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.total,
    required this.amountPaid,
    required this.status,
    this.issuedAt,
    this.receipts = const [],
  });

  final String id;
  final String outletId;
  final String outletName;
  final String number;

  /// `YYYY-MM`.
  final String month;
  final String periodStart;
  final String periodEnd;
  final String netSales;
  final String royaltyPercent;
  final String royaltyAmount;
  final String marketingPercent;
  final String marketingAmount;
  final String gstPercent;
  final String cgst;
  final String sgst;
  final String igst;
  final String total;
  final String amountPaid;
  final String status;
  final String? issuedAt;
  final List<FrReceipt> receipts;

  num get totalNum => decimalValue(total);
  num get paidNum => decimalValue(amountPaid);

  /// What is still owed, never below zero.
  num get dueNum {
    final d = totalNum - paidNum;
    return d < 0 ? 0 : d;
  }

  FrStatement copyWith({String? status, String? amountPaid, String? issuedAt, List<FrReceipt>? receipts}) =>
      FrStatement(
        id: id,
        outletId: outletId,
        outletName: outletName,
        number: number,
        month: month,
        periodStart: periodStart,
        periodEnd: periodEnd,
        netSales: netSales,
        royaltyPercent: royaltyPercent,
        royaltyAmount: royaltyAmount,
        marketingPercent: marketingPercent,
        marketingAmount: marketingAmount,
        gstPercent: gstPercent,
        cgst: cgst,
        sgst: sgst,
        igst: igst,
        total: total,
        amountPaid: amountPaid ?? this.amountPaid,
        status: status ?? this.status,
        issuedAt: issuedAt ?? this.issuedAt,
        receipts: receipts ?? this.receipts,
      );

  factory FrStatement.fromJson(Map<String, dynamic> j) => FrStatement(
        id: jsonStr(j, 'id'),
        outletId: jsonStr(j, 'outletId'),
        outletName: jsonStr(j, 'outletName'),
        number: jsonStr(j, 'number'),
        month: jsonStr(j, 'month'),
        periodStart: jsonStr(j, 'periodStart'),
        periodEnd: jsonStr(j, 'periodEnd'),
        netSales: jsonDecimal(j, 'netSales', '0.00'),
        royaltyPercent: jsonDecimal(j, 'royaltyPercent', '0.00'),
        royaltyAmount: jsonDecimal(j, 'royaltyAmount', '0.00'),
        marketingPercent: jsonDecimal(j, 'marketingPercent', '0.00'),
        marketingAmount: jsonDecimal(j, 'marketingAmount', '0.00'),
        gstPercent: jsonDecimal(j, 'gstPercent', '0.00'),
        cgst: jsonDecimal(j, 'cgst', '0.00'),
        sgst: jsonDecimal(j, 'sgst', '0.00'),
        igst: jsonDecimal(j, 'igst', '0.00'),
        total: jsonDecimal(j, 'total', '0.00'),
        amountPaid: jsonDecimal(j, 'amountPaid', '0.00'),
        status: jsonStr(j, 'status', FrStatus.draft),
        issuedAt: jsonStrOrNull(j, 'issuedAt'),
        receipts: [for (final r in jsonMaps(j['receipts'])) FrReceipt.fromJson(r)],
      );
}

class FrSupplyInvoice {
  const FrSupplyInvoice({
    required this.indentId,
    required this.number,
    required this.date,
    required this.total,
    required this.paid,
  });

  final String indentId;
  final String number;
  final String date;
  final String total;
  final String paid;

  num get dueNum {
    final d = decimalValue(total) - decimalValue(paid);
    return d < 0 ? 0 : d;
  }

  factory FrSupplyInvoice.fromJson(Map<String, dynamic> j) => FrSupplyInvoice(
        indentId: jsonStr(j, 'indentId'),
        number: jsonStr(j, 'number'),
        date: jsonStr(j, 'date'),
        total: jsonDecimal(j, 'total', '0.00'),
        paid: jsonDecimal(j, 'paid', '0.00'),
      );
}

/// `POST /franchise/statements/preview`.
class FrPreview {
  const FrPreview({
    required this.outletId,
    required this.month,
    required this.periodStart,
    required this.periodEnd,
    required this.netSales,
    required this.royaltyPercent,
    required this.royaltyAmount,
    required this.marketingPercent,
    required this.marketingAmount,
    required this.gstPercent,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.total,
    required this.unlockedDays,
    required this.supplyInvoices,
  });

  final String outletId;
  final String month;
  final String periodStart;
  final String periodEnd;
  final String netSales;
  final String royaltyPercent;
  final String royaltyAmount;
  final String marketingPercent;
  final String marketingAmount;
  final String gstPercent;
  final String cgst;
  final String sgst;
  final String igst;
  final String total;

  /// `YYYY-MM-DD` days of the month that are not locked yet.
  final List<String> unlockedDays;
  final List<FrSupplyInvoice> supplyInvoices;

  /// Royalty plus marketing fee, before GST.
  num get baseNum => decimalValue(royaltyAmount) + decimalValue(marketingAmount);

  factory FrPreview.fromJson(Map<String, dynamic> j) => FrPreview(
        outletId: jsonStr(j, 'outletId'),
        month: jsonStr(j, 'month'),
        periodStart: jsonStr(j, 'periodStart'),
        periodEnd: jsonStr(j, 'periodEnd'),
        netSales: jsonDecimal(j, 'netSales', '0.00'),
        royaltyPercent: jsonDecimal(j, 'royaltyPercent', '0.00'),
        royaltyAmount: jsonDecimal(j, 'royaltyAmount', '0.00'),
        marketingPercent: jsonDecimal(j, 'marketingPercent', '0.00'),
        marketingAmount: jsonDecimal(j, 'marketingAmount', '0.00'),
        gstPercent: jsonDecimal(j, 'gstPercent', '0.00'),
        cgst: jsonDecimal(j, 'cgst', '0.00'),
        sgst: jsonDecimal(j, 'sgst', '0.00'),
        igst: jsonDecimal(j, 'igst', '0.00'),
        total: jsonDecimal(j, 'total', '0.00'),
        unlockedDays: jsonStrings(j['unlockedDays']),
        supplyInvoices: [for (final s in jsonMaps(j['supplyInvoices'])) FrSupplyInvoice.fromJson(s)],
      );
}

class FrAccountRow {
  const FrAccountRow({
    required this.date,
    required this.kind,
    required this.number,
    required this.debit,
    required this.credit,
    required this.balance,
  });

  final String date;
  final String kind;
  final String number;
  final String debit;
  final String credit;
  final String balance;

  factory FrAccountRow.fromJson(Map<String, dynamic> j) => FrAccountRow(
        date: jsonStr(j, 'date').length >= 10 ? jsonStr(j, 'date').substring(0, 10) : jsonStr(j, 'date'),
        kind: jsonStr(j, 'kind', FrKind.statement),
        number: jsonStr(j, 'number'),
        debit: jsonDecimal(j, 'debit', '0.00'),
        credit: jsonDecimal(j, 'credit', '0.00'),
        balance: jsonDecimal(j, 'balance', '0.00'),
      );
}

/// An unpaid statement or supply invoice (`openItems` of the account).
class FrOpenItem {
  const FrOpenItem({
    required this.id,
    required this.kind,
    required this.number,
    required this.date,
    required this.total,
    required this.paid,
    required this.due,
  });

  /// Statement id, or the indent id for a supply invoice.
  final String id;
  final String kind;
  final String number;
  final String date;
  final String total;
  final String paid;
  final String due;

  factory FrOpenItem.fromJson(Map<String, dynamic> j) => FrOpenItem(
        id: jsonStr(j, 'id'),
        kind: jsonStr(j, 'kind', FrKind.statement),
        number: jsonStr(j, 'number'),
        date: jsonStr(j, 'date').length >= 10 ? jsonStr(j, 'date').substring(0, 10) : jsonStr(j, 'date'),
        total: jsonDecimal(j, 'total', '0.00'),
        paid: jsonDecimal(j, 'paid', '0.00'),
        due: jsonDecimal(j, 'due', '0.00'),
      );
}

class FrAccount {
  const FrAccount({required this.rows, required this.balance, this.openItems = const []});

  final List<FrAccountRow> rows;
  final String balance;
  final List<FrOpenItem> openItems;

  factory FrAccount.fromJson(Map<String, dynamic> j) => FrAccount(
        rows: [for (final r in jsonMaps(j['rows'])) FrAccountRow.fromJson(r)],
        balance: jsonDecimal(j, 'balance', '0.00'),
        openItems: [for (final o in jsonMaps(j['openItems'])) FrOpenItem.fromJson(o)],
      );
}

/// A downloaded file (the statement PDF).
class FrFile {
  const FrFile({required this.bytes, required this.filename, required this.mimeType});

  final List<int> bytes;
  final String filename;
  final String mimeType;
}

class FrReceiptInput {
  const FrReceiptInput({
    required this.outletId,
    this.statementId,
    this.indentId,
    required this.date,
    required this.amount,
    required this.method,
    this.reference,
  });

  final String outletId;
  final String? statementId;
  final String? indentId;
  final String date;
  final String amount;
  final String method;
  final String? reference;

  Map<String, dynamic> toJson() => {
        'outletId': outletId,
        if (statementId != null) 'statementId': statementId,
        if (indentId != null) 'indentId': indentId,
        'date': date,
        'amount': amount,
        'method': method,
        if (reference != null) 'reference': reference,
      };
}
