import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../guest/presentation/guest_theme.dart';
import '../application/online_order_controllers.dart';
import '../data/online_order_models.dart';
import '../data/online_order_repository.dart';
import 'online_order_widgets.dart';

/// Checkout, pushed from the menu page. Pops the new `publicToken` when the
/// order was placed. Name, phone with a WhatsApp OTP, address and pincode
/// (delivery), slot, payment mode, note and marketing consent (off by default).
class OnlineCheckoutPage extends ConsumerStatefulWidget {
  const OnlineCheckoutPage({super.key, required this.outletCode, required this.menu});

  final String outletCode;
  final OrderMenu menu;

  @override
  ConsumerState<OnlineCheckoutPage> createState() => _OnlineCheckoutPageState();
}

class _OnlineCheckoutPageState extends ConsumerState<OnlineCheckoutPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _line1 = TextEditingController();
  final _line2 = TextEditingController();
  final _landmark = TextEditingController();
  final _pincode = TextEditingController();
  final _note = TextEditingController();

  String? _slot; // null = as soon as possible
  String? _payment;
  bool _consent = false;

  bool _otpSent = false;
  String _otpPhone = '';
  bool _sending = false;
  bool _verifying = false;
  String? _verifiedPhone;
  String _orderToken = '';
  int _resendLeft = 0;
  Timer? _timer;
  String? _otpError;

  bool _attempted = false;
  bool _placing = false;
  String? _message;

  OnlineOrderRepository get _repo => ref.read(onlineOrderRepositoryProvider);
  OrderCartController get _cart => ref.read(onlineOrderCartProvider(widget.outletCode).notifier);

  String get _digits => ordMobileDigits(_phone.text);
  bool get _phoneValid => _digits.length == 10;
  bool get _verified => _orderToken.isNotEmpty && _verifiedPhone == _digits;

  @override
  void initState() {
    super.initState();
    _pincode.text = ref.read(onlineOrderCartProvider(widget.outletCode)).pincode;
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_name, _phone, _code, _line1, _line2, _landmark, _pincode, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  // --- OTP ------------------------------------------------------------------------

  void _startResendTimer() {
    _timer?.cancel();
    _resendLeft = ref.read(onlineOrderResendSecondsProvider);
    if (_resendLeft <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _resendLeft--);
      if (_resendLeft <= 0) t.cancel();
    });
  }

  Future<void> _sendOtp() async {
    if (!_phoneValid || _sending) return;
    final l = context.ordL10n;
    final phone = _digits;
    setState(() {
      _sending = true;
      _otpError = null;
    });
    try {
      await _repo.otpStart(widget.outletCode, phone);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _otpSent = true;
        _otpPhone = phone;
        _code.clear();
      });
      _startResendTimer();
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      setState(() {
        _sending = false;
        _otpError = (err.code == 'RATE_LIMITED' || err.status == 429)
            ? l.ord_otp_rate_limited
            : (err.isNetwork ? l.ord_err_network : l.ord_otp_send_failed);
      });
    }
  }

  Future<void> _verifyOtp() async {
    final l = context.ordL10n;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _otpError = l.ord_otp_code_format);
      return;
    }
    final phone = _digits;
    setState(() {
      _verifying = true;
      _otpError = null;
    });
    try {
      final token = await _repo.otpVerify(widget.outletCode, phone, code);
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _verifying = false;
        _orderToken = token;
        _verifiedPhone = phone;
      });
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      setState(() {
        _verifying = false;
        _otpError = switch (err.code) {
          'RATE_LIMITED' => l.ord_otp_rate_limited,
          'OTP_EXPIRED' => l.ord_otp_expired,
          _ => err.isNetwork ? l.ord_err_network : l.ord_otp_wrong,
        };
      });
    }
  }

  // --- place ----------------------------------------------------------------------

  String get _effectivePayment {
    final delivery = ref.read(onlineOrderCartProvider(widget.outletCode)).delivery;
    final allowed = delivery
        ? const [OrderPayments.cashOnDelivery, OrderPayments.upiOnDelivery]
        : const [OrderPayments.payAtPickup];
    return allowed.contains(_payment) ? _payment! : allowed.first;
  }

  List<String> _problems(AppLocalizations l, OrderCartState cart) => [
        if (_name.text.trim().isEmpty) l.ord_err_name,
        if (!_verified) l.ord_err_verify_phone,
        if (cart.delivery && _line1.text.trim().isEmpty) l.ord_err_address,
        if (cart.delivery && !cart.validPincode) l.ord_err_pincode_format,
        for (final e in cart.errors)
          orderQuoteErrorText(l, e, minOrder: widget.menu.minOrder, pincode: cart.pincode),
      ];

  Future<void> _place() async {
    final l = context.ordL10n;
    final cart = ref.read(onlineOrderCartProvider(widget.outletCode));
    setState(() {
      _attempted = true;
      _message = null;
    });
    if (_problems(l, cart).isNotEmpty || cart.lines.isEmpty) return;
    setState(() => _placing = true);
    try {
      final placed = await _repo.placeOrder(
        widget.outletCode,
        _orderToken,
        PlaceOrderRequest(
          mode: cart.mode,
          name: _name.text.trim(),
          line1: _line1.text.trim(),
          line2: _line2.text.trim(),
          landmark: _landmark.text.trim(),
          pincode: cart.pincode,
          slot: _slot,
          items: [for (final x in cart.lines) x.toRequest()],
          paymentMode: _effectivePayment,
          note: _note.text.trim(),
          marketingConsent: _consent,
        ),
      );
      _cart.clear();
      if (mounted) Navigator.of(context).pop(placed.publicToken);
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      var message = l.ord_err_generic;
      switch (err.code) {
        case 'QUOTE_INVALID':
          final raw = err.details?['errors'];
          final codes = raw is List ? [for (final c in raw) '$c'] : const <String>[];
          message = codes.isEmpty
              ? l.ord_err_quote_invalid
              : codes
                  .map((c) => orderQuoteErrorText(l, c, minOrder: widget.menu.minOrder, pincode: cart.pincode))
                  .join('\n');
          _cart.retryQuote();
        case 'ONLINE_ORDERING_CLOSED':
          message = orderClosedText(l, widget.menu.open);
        case 'ONLINE_ORDERING_OFF':
          message = l.ord_off_title;
        default:
          if (err.status == 401 || err.status == 403) {
            // The 30-minute order token ran out: verify again.
            _orderToken = '';
            _verifiedPhone = null;
            _otpSent = false;
            message = l.ord_err_token_expired;
          } else if (err.isNetwork) {
            message = l.ord_err_network;
          }
      }
      setState(() {
        _placing = false;
        _message = message;
      });
    }
  }

  // --- build ----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return GuestThemeScope(
      child: Builder(builder: (context) {
        final t = context.tokens;
        final l = context.ordL10n;
        final cart = ref.watch(onlineOrderCartProvider(widget.outletCode));
        final menu = widget.menu;
        final q = cart.quote;
        final problems = _attempted ? _problems(l, cart) : const <String>[];
        final secondary = publicText(context, t.typography.caption, t.color.content.secondary);
        final delivery = cart.delivery;
        final pincodeServed = !(cart.validPincode && cart.errors.contains(QuoteErrors.pincode));

        Widget section(String title, List<Widget> children) => Padding(
              padding: EdgeInsets.only(bottom: t.spacing.md),
              child: PublicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title,
                        style: publicText(context, t.typography.title, t.color.content.primary,
                            display: true)),
                    SizedBox(height: t.spacing.md),
                    ...children,
                  ],
                ),
              ),
            );

        final slotTexts = [
          for (final s in menu.slots)
            if (s.toUpperCase() != 'ASAP') s,
        ];
        final payments = delivery
            ? [
                (OrderPayments.cashOnDelivery, l.ord_pay_cod),
                (OrderPayments.upiOnDelivery, l.ord_pay_upi),
              ]
            : [(OrderPayments.payAtPickup, l.ord_pay_pickup)];

        return Scaffold(
          key: const Key('ord-checkout-page'),
          backgroundColor: t.color.background.canvas,
          appBar: AppBar(
            backgroundColor: t.color.background.canvas,
            surfaceTintColor: Colors.transparent,
            title: Text(l.ord_checkout_title),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(t.spacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (problems.isNotEmpty) ...[
                        Container(
                          key: const Key('ord-errors'),
                          padding: EdgeInsets.all(t.spacing.md),
                          decoration: BoxDecoration(
                            color: context.ext.dangerSubtle,
                            borderRadius: BorderRadius.circular(t.radius.lg),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.ord_fix_things(problems.length),
                                style: publicText(context, t.typography.body, context.ext.onDangerSubtle,
                                    weight: FontWeight.w700),
                              ),
                              for (final p in problems)
                                Padding(
                                  padding: EdgeInsets.only(top: t.spacing.xs),
                                  child: Text(p,
                                      style: publicText(
                                          context, t.typography.body, context.ext.onDangerSubtle)),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(height: t.spacing.md),
                      ],
                      if (_message != null) ...[
                        InlineAlert(key: const Key('ord-place-error'), message: _message!),
                        SizedBox(height: t.spacing.md),
                      ],
                      section(l.ord_section_summary, [
                        Text(
                          '${delivery ? l.ord_mode_delivery : l.ord_mode_pickup} · ${l.ord_cart_bar_items(cart.count)}',
                          style: secondary,
                        ),
                        SizedBox(height: t.spacing.sm),
                        if (q != null) ...[
                          OrderAmountRow(label: l.ord_subtotal, amount: ordMoney(q.subtotal)),
                          if (num.parse(q.packaging) > 0)
                            OrderAmountRow(label: l.ord_packaging, amount: ordMoney(q.packaging)),
                          if (delivery)
                            OrderAmountRow(
                              label: l.ord_delivery_fee,
                              amount: num.parse(q.deliveryFee) > 0 ? ordMoney(q.deliveryFee) : l.ord_free,
                            ),
                          OrderAmountRow(label: l.ord_tax, amount: ordMoney(q.tax)),
                          OrderAmountRow(
                            label: l.ord_total,
                            amount: ordMoney(q.total),
                            strong: true,
                            amountKey: const Key('ord-sum-total'),
                          ),
                        ] else
                          const Center(child: CircularProgressIndicator()),
                      ]),
                      section(l.ord_section_contact, [
                        AppTextField(
                          key: const Key('ord-name'),
                          label: l.ord_field_name,
                          controller: _name,
                          autofillHints: const [AutofillHints.name],
                          errorText: _attempted && _name.text.trim().isEmpty ? l.ord_err_name : null,
                          onChanged: (_) => setState(() {}),
                        ),
                        SizedBox(height: t.spacing.md),
                        AppTextField(
                          key: const Key('ord-phone'),
                          label: l.ord_field_phone,
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          prefix: const Padding(
                              padding: EdgeInsets.only(left: 12, right: 4), child: Text('+91')),
                          onChanged: (_) => setState(() {
                            if (_digits != _otpPhone) {
                              _otpSent = false;
                              _timer?.cancel();
                              _resendLeft = 0;
                            }
                          }),
                        ),
                        SizedBox(height: t.spacing.sm),
                        if (_verified)
                          Row(
                            key: const Key('ord-verified'),
                            children: [
                              Icon(Icons.verified_outlined, size: 18, color: t.color.background.success),
                              SizedBox(width: t.spacing.xs),
                              Text(l.ord_otp_verified,
                                  style: publicText(context, t.typography.body, t.color.background.success,
                                      weight: FontWeight.w700)),
                            ],
                          )
                        else if (!_otpSent)
                          AppButton(
                            key: const Key('ord-otp-send'),
                            label: l.ord_otp_send,
                            icon: Icons.sms_outlined,
                            loading: _sending,
                            onPressed: _phoneValid ? _sendOtp : null,
                          )
                        else ...[
                          Text(l.ord_otp_sent(_otpPhone), style: secondary),
                          SizedBox(height: t.spacing.sm),
                          AppTextField(
                            key: const Key('ord-otp-code'),
                            label: l.ord_field_otp,
                            controller: _code,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                          ),
                          SizedBox(height: t.spacing.sm),
                          Wrap(
                            spacing: t.spacing.sm,
                            runSpacing: t.spacing.sm,
                            children: [
                              AppButton(
                                key: const Key('ord-otp-verify'),
                                label: l.ord_otp_verify,
                                variant: AppButtonVariant.primary,
                                loading: _verifying,
                                onPressed: _verifyOtp,
                              ),
                              AppButton(
                                key: const Key('ord-otp-resend'),
                                label: _resendLeft > 0 ? l.ord_otp_resend_in(_resendLeft) : l.ord_otp_resend,
                                onPressed: _resendLeft > 0 || _sending ? null : _sendOtp,
                              ),
                            ],
                          ),
                        ],
                        if (_otpError != null) ...[
                          SizedBox(height: t.spacing.sm),
                          InlineAlert(key: const Key('ord-otp-error'), message: _otpError!),
                        ],
                      ]),
                      if (delivery)
                        section(l.ord_section_address, [
                          AppTextField(
                            key: const Key('ord-line1'),
                            label: l.ord_field_line1,
                            controller: _line1,
                            autofillHints: const [AutofillHints.streetAddressLine1],
                            errorText: _attempted && _line1.text.trim().isEmpty ? l.ord_err_address : null,
                            onChanged: (_) => setState(() {}),
                          ),
                          SizedBox(height: t.spacing.md),
                          AppTextField(
                            key: const Key('ord-line2'),
                            label: l.ord_field_line2,
                            controller: _line2,
                            autofillHints: const [AutofillHints.streetAddressLine2],
                          ),
                          SizedBox(height: t.spacing.md),
                          AppTextField(
                            key: const Key('ord-landmark'),
                            label: l.ord_field_landmark,
                            controller: _landmark,
                          ),
                          SizedBox(height: t.spacing.md),
                          AppTextField(
                            key: const Key('ord-pincode'),
                            label: l.ord_field_pincode,
                            controller: _pincode,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.postalCode],
                            errorText: !pincodeServed
                                ? l.ord_err_pincode(cart.pincode)
                                : (_attempted && !cart.validPincode ? l.ord_err_pincode_format : null),
                            onChanged: (v) => _cart.setPincode(v.trim()),
                          ),
                        ]),
                      section(l.ord_section_slot, [
                        Wrap(
                          spacing: t.spacing.sm,
                          runSpacing: t.spacing.sm,
                          children: [
                            OrderPill(
                              key: const Key('ord-slot-asap'),
                              label: l.ord_slot_asap,
                              selected: _slot == null,
                              onTap: () => setState(() => _slot = null),
                            ),
                            for (var i = 0; i < slotTexts.length; i++)
                              OrderPill(
                                key: Key('ord-slot-$i'),
                                label: ordClockText(slotTexts[i]),
                                selected: _slot == slotTexts[i],
                                onTap: () => setState(() => _slot = slotTexts[i]),
                              ),
                          ],
                        ),
                      ]),
                      section(l.ord_section_payment, [
                        Wrap(
                          spacing: t.spacing.sm,
                          runSpacing: t.spacing.sm,
                          children: [
                            for (final p in payments)
                              OrderPill(
                                key: Key('ord-pay-${p.$1}'),
                                label: p.$2,
                                selected: _effectivePayment == p.$1,
                                onTap: () => setState(() => _payment = p.$1),
                              ),
                          ],
                        ),
                      ]),
                      section(l.ord_section_note, [
                        AppTextField(
                          key: const Key('ord-note'),
                          label: l.ord_field_note,
                          controller: _note,
                        ),
                        SizedBox(height: t.spacing.sm),
                        InkWell(
                          key: const Key('ord-consent'),
                          onTap: () => setState(() => _consent = !_consent),
                          borderRadius: BorderRadius.circular(t.radius.md),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                value: _consent,
                                onChanged: (v) => setState(() => _consent = v ?? false),
                                activeColor: t.color.background.accent,
                                checkColor: t.color.content.onAccent,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(
                                    l.ord_consent,
                                    style: publicText(context, t.typography.body, t.color.content.primary),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ]),
                      AppButton(
                        key: const Key('ord-place'),
                        label: q == null ? l.ord_place : l.ord_place_for(ordMoney(q.total)),
                        variant: AppButtonVariant.primary,
                        loading: _placing,
                        onPressed: _place,
                      ),
                      SizedBox(height: t.spacing.lg),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
