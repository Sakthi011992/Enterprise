// The guest's bill at `/bill/:publicToken` (Dec 2026), opened from the WhatsApp
// message. No login. Phone first, on the same frame as the booking pages.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../pos/presentation/pos_format.dart';
import '../../reservations/presentation/public/public_booking_widgets.dart';
import '../data/bill_share_repository.dart';

class PublicBillScreen extends ConsumerWidget {
  const PublicBillScreen({super.key, required this.publicToken});

  final String publicToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final provider = publicBillProvider(publicToken);
    return ref.watch(provider).when(
          skipLoadingOnRefresh: false,
          loading: () => const PublicBookingFrame(
            child: Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator())),
          ),
          error: (e, _) => PublicBookingFrame(
            child: ApiError.from(e).status == 404
                ? PublicNotice(
                    key: const ValueKey('bill-not-found'),
                    icon: Icons.search_off,
                    title: l.bill_pub_not_found,
                    body: l.bill_pub_not_found_body,
                  )
                : PublicNotice(
                    icon: Icons.error_outline,
                    tone: StatusTone.danger,
                    title: l.bill_pub_error,
                    action: AppButton(
                      key: const ValueKey('bill-retry'),
                      label: l.bill_pub_retry,
                      icon: Icons.refresh,
                      onPressed: () => ref.invalidate(provider),
                    ),
                  ),
          ),
          data: (bill) => PublicBookingFrame(
            title: bill.outletName ?? bill.legalName,
            subtitle: bill.address,
            child: _BillBody(bill: bill),
          ),
        );
  }
}

class _BillBody extends StatelessWidget {
  const _BillBody({required this.bill});

  final PublicBill bill;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final muted = publicText(context, t.typography.caption, t.color.content.secondary);
    final (label, tone) = switch (bill.status) {
      'CANCELLED' => (l.bill_pub_cancelled, StatusTone.danger),
      'REFUNDED' => (l.bill_pub_refunded, StatusTone.warning),
      _ => (l.bill_pub_paid, StatusTone.success),
    };
    final facts = [
      if (bill.issuedAt != null) DateFormat('d MMM yyyy, h:mm a').format(bill.issuedAt!),
      if (bill.orderNumber != null) l.bill_pub_order(bill.orderNumber!),
      if (bill.tableName != null) l.bill_pub_table(bill.tableName!),
    ].join(' · ');

    return PublicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.bill_pub_invoice(bill.invoiceNumber),
                  style: publicText(context, t.typography.title, t.color.content.primary, weight: FontWeight.w700),
                ),
              ),
              SizedBox(width: t.spacing.sm),
              StatusBadge(key: ValueKey('bill-status-${bill.status}'), label: label, tone: tone),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(facts, style: muted),
          if (bill.legalName.isNotEmpty && bill.legalName != bill.outletName) Text(bill.legalName, style: muted),
          if (bill.gstin != null) Text('GSTIN ${bill.gstin}', style: muted),
          _rule(context),
          for (final i in bill.items)
            _BillRow(label: '${i.quantity} × ${i.name}', detail: i.detail, amount: i.amount),
          _rule(context),
          _BillRow(label: l.bill_pub_subtotal, amount: bill.subtotal),
          if (_nonZero(bill.discount)) _BillRow(label: l.bill_pub_discount, amount: '-${bill.discount}'),
          if (_nonZero(bill.serviceCharge)) _BillRow(label: l.bill_pub_service, amount: bill.serviceCharge),
          for (final x in bill.taxes) _BillRow(label: x.label, amount: x.amount),
          if (_nonZero(bill.roundOff)) _BillRow(label: l.bill_pub_round_off, amount: bill.roundOff),
          _rule(context),
          _BillRow(key: const ValueKey('bill-total'), label: l.bill_pub_total, amount: bill.grandTotal, strong: true),
          if (_nonZero(bill.tip)) _BillRow(label: l.bill_pub_tip, amount: bill.tip),
          for (final p in bill.payments)
            _BillRow(
              label: p.amount.startsWith('-') ? l.bill_pub_refund : l.bill_pub_paid_by(_methodLabel(l, p.method)),
              amount: p.amount,
            ),
        ],
      ),
    );
  }

  static bool _nonZero(String amount) => (num.tryParse(amount) ?? 0) != 0;

  static Widget _rule(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
      child: Divider(height: t.borderWidth.hairline, thickness: t.borderWidth.hairline, color: t.color.border.standard),
    );
  }

  static String _methodLabel(AppLocalizations l, String method) => switch (method) {
        'CASH' => l.bill_pub_cash,
        'UPI' => 'UPI',
        'CARD' => l.bill_pub_card,
        _ => l.bill_pub_other,
      };
}

class _BillRow extends StatelessWidget {
  const _BillRow({super.key, required this.label, this.detail, required this.amount, this.strong = false});

  final String label;
  final String? detail;
  final String amount;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = publicText(
      context,
      strong ? t.typography.title : t.typography.body,
      t.color.content.primary,
      weight: strong ? FontWeight.w700 : null,
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: style),
                if (detail != null)
                  Text(detail!, style: publicText(context, t.typography.caption, t.color.content.secondary)),
              ],
            ),
          ),
          SizedBox(width: t.spacing.md),
          Text(formatWire(amount, alwaysPaise: true), style: style),
        ],
      ),
    );
  }
}
