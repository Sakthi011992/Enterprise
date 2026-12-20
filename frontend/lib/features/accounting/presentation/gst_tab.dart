import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_providers.dart';
import '../data/gst_models.dart';
import 'accounting_l10n.dart';
import 'export_dialog.dart';

/// "2026-11" for a date.
String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// "November 2026".
String monthLabel(String key) {
  const names = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  final parts = key.split('-');
  final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 1;
  return '${names[(m - 1).clamp(0, 11)]} ${parts.first}';
}

/// Plain text for the accountant: month, output GST by rate, liquor VAT.
String gstShareText(GstSummary s) {
  final lines = <String>[
    'GST summary · ${monthLabel(s.month)} · ${s.bills} bills',
    for (final r in s.rows)
      r.isLiquor
          ? '${r.name}: taxable ${formatRupees(r.taxable)}, VAT ${formatRupees(r.totalTax)} (not GST)'
          : '${r.name}: taxable ${formatRupees(r.taxable)}, CGST ${formatRupees(r.cgst)}, SGST ${formatRupees(r.sgst)}'
              '${r.igst > 0 ? ', IGST ${formatRupees(r.igst)}' : ''}',
    'Output GST ${formatRupees(s.outputGst)} on ${formatRupees(s.taxable)}',
  ];
  return lines.join('\n');
}

/// Books > GST: output GST for a month by tax class (a GSTR-3B style view),
/// with checks before filing and export / share for the accountant. Input tax
/// credit and the GSTR-1 file are not built yet: purchases carry no GST.
class GstTab extends ConsumerStatefulWidget {
  const GstTab({super.key});

  @override
  ConsumerState<GstTab> createState() => _GstTabState();
}

class _GstTabState extends ConsumerState<GstTab> {
  String? _month;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final now = ref.watch(accountingClockProvider)();
    final months = [for (var i = 0; i < 12; i++) monthKey(DateTime(now.year, now.month - i, 1))];
    final month = _month ?? months.first;
    final async = ref.watch(gstSummaryProvider(month));
    final picker = SizedBox(
      width: 220,
      child: AppSelect<String>(
        key: const ValueKey('gst-month'),
        label: '',
        value: month,
        items: [for (final m in months) AppSelectItem(m, monthLabel(m))],
        onChanged: (v) => setState(() => _month = v),
      ),
    );

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: accErrorMessage(context.accL10n, e),
        onRetry: () => ref.invalidate(gstSummaryProvider(month)),
      ),
      data: (s) {
        final gstRows = s.rows.where((r) => !r.isLiquor).toList();
        final liquor = s.rows.where((r) => r.isLiquor).toList();
        final ready = s.linesWithoutTax == 0 && s.unsplitTax == 0;
        final stats = AppStatGrid(tiles: [
          AppStatTile(
            key: const ValueKey('gst-output'),
            label: 'Output GST',
            value: formatRupees(s.outputGst),
            caption: 'on ${formatRupees(s.taxable)} taxable',
          ),
          AppStatTile(label: 'CGST + SGST', value: formatRupees(s.cgst + s.sgst), caption: 'IGST ${formatRupees(s.igst)}'),
          AppStatTile(
            label: 'Liquor VAT',
            value: formatRupees(s.nonGstTax),
            caption: 'state VAT, not GST',
          ),
          AppStatTile(
            key: const ValueKey('gst-ready'),
            label: 'Checks',
            value: ready ? 'Ready' : 'Check',
            tone: ready ? StatusTone.success : StatusTone.warning,
            captionIcon: ready ? Icons.check_circle_outline : Icons.warning_amber_rounded,
            caption: '${s.bills} bills',
          ),
        ]);

        final muted = text.labelMedium?.copyWith(color: t.color.content.secondary);
        Widget money(num v, {bool bold = false}) => Text(
              formatRupees(v),
              textAlign: TextAlign.end,
              style: text.bodyMedium?.copyWith(
                fontFeatures: kTabularFigures,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            );
        Widget cell(Widget child, int flex) => Expanded(flex: flex, child: child);

        final table = _Panel(
          title: 'Tax summary · GSTR-3B view',
          child: LayoutBuilder(builder: (context, c) {
            final full = c.maxWidth >= 520;
            Widget row(GstRate r) => Padding(
                  key: ValueKey('gst-row-${r.key}'),
                  padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
                  child: Row(children: [
                    cell(Text(r.name, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)), 3),
                    cell(money(r.taxable), 2),
                    if (full) ...[
                      cell(r.isLiquor || r.other > 0 ? const Text('—', textAlign: TextAlign.end) : money(r.cgst), 2),
                      cell(r.isLiquor || r.other > 0 ? const Text('—', textAlign: TextAlign.end) : money(r.sgst), 2),
                    ],
                    cell(
                      r.isLiquor
                          ? Text('${formatRupees(r.totalTax)} VAT',
                              textAlign: TextAlign.end, style: text.bodyMedium?.copyWith(color: t.color.content.secondary))
                          : money(r.totalTax, bold: true),
                      2,
                    ),
                  ]),
                );
            return Column(children: [
              Row(children: [
                cell(Text('RATE', style: muted), 3),
                cell(Text('TAXABLE', style: muted, textAlign: TextAlign.end), 2),
                if (full) ...[
                  cell(Text('CGST', style: muted, textAlign: TextAlign.end), 2),
                  cell(Text('SGST', style: muted, textAlign: TextAlign.end), 2),
                ],
                cell(Text('TOTAL TAX', style: muted, textAlign: TextAlign.end), 2),
              ]),
              Divider(color: context.pos.cardBorder),
              if (s.rows.isEmpty)
                Padding(
                  padding: EdgeInsets.all(t.spacing.md),
                  child: Text('No bills in ${monthLabel(s.month)}.', style: TextStyle(color: t.color.content.muted)),
                ),
              for (final r in gstRows) row(r),
              if (gstRows.isNotEmpty) ...[
                Divider(color: context.pos.cardBorder),
                Row(children: [
                  cell(Text(s.unsplitTax > 0 ? 'Total tax' : 'Total GST', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)), 3),
                  cell(money(s.taxable, bold: true), 2),
                  if (full) ...[cell(money(s.cgst, bold: true), 2), cell(money(s.sgst, bold: true), 2)],
                  cell(money(s.outputGst + s.unsplitTax, bold: true), 2),
                ]),
              ],
              if (liquor.isNotEmpty) ...[
                SizedBox(height: t.spacing.sm),
                for (final r in liquor) row(r),
              ],
            ]);
          }),
        );

        Widget check(bool ok, String label, String detail, {bool info = false}) => Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
              child: Row(children: [
                Icon(
                  ok ? Icons.check_circle : (info ? Icons.info_outline : Icons.warning_amber_rounded),
                  size: 20,
                  color: ok
                      ? context.ext.onSuccessSubtle
                      : (info ? t.color.content.secondary : context.ext.onWarningSubtle),
                ),
                SizedBox(width: t.spacing.sm),
                Expanded(child: Text(label, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                Text(detail, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
              ]),
            );

        final checks = _Panel(
          title: 'Before you file',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            check(s.linesWithoutTax == 0, 'Every item sold has a tax class',
                s.linesWithoutTax == 0 ? 'all lines' : '${s.linesWithoutTax} lines'),
            if (s.unsplitTax > 0)
              check(false, 'Tax not split into CGST and SGST', formatRupees(s.unsplitTax)),
            check(true, 'Liquor kept out of GST', liquor.isEmpty ? 'none sold' : formatRupees(s.nonGstTaxable)),
            check(false, 'Input tax credit', 'not tracked yet', info: true),
            check(false, 'HSN codes and B2B GSTINs', 'not set up yet', info: true),
            SizedBox(height: t.spacing.md),
            AppButton(
              key: const ValueKey('gst-export'),
              label: 'Export for CA',
              icon: Icons.download_outlined,
              variant: AppButtonVariant.primary,
              onPressed: () => showAccountingExportDialog(context),
            ),
            SizedBox(height: t.spacing.sm),
            AppButton(
              key: const ValueKey('gst-whatsapp'),
              label: 'Send to CA on WhatsApp',
              icon: Icons.share_outlined,
              onPressed: () => launchUrl(
                Uri.parse('https://wa.me/?text=${Uri.encodeComponent(gstShareText(s))}'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ]),
        );

        return LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= BackOfficeTokens.sideBreakpoint - BackOfficeTokens.detailWidth / 2;
          return ListView(
            padding: EdgeInsets.all(t.spacing.md),
            children: [
              Align(alignment: Alignment.centerLeft, child: picker),
              SizedBox(height: t.spacing.sm),
              stats,
              SizedBox(height: t.spacing.md),
              if (wide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: table),
                  SizedBox(width: t.spacing.md),
                  SizedBox(width: BackOfficeTokens.detailWidth, child: checks),
                ])
              else ...[
                table,
                SizedBox(height: t.spacing.md),
                checks,
              ],
            ],
          );
        });
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        SizedBox(height: t.spacing.sm),
        child,
      ]),
    );
  }
}
