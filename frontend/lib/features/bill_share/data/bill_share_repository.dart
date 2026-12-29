// Bill on WhatsApp (Dec 2026): the staff calls (link, send) and the guest's
// no-login bill lookup, with their models.

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart';

/// One WhatsApp send of a bill. The full number never reaches the app.
class BillMessage {
  const BillMessage({required this.phoneMasked, required this.status});

  final String phoneMasked;

  /// `QUEUED`, `SENT`, `DELIVERED`, `READ` or `FAILED`.
  final String status;

  factory BillMessage.fromJson(Map<String, dynamic> j) =>
      BillMessage(phoneMasked: readString(j, 'phoneMasked'), status: readString(j, 'status'));
}

/// POST /orders/:id/bill-link.
class BillLink {
  const BillLink({
    required this.live,
    required this.url,
    required this.text,
    this.customerPhoneMasked,
    this.lastMessage,
  });

  /// False while the server has no WhatsApp account: it can't send by itself,
  /// but staff can still share from the WhatsApp on their own device.
  final bool live;
  final String url;

  /// The ready message, with the link in it.
  final String text;
  final String? customerPhoneMasked;
  final BillMessage? lastMessage;

  factory BillLink.fromJson(Map<String, dynamic> j) {
    final last = j['lastMessage'];
    return BillLink(
      live: readBool(j, 'live'),
      url: readString(j, 'url'),
      text: readString(j, 'text'),
      customerPhoneMasked: readStringOrNull(j, 'customerPhoneMasked'),
      lastMessage: last is Map ? BillMessage.fromJson(asMap(last)) : null,
    );
  }
}

class BillShareRepository {
  BillShareRepository(this._dio);

  final Dio _dio;

  Future<BillLink> link(String orderId) => _guard(() async {
        final r = await _dio.post<dynamic>('/orders/$orderId/bill-link');
        return BillLink.fromJson(asMap(r.data));
      });

  /// A null [phone] sends to the customer on the order.
  Future<BillMessage> send(String orderId, {String? phone}) => _guard(() async {
        final r = await _dio.post<dynamic>(
          '/orders/$orderId/whatsapp-bill',
          data: {if (phone != null) 'phone': phone, 'consent': true},
        );
        return BillMessage.fromJson(asMap(r.data));
      });
}

/// One line of the guest's bill.
class PublicBillLine {
  const PublicBillLine({required this.name, this.detail, required this.quantity, required this.amount});

  final String name;
  final String? detail;
  final int quantity;
  final String amount;
}

/// GET /public/bills/:token. Amounts are wire strings ("1533.00").
class PublicBill {
  const PublicBill({
    required this.legalName,
    this.outletName,
    this.address,
    this.gstin,
    required this.invoiceNumber,
    required this.issuedAt,
    this.orderNumber,
    this.tableName,
    required this.status,
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.serviceCharge,
    required this.taxes,
    required this.roundOff,
    required this.grandTotal,
    required this.tip,
    required this.payments,
  });

  final String legalName;
  final String? outletName;
  final String? address;
  final String? gstin;
  final String invoiceNumber;
  final DateTime? issuedAt;
  final String? orderNumber;
  final String? tableName;

  /// `PAID`, `REFUNDED` or `CANCELLED`.
  final String status;
  final List<PublicBillLine> items;
  final String subtotal;
  final String discount;
  final String serviceCharge;
  final List<({String label, String amount})> taxes;
  final String roundOff;
  final String grandTotal;
  final String tip;
  final List<({String method, String amount})> payments;

  factory PublicBill.fromJson(Map<String, dynamic> j) {
    final seller = asMap(j['seller']);
    final totals = asMap(j['totals']);
    return PublicBill(
      legalName: readString(seller, 'legalName'),
      outletName: readStringOrNull(seller, 'outletName'),
      address: readStringOrNull(seller, 'address'),
      gstin: readStringOrNull(seller, 'gstin'),
      invoiceNumber: readString(j, 'invoiceNumber'),
      issuedAt: DateTime.tryParse(readString(j, 'issuedAt'))?.toLocal(),
      orderNumber: readStringOrNull(j, 'orderNumber'),
      tableName: readStringOrNull(j, 'tableName'),
      status: readString(j, 'status', 'PAID'),
      items: [
        for (final i in asMaps(j['items']))
          PublicBillLine(
            name: readString(i, 'name'),
            detail: readStringOrNull(i, 'detail'),
            quantity: readInt(i, 'quantity'),
            amount: readString(i, 'amount', '0.00'),
          ),
      ],
      subtotal: readString(totals, 'subtotal', '0.00'),
      discount: readString(totals, 'discount', '0.00'),
      serviceCharge: readString(totals, 'serviceCharge', '0.00'),
      taxes: [
        for (final x in asMaps(totals['taxes']))
          (label: '${readString(x, 'name')} ${_rate(readString(x, 'rate'))}', amount: readString(x, 'amount', '0.00')),
      ],
      roundOff: readString(totals, 'roundOff', '0.00'),
      grandTotal: readString(totals, 'grandTotal', '0.00'),
      tip: readString(totals, 'tip', '0.00'),
      payments: [
        for (final p in asMaps(j['payments']))
          (method: readString(p, 'method'), amount: readString(p, 'amount', '0.00')),
      ],
    );
  }

  /// "2.50" -> "2.5%", "5.00" -> "5%".
  static String _rate(String raw) {
    final v = num.tryParse(raw);
    if (v == null) return '';
    return '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString()}%';
  }
}

Future<T> _guard<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiError.fromDio(e);
  }
}

final billShareRepositoryProvider = Provider<BillShareRepository>((ref) => BillShareRepository(ref.watch(dioProvider)));

/// The bill behind a guest link. Its own Dio: no staff session is sent.
final publicBillProvider = FutureProvider.autoDispose.family<PublicBill, String>((ref, token) {
  final dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    // The free demo server needs about a minute to wake up.
    receiveTimeout: const Duration(seconds: 75),
  ));
  ref.onDispose(dio.close);
  return _guard(() async {
    final r = await dio.get<dynamic>('/public/bills/${Uri.encodeComponent(token)}');
    return PublicBill.fromJson(asMap(r.data));
  });
});

/// `https://wa.me/<number>?text=…`, which opens WhatsApp with the message
/// filled in. Without a usable number WhatsApp asks whom to send it to.
/// A bare 10-digit number is Indian, as on the server.
Uri whatsappShareUri(String phone, String text) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  final full = digits.length == 10 ? '91$digits' : digits;
  final number = full.length >= 11 && full.length <= 15 ? full : '';
  return Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');
}
