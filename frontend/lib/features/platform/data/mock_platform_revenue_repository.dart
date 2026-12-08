import 'dart:convert';

import '../../../core/auth/api_error.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';

/// In-memory revenue and invoices for `PLATFORM_MOCK=true` and the tests (`PlatformRevenue.dc.html`).
class MockPlatformRevenueRepository implements PlatformRevenueRepository {
  MockPlatformRevenueRepository({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// Calls made, for tests: `payment:inv-2:UPI:UTR123`.
  final List<String> log = [];

  final List<PlatformInvoice> _invoices = [
    PlatformInvoice(
      id: 'inv-1',
      tenantId: 'ten-2',
      tenantName: 'Hop House',
      number: 'SAAS/2026-27/0001',
      total: 4190.6,
      status: InvoiceStatuses.paid,
      dueAt: DateTime(2026, 11, 17),
      paidAt: DateTime(2026, 11, 15),
    ),
    PlatformInvoice(
      id: 'inv-2',
      tenantId: 'ten-3',
      tenantName: 'Urban Tap',
      number: 'SAAS/2026-27/0002',
      total: 3538.82,
      status: InvoiceStatuses.overdue,
      dueAt: DateTime(2026, 12, 5),
    ),
    PlatformInvoice(
      id: 'inv-3',
      tenantId: 'ten-1',
      tenantName: 'Your Venue',
      number: 'SAAS/2026-27/0003',
      total: 7078.82,
      status: InvoiceStatuses.issued,
      dueAt: DateTime(2026, 12, 15),
    ),
  ];

  @override
  Future<RevenueMetrics> revenue({int months = 12}) async {
    final now = _clock();
    // Twelve months ending this month, rising like the design's bars.
    const shape = [38, 42, 47, 51, 55, 61, 66, 70, 76, 83, 91, 100];
    final points = <MrrPoint>[];
    for (var i = 0; i < shape.length; i++) {
      final d = DateTime(now.year, now.month - (shape.length - 1 - i), 1);
      points.add(MrrPoint(month: '${d.year}-${d.month.toString().padLeft(2, '0')}', mrr: shape[i] * 12845));
    }
    return RevenueMetrics(
      mrr: 1284500,
      mrrChangePct: 6.2,
      paying: 231,
      payingDelta: 14,
      trials: 17,
      trialConversionPct: 41,
      churnPct: 1.3,
      churnedThisMonth: 3,
      outletsLive: 412,
      outletsPerTenant: 1.8,
      mrrByMonth: points,
      featureUse: const [
        FeatureUse(key: 'queue', name: 'Walk-in queue', sharePct: 72),
        FeatureUse(key: 'inventory', name: 'Inventory variance', sharePct: 64),
        FeatureUse(key: 'signage', name: 'Digital signage', sharePct: 38),
        FeatureUse(key: 'ai_assistant', name: 'AI Assistant', sharePct: 33),
        FeatureUse(key: 'campaigns', name: 'Brand campaigns', sharePct: 12),
      ],
      passThrough: const [
        PassThroughRow(service: 'WHATSAPP', volume: 612000, cost: 220320, billed: 289900, margin: 69580),
        PassThroughRow(service: 'AI', volume: 48200, cost: 96400, billed: 162000, margin: 65600),
        PassThroughRow(service: 'SMS', volume: 21400, cost: 10700, billed: 16050, margin: 5350),
      ],
    );
  }

  @override
  Future<List<PlatformInvoice>> invoices({String? status, String? tenantId}) async => [
        for (final i in _invoices)
          if ((status == null || status.isEmpty || i.status == status) &&
              (tenantId == null || tenantId.isEmpty || i.tenantId == tenantId))
            i,
      ];

  @override
  Future<void> recordPayment(String id, {required String paidAt, required String method, required String reference}) async {
    if (reference.trim().isEmpty) {
      throw const ApiError(status: 400, code: 'REFERENCE_REQUIRED', message: 'A payment reference is required.');
    }
    final i = _invoices.indexWhere((v) => v.id == id);
    if (i < 0) throw const ApiError(status: 404, code: 'INVOICE_NOT_FOUND', message: 'Invoice not found.');
    final old = _invoices[i];
    _invoices[i] = PlatformInvoice(
      id: old.id,
      tenantId: old.tenantId,
      tenantName: old.tenantName,
      number: old.number,
      total: old.total,
      status: InvoiceStatuses.paid,
      dueAt: old.dueAt,
      paidAt: DateTime.tryParse(paidAt) ?? _clock(),
    );
    log.add('payment:$id:$method:$reference');
  }

  @override
  Future<PlatformFile> invoicePdf(String id) async {
    final i = _invoices.indexWhere((v) => v.id == id);
    final number = i < 0 ? id : _invoices[i].number.replaceAll('/', '-');
    return PlatformFile(filename: '$number.pdf', bytes: utf8.encode('%PDF-1.4 mock invoice $number'));
  }
}
