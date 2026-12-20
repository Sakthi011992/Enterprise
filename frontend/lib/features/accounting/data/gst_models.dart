/// Output GST for one month (GET /reports/gst-summary).
class GstRate {
  const GstRate({
    required this.key,
    required this.name,
    required this.rate,
    required this.isLiquor,
    required this.taxable,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.other,
    required this.totalTax,
  });

  final String key;
  final String name;
  final num rate;
  final bool isLiquor;
  final num taxable, cgst, sgst, igst, other, totalTax;

  factory GstRate.fromJson(Map j) => GstRate(
        key: '${j['key'] ?? ''}',
        name: '${j['name'] ?? ''}',
        rate: _n(j['rate']),
        isLiquor: j['isLiquor'] == true,
        taxable: _n(j['taxable']),
        cgst: _n(j['cgst']),
        sgst: _n(j['sgst']),
        igst: _n(j['igst']),
        other: _n(j['other']),
        totalTax: _n(j['totalTax']),
      );
}

class GstSummary {
  const GstSummary({
    required this.month,
    required this.bills,
    required this.rows,
    required this.taxable,
    required this.outputGst,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.nonGstTax,
    required this.nonGstTaxable,
    required this.linesWithoutTax,
    this.unsplitTax = 0,
  });

  /// "2026-11".
  final String month;
  final int bills;
  final List<GstRate> rows;
  final num taxable, outputGst, cgst, sgst, igst, nonGstTax, nonGstTaxable;
  final int linesWithoutTax;

  /// Tax on non-liquor lines not split into CGST / SGST / IGST (older bills).
  final num unsplitTax;

  factory GstSummary.fromJson(Map j) {
    final t = j['totals'] is Map ? j['totals'] as Map : const {};
    return GstSummary(
      month: '${j['month'] ?? ''}',
      bills: _n(j['bills']).toInt(),
      rows: [for (final r in (j['rows'] as List? ?? const [])) GstRate.fromJson(r as Map)],
      taxable: _n(t['taxable']),
      outputGst: _n(t['outputGst']),
      cgst: _n(t['cgst']),
      sgst: _n(t['sgst']),
      igst: _n(t['igst']),
      nonGstTax: _n(t['nonGstTax']),
      nonGstTaxable: _n(t['nonGstTaxable']),
      linesWithoutTax: _n(j['linesWithoutTax']).toInt(),
      unsplitTax: _n(t['unsplitTax']),
    );
  }
}

num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
