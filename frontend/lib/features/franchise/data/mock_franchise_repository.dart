import 'dart:convert';

import '../../../core/auth/api_error.dart';
import '../../supply/data/mock_supply_repository.dart' show mockPolId;
import 'franchise_models.dart';
import 'franchise_repository.dart';

/// In-memory Franchise backend with the exit test's figures: Pollachi (6 %
/// royalty, 2 % marketing, 18 % GST intra-state), November net sales of
/// INR 12,40,000, and the supply invoice SUP-0001 of INR 4,158. It enforces
/// the server's rules: Issue is refused with `DAYS_NOT_CLOSED` while days are
/// unlocked, a receipt cannot exceed what is due.
class MockFranchiseRepository implements FranchiseRepository {
  MockFranchiseRepository({
    this.outletName = 'Pollachi',
    List<String>? unlockedDays,
    DateTime? now,
  })  : unlockedDays = List.of(unlockedDays ?? const ['2026-11-28', '2026-11-29']),
        _now = now ?? DateTime(2026, 12, 2, 12);

  /// The instance of `--dart-define=SUPPLY_MOCK=true`.
  static final MockFranchiseRepository shared = MockFranchiseRepository();

  final String outletName;

  /// Days of the month the preview lists as not locked. Clear it (or call
  /// [lockAllDays]) to let Issue through.
  final List<String> unlockedDays;
  final DateTime _now;

  final _statements = <FrStatement>[];
  final _receipts = <FrReceipt>[];
  var _seq = 0;
  var _receiptSeq = 0;

  /// The supply invoice already billed to the outlet.
  static const supplyNumber = 'SUP-0001';
  static const supplyTotal = '4158.00';
  num _supplyPaid = 0;

  void lockAllDays() => unlockedDays.clear();

  List<FrStatement> get all => List.unmodifiable(_statements);

  String get _today =>
      '${_now.year.toString().padLeft(4, '0')}-${_now.month.toString().padLeft(2, '0')}-${_now.day.toString().padLeft(2, '0')}';

  ApiError _err(String code, String message, {int status = 409, Map<String, dynamic>? details}) =>
      ApiError(status: status, code: code, message: message, details: details);

  static String _money(num v) => (((v * 100).round()) / 100).toStringAsFixed(2);

  /// Net sales 12,40,000; royalty 6 %, marketing 2 %, GST 18 % split in two.
  ({String royalty, String marketing, String cgst, String sgst, String total}) _figures() {
    const net = 1240000;
    const royalty = net * 6 / 100;
    const marketing = net * 2 / 100;
    const base = royalty + marketing;
    const gst = base * 18 / 100;
    return (
      royalty: _money(royalty),
      marketing: _money(marketing),
      cgst: _money(gst / 2),
      sgst: _money(gst / 2),
      total: _money(base + gst),
    );
  }

  static (String, String) _period(String month) {
    final y = int.parse(month.substring(0, 4));
    final m = int.parse(month.substring(5, 7));
    final last = DateTime(y, m + 1, 0).day;
    return ('$month-01', '$month-${last.toString().padLeft(2, '0')}');
  }

  @override
  Future<FrPreview> preview({required String outletId, required String month}) async {
    final f = _figures();
    final p = _period(month);
    return FrPreview(
      outletId: outletId,
      month: month,
      periodStart: p.$1,
      periodEnd: p.$2,
      netSales: '1240000.00',
      royaltyPercent: '6.00',
      royaltyAmount: f.royalty,
      marketingPercent: '2.00',
      marketingAmount: f.marketing,
      gstPercent: '18.00',
      cgst: f.cgst,
      sgst: f.sgst,
      igst: '0.00',
      total: f.total,
      unlockedDays: List.of(unlockedDays),
      supplyInvoices: [
        FrSupplyInvoice(
          indentId: 'ind-supply',
          number: supplyNumber,
          date: '2026-11-12',
          total: supplyTotal,
          paid: _money(_supplyPaid),
        ),
      ],
    );
  }

  @override
  Future<FrStatement> create({required String outletId, required String month}) async {
    if (_statements.any((s) => s.outletId == outletId && s.month == month && s.status != FrStatus.voided)) {
      throw _err('STATEMENT_EXISTS', 'A statement for this month exists.');
    }
    final f = _figures();
    final p = _period(month);
    _seq += 1;
    final st = FrStatement(
      id: 'frs-$_seq',
      outletId: outletId,
      outletName: outletName,
      number: 'FRS-${_seq.toString().padLeft(4, '0')}',
      month: month,
      periodStart: p.$1,
      periodEnd: p.$2,
      netSales: '1240000.00',
      royaltyPercent: '6.00',
      royaltyAmount: f.royalty,
      marketingPercent: '2.00',
      marketingAmount: f.marketing,
      gstPercent: '18.00',
      cgst: f.cgst,
      sgst: f.sgst,
      igst: '0.00',
      total: f.total,
      amountPaid: '0.00',
      status: FrStatus.draft,
    );
    _statements.add(st);
    return st;
  }

  int _index(String id) {
    final i = _statements.indexWhere((s) => s.id == id);
    if (i < 0) throw _err('NOT_FOUND', 'Statement not found.', status: 404);
    return i;
  }

  FrStatement _withReceipts(FrStatement s) =>
      s.copyWith(receipts: [for (final r in _receipts) if (r.statementId == s.id) r]);

  @override
  Future<List<FrStatement>> statements({String? outletId, String? status}) async => [
        for (final s in _statements.reversed)
          if ((outletId == null || outletId.isEmpty || s.outletId == outletId) &&
              (status == null || status.isEmpty || s.status == status))
            s,
      ];

  @override
  Future<FrStatement> statement(String id) async => _withReceipts(_statements[_index(id)]);

  @override
  Future<FrStatement> issue(String id) async {
    final i = _index(id);
    final s = _statements[i];
    if (s.status != FrStatus.draft) throw _err('INVALID_STATUS', 'Only a draft can be issued.');
    if (unlockedDays.isNotEmpty) {
      throw _err(
        'DAYS_NOT_CLOSED',
        'Some days are not closed.',
        details: {'dates': List.of(unlockedDays)},
      );
    }
    _statements[i] = s.copyWith(status: FrStatus.issued, issuedAt: _now.toIso8601String());
    return _withReceipts(_statements[i]);
  }

  @override
  Future<FrStatement> voidStatement(String id) async {
    final i = _index(id);
    final s = _statements[i];
    if (s.status != FrStatus.issued || s.paidNum > 0) {
      throw _err('INVALID_STATUS', 'Only an issued statement with no receipts can be voided.');
    }
    _statements[i] = s.copyWith(status: FrStatus.voided);
    return _statements[i];
  }

  @override
  Future<void> recordReceipt(FrReceiptInput input) async {
    final amount = num.tryParse(input.amount) ?? 0;
    if (amount <= 0) throw _err('AMOUNT_INVALID', 'Enter an amount.', status: 400);
    if (input.statementId != null) {
      final i = _index(input.statementId!);
      final s = _statements[i];
      if (s.status != FrStatus.issued) throw _err('INVALID_STATUS', 'Only an issued statement takes receipts.');
      if (amount > s.dueNum + 0.0001) throw _err('AMOUNT_OVER_DUE', 'More than is due.', status: 400);
      final paid = s.paidNum + amount;
      _statements[i] = s.copyWith(
        amountPaid: _money(paid),
        status: paid + 0.0001 >= s.totalNum ? FrStatus.paid : FrStatus.issued,
      );
    } else if (input.indentId != null) {
      _supplyPaid += amount;
    }
    _receiptSeq += 1;
    _receipts.add(FrReceipt(
      id: 'rcp-$_receiptSeq',
      date: input.date,
      amount: _money(amount),
      method: input.method,
      reference: input.reference,
      statementId: input.statementId,
      indentId: input.indentId,
    ));
  }

  @override
  Future<FrAccount> account(String outletId) async {
    final raw = <({String date, String kind, String number, num debit, num credit})>[
      (date: '2026-11-12', kind: FrKind.supply, number: supplyNumber, debit: 4158, credit: 0),
      for (final s in _statements)
        if (s.outletId == outletId && (s.status == FrStatus.issued || s.status == FrStatus.paid))
          (
            date: (s.issuedAt ?? _today).substring(0, 10),
            kind: FrKind.statement,
            number: s.number,
            debit: s.totalNum,
            credit: 0,
          ),
      for (final r in _receipts)
        (date: r.date, kind: FrKind.receipt, number: 'RCP-${r.id.replaceFirst('rcp-', '').padLeft(4, '0')}', debit: 0, credit: num.parse(r.amount)),
    ]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        const rank = {FrKind.supply: 0, FrKind.statement: 1, FrKind.receipt: 2};
        return (rank[a.kind] ?? 0).compareTo(rank[b.kind] ?? 0);
      });
    num balance = 0;
    final rows = <FrAccountRow>[];
    for (final r in raw) {
      balance += r.debit - r.credit;
      rows.add(FrAccountRow(
        date: r.date,
        kind: r.kind,
        number: r.number,
        debit: _money(r.debit),
        credit: _money(r.credit),
        balance: _money(balance),
      ));
    }
    return FrAccount(rows: rows, balance: _money(balance));
  }

  @override
  Future<FrFile> pdf(String id) async {
    final s = _statements[_index(id)];
    return FrFile(
      bytes: utf8.encode('%PDF-1.4 ${s.number}'),
      filename: '${s.number}.pdf',
      mimeType: 'application/pdf',
    );
  }
}

/// The franchise outlet id the mock bills (Pollachi).
const mockFranchiseOutletId = mockPolId;
