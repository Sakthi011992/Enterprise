import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/sub_file_saver.dart';
import '../data/subscription_models.dart';
import '../data/subscription_providers.dart';
import '../data/subscription_repository.dart';
import 'subscription_format.dart';

/// SaaS invoices with a PDF download each.
class SubscriptionInvoicesSection extends ConsumerWidget {
  const SubscriptionInvoicesSection({super.key});

  Future<void> _pdf(BuildContext context, WidgetRef ref, SaasInvoiceRow row) async {
    final l = context.subL10n;
    try {
      final bytes = await ref.read(subscriptionRepositoryProvider).invoicePdf(row.id);
      final name = '${row.number.replaceAll('/', '-')}.pdf';
      await ref.read(subFileSaverProvider)(name, bytes);
      if (context.mounted) showAppToast(context, l.sub_pdf_saved(name));
    } catch (e) {
      if (context.mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  StatusTone _tone(String status) => switch (status) {
        'PAID' => StatusTone.success,
        'OVERDUE' => StatusTone.danger,
        'VOID' => StatusTone.neutral,
        _ => StatusTone.warning,
      };

  String _status(BuildContext context, String status) {
    final l = context.subL10n;
    return switch (status) {
      'PAID' => l.sub_invoice_paid,
      'OVERDUE' => l.sub_invoice_overdue,
      'VOID' => l.sub_invoice_void,
      _ => l.sub_invoice_due,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final t = context.tokens;
    final invoices = ref.watch(subscriptionInvoicesProvider);
    return AppCard(
      key: const ValueKey('sub-invoices-section'),
      title: l.sub_invoices_title,
      child: invoices.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
        error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(subscriptionInvoicesProvider)),
        data: (rows) => rows.isEmpty
            ? Text(l.sub_invoices_empty, key: const ValueKey('sub-invoices-empty'))
            : Column(
                children: [
                  for (final r in rows) ...[
                    Row(
                      key: ValueKey('sub-invoice-${r.id}'),
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.number, style: Theme.of(context).textTheme.titleSmall),
                              Text(
                                [
                                  if (r.periodStart != null && r.periodEnd != null)
                                    '${subDate(r.periodStart)} – ${subDate(r.periodEnd)}',
                                  if (r.dueAt != null) l.sub_invoice_due_on(subDate(r.dueAt)),
                                ].join(' · '),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Text(subMoney(r.total)),
                        SizedBox(width: t.spacing.sm),
                        StatusBadge(label: _status(context, r.status), tone: _tone(r.status)),
                        SizedBox(width: t.spacing.sm),
                        AppButton(
                          key: ValueKey('sub-pdf-${r.id}'),
                          label: l.sub_invoice_pdf,
                          icon: Icons.picture_as_pdf_outlined,
                          onPressed: () => _pdf(context, ref, r),
                        ),
                      ],
                    ),
                    SizedBox(height: t.spacing.sm),
                  ],
                ],
              ),
      ),
    );
  }
}
