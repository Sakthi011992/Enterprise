import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../bill_share/presentation/share_bill_dialog.dart';
import '../../crm/data/crm_providers.dart';
import '../../crm/domain/pay_extras.dart';
import '../../crm/presentation/crm_l10n.dart';
import '../../crm/presentation/pay_crm_extras.dart';
import '../../accounting/data/accounting_models.dart';
import '../../accounting/data/accounting_providers.dart';
import '../../accounting/domain/pay_house.dart';
import '../../accounting/presentation/accounting_l10n.dart';
import '../../accounting/presentation/pay_house_option.dart';
import '../data/pos_models.dart';
import '../data/pos_repository.dart';
import 'pay_math.dart';
import 'pos_format.dart';
import 'pos_order_controller.dart';
import 'pos_ticket_panel.dart' show nextSeat;
import 'pos_widgets.dart';

/// Split modes from the POSPay board.
enum PayMode { oneBill, equal, bySeat, byItem }

/// How the guest pays the rest of the share (Dec 2026 redesign: UPI first).
enum PayTender { upi, cash, card }

/// Pay screen (`/pos/:orderId/pay`). Splits the bill, takes tenders, and completes
/// a share or the whole bill. Payments are online only.
///
/// Dec 2026 redesign (agents/designer/designs/pay-screen/HANDOFF.md, option A):
/// split modes in one AppSegmentedBar, three tender tiles (UPI, Cash, Card), a
/// UPI QR with the amount from the outlet's UPI ID, the cash keypad only when
/// Cash is picked, and the bill on the left on tablet and web.
class PayScreen extends ConsumerStatefulWidget {
  const PayScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends ConsumerState<PayScreen> {
  PayMode _mode = PayMode.oneBill;
  int _parts = 2;
  List<SplitShare> _shares = const [];
  int _selected = 0;
  bool _loadingShares = false;
  String? _shareError;

  /// Seat chosen per item in by-item mode. Unset items go to seat 1.
  final Map<String, int> _itemSeat = {};

  String _tipChoice = 'none';
  final _customTip = TextEditingController();

  /// Cash keypad, rupees as typed. Empty means no cash. Cash typed under the
  /// Cash tile stays when staff switch to UPI or Card, which then cover the rest
  /// (part cash, part UPI).
  String _cash = '';

  /// Null until the menu (with the outlet's UPI ID) has loaded: then UPI when
  /// the outlet has a UPI ID, otherwise Cash.
  PayTender? _tender;
  final _upiRef = TextEditingController();
  bool _showUpiRef = false;

  // Phase 6 (R-D): points redeemed and a reservation deposit, taken off the
  // share before the cash, UPI and card tenders.
  bool _loyaltyOn = false;
  final _pointsText = TextEditingController();
  bool _depositOn = false;

  // Phase 7 (A-E): charge part of the share to the customer's house account.
  bool _houseOn = false;
  final _houseAmount = TextEditingController();

  bool _paying = false;
  String? _payError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadShares();
    });
  }

  @override
  void dispose() {
    _customTip.dispose();
    _upiRef.dispose();
    _pointsText.dispose();
    _houseAmount.dispose();
    super.dispose();
  }

  OrderView? get _order => ref.read(posOrderProvider(widget.orderId)).order;

  SplitShare? get _share => _shares.isEmpty ? null : _shares[_selected.clamp(0, _shares.length - 1).toInt()];

  /// Loads the shares for the current mode. One-bill mode needs no call.
  Future<void> _loadShares() async {
    final order = _order;
    if (order == null) return;
    if (_mode == PayMode.oneBill) {
      setState(() {
        _shares = [
          SplitShare(
            label: 'Whole bill',
            amount: order.totals.grandTotal,
            paid: order.totals.paid,
            due: order.totals.due,
          ),
        ];
        _selected = 0;
        _shareError = null;
      });
      return;
    }
    setState(() {
      _loadingShares = true;
      _shareError = null;
    });
    try {
      final repo = ref.read(posRepositoryProvider);
      final result = switch (_mode) {
        PayMode.equal => await repo.split(widget.orderId, mode: 'EQUAL', parts: _parts),
        PayMode.bySeat => await repo.split(widget.orderId, mode: 'SEAT'),
        PayMode.byItem => await repo.split(
            widget.orderId,
            mode: 'ITEMS',
            assign: [
              for (final item in order.liveItems)
                (itemId: item.id, seat: _itemSeat[item.id] ?? 1),
            ],
          ),
        PayMode.oneBill => const SplitResult(),
      };
      if (!mounted) return;
      setState(() {
        _shares = result.shares;
        _selected = _firstOpenShare(result.shares);
        _loadingShares = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingShares = false;
        _shareError = ApiError.from(e).message;
      });
    }
  }

  int _firstOpenShare(List<SplitShare> shares) {
    for (var i = 0; i < shares.length; i++) {
      if (!shares[i].isSettled) return i;
    }
    return 0;
  }

  void _setMode(PayMode mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      _payError = null;
    });
    _loadShares();
  }

  void _resetTenders() {
    _cash = '';
    _upiRef.clear();
    _showUpiRef = false;
    _tipChoice = 'none';
    _customTip.clear();
    _loyaltyOn = false;
    _depositOn = false;
    _pointsText.clear();
    _houseOn = false;
    _houseAmount.clear();
  }

  /// The order customer's house account: from the order if it carries one,
  /// otherwise the lookup. Null when the customer has none.
  HouseAccountInfo? get _houseInfo {
    final customer = _order?.customer;
    if (customer == null) return null;
    final onOrder = customer.houseAccount;
    if (onOrder != null) {
      return HouseAccountInfo(
        customerId: customer.id,
        enabled: onOrder.enabled,
        creditLimit: onOrder.creditLimit,
        balance: onOrder.balance,
      );
    }
    return ref.read(customerHouseAccountProvider(customer.id)).valueOrNull;
  }

  /// Rupees the toggle puts on the house account for the selected share.
  double get _houseApplied {
    final share = _share;
    final extras = _extras;
    final afterExtras = roundPaise((share?.dueValue.toDouble() ?? 0) - extras.loyaltyAmount - extras.depositAmount);
    return resolveHouseAmount(due: afterExtras, info: _houseInfo, on: _houseOn, text: _houseAmount.text);
  }

  /// Points and deposit the toggles resolve to for the selected share.
  PayExtras get _extras {
    final share = _share;
    return resolvePayExtras(
      due: share?.dueValue.toDouble() ?? 0,
      loyalty: ref.read(orderLoyaltyProvider(widget.orderId)).valueOrNull,
      loyaltyOn: _loyaltyOn,
      pointsText: _pointsText.text,
      deposit: ref.read(reservationDepositProvider(widget.orderId)).valueOrNull,
      depositOn: _depositOn,
    );
  }

  TenderPlan get _plan {
    final share = _share;
    final extras = _extras;
    return planTender(
      loyalty: extras.loyaltyAmount,
      deposit: extras.depositAmount,
      house: _houseApplied,
      due: share?.dueValue.toDouble() ?? 0,
      tipChoice: _tipChoice,
      customTip: parseRupeeInput(_customTip.text),
      cash: parseRupeeInput(_cash),
      // UPI and Card each cover whatever cash leaves; only one is picked at a time.
      useUpi: _effectiveTender == PayTender.upi,
      upi: _effectiveTender == PayTender.upi ? double.maxFinite : 0,
      useCard: _effectiveTender == PayTender.card,
    );
  }

  PayTender get _effectiveTender => _tender ?? PayTender.cash;

  /// Button text for the current share. Seat modes say "Complete seat N".
  /// UPI says "Paid by UPI · ₹…": until the gateway callback exists (phase 2),
  /// the cashier confirms the guest's success screen, so the words must be explicit.
  String _completeLabel(SplitShare? share) {
    if (_effectiveTender == PayTender.upi && _plan.upiApplied > 0) {
      return 'Paid by UPI · ${formatRupees(nonCashAmount(_plan.upiApplied, _plan, parseRupeeInput(_cash)), alwaysPaise: true)}';
    }
    if (share == null || _mode == PayMode.oneBill) return 'Complete payment';
    return 'Complete ${_lowerFirst(share.label)}';
  }

  static String _lowerFirst(String text) =>
      text.isEmpty ? text : '${text[0].toLowerCase()}${text.substring(1)}';

  void _key(String k) {
    setState(() {
      _payError = null;
      if (k == '⌫') {
        if (_cash.isNotEmpty) _cash = _cash.substring(0, _cash.length - 1);
        return;
      }
      if (_cash.length >= 7) return;
      if (k == '00' && _cash.isEmpty) return;
      final dot = _cash.indexOf('.');
      if (dot >= 0 && _cash.length - dot > 2) return; // no more than paise
      _cash = (_cash == '0' || _cash.isEmpty) && k != '00' ? k : '$_cash$k';
    });
  }

  Future<void> _complete() async {
    final share = _share;
    final order = _order;
    if (share == null || order == null) return;
    final plan = _plan;
    if (!plan.isCovered) {
      setState(() => _payError = 'Still to pay: ${formatRupees(plan.remaining, alwaysPaise: true)}.');
      return;
    }
    final extras = _extras;
    final payments = <PaymentInput>[
      if (plan.loyaltyApplied > 0)
        PaymentInput(
          method: PaymentMethods.loyalty,
          amount: wireMoney(plan.loyaltyApplied),
          points: extras.points,
          seat: share.seat,
        ),
      if (plan.depositApplied > 0)
        PaymentInput(
          method: extras.depositMethod,
          amount: wireMoney(plan.depositApplied),
          reference: PaymentMethods.reservationDepositReference,
          seat: share.seat,
        ),
      if (plan.houseApplied > 0)
        PaymentInput(
          method: PaymentMethods.houseAccount,
          amount: wireMoney(plan.houseApplied),
          seat: share.seat,
        ),
      if (plan.cashApplied > 0)
        PaymentInput(
          method: PaymentMethods.cash,
          amount: wireMoney(plan.cashApplied),
          tendered: wireMoney(parseRupeeInput(_cash)),
          seat: share.seat,
        ),
      if (plan.upiApplied > 0)
        PaymentInput(
          method: PaymentMethods.upi,
          amount: wireMoney(plan.upiApplied),
          reference: _upiRef.text.trim(),
          seat: share.seat,
        ),
      if (plan.cardApplied > 0)
        PaymentInput(
          method: PaymentMethods.card,
          amount: wireMoney(plan.cardApplied),
          seat: share.seat,
        ),
    ];
    final completeSeat = (_mode == PayMode.bySeat || _mode == PayMode.byItem) ? share.seat : null;

    setState(() {
      _paying = true;
      _payError = null;
    });
    try {
      // QA B-1: a guest must never pay for food the kitchen never heard of.
      // Lines still waiting to be sent go to the kitchen first; if that fails,
      // no payment is taken (the server refuses it too: UNSENT_ITEMS).
      if (!await _sendUnsentFirst()) return;
      final result = await ref.read(posRepositoryProvider).pay(
            widget.orderId,
            PaymentRequest(payments: payments, tipAmount: plan.tipWire, completeSeat: completeSeat),
          );
      if (!mounted) return;
      ref.read(posOrderProvider(widget.orderId).notifier).replaceOrder(result.order);
      ref.invalidate(orderLoyaltyProvider(widget.orderId));
      ref.invalidate(reservationDepositProvider(widget.orderId));
      ref.invalidate(customerHouseAccountProvider);
      setState(() {
        _paying = false;
        _resetTenders();
      });
      final change = result.changeValue;
      final changeText = change > 0 ? ' Change ${formatWire(result.change, alwaysPaise: true)}.' : '';
      // The guest asks for the bill right after paying, so offer it here.
      final shareBill = result.order.invoiceNumber == null ? null : shareBillAction(context, widget.orderId);
      final shareLabel = shareBill == null ? null : AppLocalizations.of(context).bill_action;
      if (result.order.status == OrderStatuses.closed) {
        // QA U-1: a takeaway is finished once paid, so the till is ready for
        // the next customer straight away.
        showAppToast(context, 'Paid.$changeText Ready for the next order.', actionLabel: shareLabel, onAction: shareBill);
        context.go('/pos');
      } else if (result.order.isPaid) {
        // Dine-in: the table still has to be closed from the order screen.
        showAppToast(context, 'Paid.$changeText', actionLabel: shareLabel, onAction: shareBill);
        context.go('/pos/${widget.orderId}');
      } else {
        showAppToast(context, '${share.label} paid.$changeText');
        await _loadShares();
      }
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      setState(() {
        _paying = false;
        _payError = err.code == 'PAYMENT_EXCEEDS_DUE'
            ? 'That is more than is due. Check the amounts.'
            : err.code == 'UNSENT_ITEMS'
                ? 'New items were added that have not gone to the kitchen. Send them, then take payment.'
                : (crmCodeMessage(context.crmL10n, err.code) ??
                accCodeMessage(context.accL10n, err.code) ??
                err.message);
      });
    }
  }

  /// Sends any unsent lines to the kitchen and bar before payment (QA B-1).
  /// Returns false, with the reason on screen, when they could not be sent.
  Future<bool> _sendUnsentFirst() async {
    final order = ref.read(posOrderProvider(widget.orderId)).order;
    if (order == null || !order.hasUnsent) return true;
    final sent = await ref.read(posOrderProvider(widget.orderId).notifier).send();
    if (!mounted) return false;
    if (sent == null) {
      final reason = ref.read(posOrderProvider(widget.orderId)).error;
      setState(() {
        _paying = false;
        _payError = 'Could not send the order to the kitchen, so no payment was taken. '
            '${reason ?? 'Check the connection and try again.'}';
      });
      return false;
    }
    if (sent.tickets.isNotEmpty) {
      showAppToast(context, 'Sent to the kitchen: ${sent.tickets.map((t) => '${t.kind} #${t.seq}').join(', ')}');
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(posOrderProvider(widget.orderId));
    // The first-frame share load finds no order when this screen is opened
    // directly (deep link, slow network); load the shares once it arrives.
    ref.listen<PosOrderState>(posOrderProvider(widget.orderId), (prev, next) {
      if (prev?.order == null && next.order != null && _shares.isEmpty) _loadShares();
    });
    // Phase 6: keep the loyalty and deposit lookups alive while the screen is open.
    ref.watch(orderLoyaltyProvider(widget.orderId));
    ref.watch(reservationDepositProvider(widget.orderId));
    // Phase 7: the house-account lookup follows the order's customer, which
    // may arrive after the first frame.
    final customerId = state.order?.customer?.id;
    if (customerId != null) ref.watch(customerHouseAccountProvider(customerId));
    final order = state.order;
    final canPay = can(ref, Perm.salesPaymentsTake, AccessLevel.edit);
    // The outlet's UPI ID comes with the POS menu settings. Until it loads (or
    // when it fails) the screen works without a QR.
    final settings = ref.watch(posMenuProvider).valueOrNull?.settings;
    if (_tender == null && settings != null) {
      _tender = (settings.upiId?.isNotEmpty ?? false) ? PayTender.upi : PayTender.cash;
    }
    final t = context.tokens;
    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        body: SafeArea(
          child: order == null
              ? (state.error != null
                  ? Padding(
                      padding: EdgeInsets.all(t.spacing.md),
                      child: ErrorState(message: state.error!),
                    )
                  : const Center(child: CircularProgressIndicator()))
              : !canPay
                  ? const Center(child: Text('You do not have permission to take payments.'))
                  : _body(order, state, settings ?? const PosSettings()),
        ),
      ),
    );
  }

  Widget _body(OrderView order, PosOrderState state, PosSettings settings) {
    final t = context.tokens;
    final plan = _plan;
    final share = _share;
    final tender = _effectiveTender;

    final header = _PayHeader(order: order, onBack: () => context.go('/pos/${widget.orderId}'));
    final split = _SplitSection(
      order: order,
      mode: _mode,
      parts: _parts,
      shares: _shares,
      selected: _selected,
      loading: _loadingShares,
      error: _shareError,
      itemSeat: _itemSeat,
      onMode: _setMode,
      onParts: (p) {
        setState(() => _parts = p);
        _loadShares();
      },
      onSelect: (i) => setState(() {
        _selected = i;
        _resetTenders();
      }),
      onItemSeat: (item) {
        setState(() => _itemSeat[item.id] = nextSeat(_itemSeat[item.id], order.covers));
        _loadShares();
      },
    );
    final tip = _TipBar(
      choice: _tipChoice,
      customTip: _customTip,
      onTip: (c) => setState(() => _tipChoice = c),
      onChanged: () => setState(() => _payError = null),
    );
    final toPay = _ToPayBox(order: order, share: share, mode: _mode, plan: plan);

    final crm = PayCrmExtras(
      due: share?.dueValue.toDouble() ?? 0,
      loyalty: ref.read(orderLoyaltyProvider(widget.orderId)).valueOrNull,
      deposit: ref.read(reservationDepositProvider(widget.orderId)).valueOrNull,
      loyaltyOn: _loyaltyOn,
      pointsController: _pointsText,
      depositOn: _depositOn,
      extras: _extras,
      onLoyalty: () => setState(() {
        _loyaltyOn = !_loyaltyOn;
        _pointsText.clear();
        _payError = null;
      }),
      onDeposit: () => setState(() {
        _depositOn = !_depositOn;
        _payError = null;
      }),
      onPointsChanged: () => setState(() => _payError = null),
    );
    final house = PayHouseOption(
      info: _houseInfo,
      due: roundPaise((share?.dueValue.toDouble() ?? 0) - _extras.loyaltyAmount - _extras.depositAmount),
      on: _houseOn,
      amountController: _houseAmount,
      applied: _houseApplied,
      onToggle: () => setState(() {
        _houseOn = !_houseOn;
        _houseAmount.clear();
        _payError = null;
      }),
      onAmountChanged: () => setState(() => _payError = null),
    );

    final tenderPanel = switch (tender) {
      PayTender.upi => _UpiPanel(
          settings: settings,
          order: order,
          amount: nonCashAmount(plan.upiApplied, plan, parseRupeeInput(_cash)),
          showRef: _showUpiRef,
          refController: _upiRef,
          onShowRef: () => setState(() => _showUpiRef = true),
        ),
      PayTender.cash => _CashPanel(
          cash: _cash,
          plan: plan,
          onKey: _key,
          onQuick: (amount) => setState(() {
            _cash = '$amount';
            _payError = null;
          }),
          onExact: () => setState(() {
            final total = plan.due - plan.loyaltyApplied - plan.depositApplied - plan.houseApplied + plan.tip;
            _cash = total == total.roundToDouble() ? total.toStringAsFixed(0) : total.toStringAsFixed(2);
            _payError = null;
          }),
        ),
      PayTender.card => _CardPanel(amount: nonCashAmount(plan.cardApplied, plan, parseRupeeInput(_cash))),
    };
    final canComplete = share != null && !share.isSettled && plan.isCovered && !state.offline && !_paying;

    final tenderColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TenderTiles(
          selected: tender,
          offline: state.offline,
          onSelect: (next) => setState(() {
            _tender = next;
            _payError = null;
          }),
        ),
        SizedBox(height: t.spacing.md),
        tenderPanel,
        SizedBox(height: t.spacing.md),
        // Phase 6 / 7 options: points, a reservation deposit, the house account.
        crm,
        house,
        if (state.offline)
          const InlineAlert(
            message: "Payments can't be taken offline. Reconnect to complete.",
            tone: StatusTone.warning,
          ),
        if (_payError != null) InlineAlert(message: _payError!),
      ],
    );
    final completeBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          key: const ValueKey('pay-complete'),
          label: _completeLabel(share),
          variant: AppButtonVariant.primary,
          loading: _paying,
          onPressed: canComplete ? _complete : null,
        ),
        SizedBox(height: t.spacing.xs),
        Text(
          tender == PayTender.cash ? 'The cash drawer opens on Complete.' : 'Check the guest\'s screen before you confirm.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= PosTokens.wideBreakpoint;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(t.spacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      SizedBox(height: t.spacing.md),
                      split,
                      SizedBox(height: t.spacing.md),
                      _PayCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _BillLines(order: order),
                            SizedBox(height: t.spacing.md),
                            toPay,
                            SizedBox(height: t.spacing.md),
                            tip,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: PosTokens.sidePanelWidth + PosTokens.tillTarget,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(0, t.spacing.md, t.spacing.md, t.spacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [tenderColumn, SizedBox(height: t.spacing.sm), completeBlock],
                  ),
                ),
              ),
            ],
          );
        }
        // Phone: the confirm button stays pinned at the bottom, in thumb reach.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(t.spacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    SizedBox(height: t.spacing.md),
                    split,
                    SizedBox(height: t.spacing.md),
                    _PayCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [toPay, SizedBox(height: t.spacing.md), tip],
                      ),
                    ),
                    SizedBox(height: t.spacing.md),
                    tenderColumn,
                  ],
                ),
              ),
            ),
            Container(
              color: context.pos.card,
              padding: EdgeInsets.all(t.spacing.sm),
              child: completeBlock,
            ),
          ],
        );
      },
    );
  }
}

/// A solid card (glass stays on the app chrome only).
class _PayCard extends StatelessWidget {
  const _PayCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: child,
    );
  }
}

class _PayHeader extends StatelessWidget {
  const _PayHeader({required this.order, required this.onBack});

  final OrderView order;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final where = order.table == null ? OrderTypes.label(order.type) : 'Table ${order.table!.name}';
    final facts = [
      'Order ${order.orderNumber}',
      if (order.table != null) order.covers == 1 ? '1 guest' : '${order.covers} guests',
      if (order.waiter != null) order.waiter!.name,
    ];
    return Row(
      children: [
        AppIconButton(icon: Icons.arrow_back, tooltip: 'Back to order', onPressed: onBack),
        SizedBox(width: t.spacing.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pay · $where', style: text.titleLarge, overflow: TextOverflow.ellipsis),
              Text(facts.join(' · '), style: text.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

/// One bill / Equally / By seat / By item, plus the parts stepper, the by-item
/// seat list and the share cards for the split modes.
class _SplitSection extends StatelessWidget {
  const _SplitSection({
    required this.order,
    required this.mode,
    required this.parts,
    required this.shares,
    required this.selected,
    required this.loading,
    required this.error,
    required this.itemSeat,
    required this.onMode,
    required this.onParts,
    required this.onSelect,
    required this.onItemSeat,
  });

  final OrderView order;
  final PayMode mode;
  final int parts;
  final List<SplitShare> shares;
  final int selected;
  final bool loading;
  final String? error;
  final Map<String, int> itemSeat;
  final ValueChanged<PayMode> onMode;
  final ValueChanged<int> onParts;
  final ValueChanged<int> onSelect;
  final ValueChanged<OrderItemView> onItemSeat;

  static const _modes = [
    (PayMode.oneBill, 'One bill', Icons.receipt_long_outlined),
    (PayMode.equal, 'Equally', Icons.call_split),
    (PayMode.bySeat, 'By seat', Icons.event_seat_outlined),
    (PayMode.byItem, 'By item', Icons.checklist),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSegmentedBar(
          key: const ValueKey('pay-split-bar'),
          maxWidth: double.infinity,
          segments: [
            for (final (m, label, icon) in _modes)
              AppSegment(
                key: ValueKey('pay-mode-${m.name}'),
                label: label,
                icon: icon,
                selected: mode == m,
                onTap: () => onMode(m),
              ),
          ],
        ),
        if (mode == PayMode.equal) ...[
          SizedBox(height: t.spacing.md),
          Row(
            children: [
              Expanded(child: Text('Split between', style: text.labelLarge)),
              PosStepper(
                value: parts,
                min: 2,
                max: 8,
                lessTooltip: 'Fewer parts',
                moreTooltip: 'More parts',
                onChanged: onParts,
              ),
            ],
          ),
        ],
        if (mode == PayMode.byItem) ...[
          SizedBox(height: t.spacing.md),
          Text('Tap an item to move it to the next seat.', style: text.bodySmall),
          SizedBox(height: t.spacing.sm),
          for (final item in order.liveItems)
            Padding(
              padding: EdgeInsets.only(bottom: t.spacing.xs),
              child: Material(
                color: pos.card,
                borderRadius: BorderRadius.circular(t.radius.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(t.radius.md),
                  onTap: () => onItemSeat(item),
                  child: Container(
                    constraints: BoxConstraints(minHeight: PosTokens.tillTarget),
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                    child: Row(
                      children: [
                        Expanded(child: Text(item.name, style: text.bodyMedium)),
                        StatusBadge(label: 'Seat ${itemSeat[item.id] ?? 1}', tone: StatusTone.neutral),
                        SizedBox(width: t.spacing.sm),
                        Text(formatWire(item.total, alwaysPaise: true), style: text.labelLarge),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
        if (mode != PayMode.oneBill) ...[
          SizedBox(height: t.spacing.md),
          if (loading)
            Center(
              child: Padding(padding: EdgeInsets.all(t.spacing.md), child: const CircularProgressIndicator()),
            )
          else if (error != null)
            InlineAlert(message: error!)
          else if (shares.isEmpty)
            const EmptyState(title: 'Nothing to pay', message: 'The bill is already settled.')
          else
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                for (var i = 0; i < shares.length; i++)
                  _ShareChip(share: shares[i], selected: i == selected, onTap: () => onSelect(i)),
              ],
            ),
        ],
      ],
    );
  }
}

/// One share of a split bill: label, due, and Paid / Due with an icon.
class _ShareChip extends StatelessWidget {
  const _ShareChip({required this.share, required this.selected, required this.onTap});

  final SplitShare share;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final settled = share.isSettled;
    return Semantics(
      button: true,
      selected: selected,
      label: '${share.label}, due ${formatWire(share.due)}${settled ? ', paid' : ''}',
      excludeSemantics: true,
      child: Material(
        color: selected ? ext.accentSubtle : pos.card,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(t.radius.md),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: PosTokens.tillTarget, minWidth: PosTokens.tillTarget * 2.5),
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(
                color: selected ? t.color.border.accent : pos.cardBorder,
                width: selected ? t.borderWidth.thick : t.borderWidth.hairline,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(share.label, style: text.labelLarge),
                SizedBox(height: t.spacing.xs / 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(formatWire(share.due), style: text.bodyMedium),
                    SizedBox(width: t.spacing.sm),
                    settled
                        ? const StatusBadge(label: 'Paid', tone: StatusTone.success)
                        : const StatusBadge(label: 'Due', tone: StatusTone.warning),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The bill's lines (tablet and web, left column).
class _BillLines extends StatelessWidget {
  const _BillLines({required this.order});

  final OrderView order;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bill', style: text.labelLarge),
        SizedBox(height: t.spacing.sm),
        for (final item in order.liveItems)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs / 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      '${item.quantity} × ${item.name}',
                      if (item.variantName != null && item.variantName!.isNotEmpty) item.variantName!,
                    ].join(' · '),
                    style: text.bodyMedium,
                  ),
                ),
                Text(formatWire(item.total, alwaysPaise: true), style: text.labelLarge),
              ],
            ),
          ),
      ],
    );
  }
}

/// Subtotal, tax and the big "To pay" for the selected share, in a sunk box.
class _ToPayBox extends StatelessWidget {
  const _ToPayBox({required this.order, required this.share, required this.mode, required this.plan});

  final OrderView order;
  final SplitShare? share;
  final PayMode mode;
  final TenderPlan plan;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final totals = order.totals;
    final taxNames = {for (final line in totals.taxBreakdown) line.name}.join(' · ');
    Widget row(String label, String value, {bool strong = false}) => Padding(
          padding: EdgeInsets.symmetric(vertical: t.spacing.xs / 2),
          child: Row(
            children: [
              Expanded(child: Text(label, style: strong ? text.titleLarge : text.bodySmall)),
              Text(value, style: strong ? text.titleLarge : text.bodySmall),
            ],
          ),
        );
    final s = share;
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(color: pos.sunk, borderRadius: BorderRadius.circular(t.radius.md)),
      child: Column(
        children: [
          if (mode == PayMode.oneBill) ...[
            row('Subtotal', formatWire(totals.subtotal, alwaysPaise: true)),
            if (totals.discountTotal != '0.00') row('Discount', '−${formatWire(totals.discountTotal, alwaysPaise: true)}'),
            if (totals.serviceCharge != '0.00') row('Service charge', formatWire(totals.serviceCharge, alwaysPaise: true)),
            row(taxNames.isEmpty ? 'Tax' : taxNames, formatWire(totals.taxTotal, alwaysPaise: true)),
            if (totals.paidValue > 0) row('Paid so far', formatWire(totals.paid, alwaysPaise: true)),
          ] else if (s != null)
            row('${s.label} · paid so far', formatWire(s.paid, alwaysPaise: true)),
          if (plan.tip > 0) row('Tip', formatRupees(plan.tip, alwaysPaise: true)),
          SizedBox(height: t.spacing.xs),
          row(
            s == null ? 'Nothing to pay' : 'To pay',
            formatRupees(plan.due + plan.tip, alwaysPaise: true),
            strong: true,
          ),
        ],
      ),
    );
  }
}

/// None / 5% / 10% / ✎ as one bar; ✎ shows the amount field.
class _TipBar extends StatelessWidget {
  const _TipBar({required this.choice, required this.customTip, required this.onTip, required this.onChanged});

  final String choice;
  final TextEditingController customTip;
  final ValueChanged<String> onTip;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Tip', style: text.labelLarge),
            SizedBox(width: t.spacing.md),
            Expanded(
              child: AppSegmentedBar(
                key: const ValueKey('pay-tip-bar'),
                minSegmentWidth: PosTokens.tillTarget,
                segments: [
                  AppSegment(key: const ValueKey('pay-tip-none'), label: 'None', selected: choice == 'none', onTap: () => onTip('none')),
                  AppSegment(key: const ValueKey('pay-tip-5'), label: '5%', selected: choice == '5', onTap: () => onTip('5')),
                  AppSegment(key: const ValueKey('pay-tip-10'), label: '10%', selected: choice == '10', onTap: () => onTip('10')),
                  AppSegment(
                    key: const ValueKey('pay-tip-custom'),
                    label: 'Other',
                    icon: Icons.edit_outlined,
                    selected: choice == 'custom',
                    onTap: () => onTip('custom'),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (choice == 'custom') ...[
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('pay-tip-amount'),
            label: 'Tip amount (₹)',
            controller: customTip,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onChanged(),
          ),
        ],
      ],
    );
  }
}

/// UPI, Cash, Card as three 76 px tiles. UPI first (India: most bills).
class _TenderTiles extends StatelessWidget {
  const _TenderTiles({required this.selected, required this.offline, required this.onSelect});

  final PayTender selected;
  final bool offline;
  final ValueChanged<PayTender> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const tiles = [
      (PayTender.upi, 'UPI', Icons.qr_code_2),
      (PayTender.cash, 'Cash', Icons.payments_outlined),
      (PayTender.card, 'Card', Icons.credit_card),
    ];
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) SizedBox(width: t.spacing.sm),
          Expanded(
            child: _TenderTile(
              key: ValueKey('pay-tender-${tiles[i].$1.name}'),
              label: tiles[i].$2,
              icon: tiles[i].$3,
              selected: selected == tiles[i].$1,
              // UPI needs the internet to confirm; cash still works offline.
              note: offline && tiles[i].$1 == PayTender.upi ? 'Needs internet' : null,
              onTap: offline && tiles[i].$1 == PayTender.upi ? null : () => onSelect(tiles[i].$1),
            ),
          ),
        ],
      ],
    );
  }
}

class _TenderTile extends StatelessWidget {
  const _TenderTile({super.key, required this.label, required this.icon, required this.selected, this.note, this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final fg = selected ? ext.onAccentSubtle : t.color.content.primary;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: note == null ? label : '$label, $note',
      excludeSemantics: true,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Material(
          color: selected ? ext.accentSubtle : pos.card,
          borderRadius: BorderRadius.circular(t.radius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(t.radius.md),
            onTap: onTap,
            child: Container(
              height: PosTokens.tenderTile,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(t.radius.md),
                border: Border.all(
                  color: selected ? t.color.border.accent : pos.cardBorder,
                  width: selected ? t.borderWidth.thick : t.borderWidth.hairline,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: fg, size: t.typography.title.size + t.spacing.xs),
                      SizedBox(width: t.spacing.sm),
                      Flexible(
                        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleLarge?.copyWith(color: fg)),
                      ),
                    ],
                  ),
                  if (note != null) Text(note!, style: text.labelSmall),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The UPI QR with the amount, payee and UPI ID, and the hand-typed reference
/// fallback. Phase 1 (static UPI ID): the cashier confirms after seeing the
/// guest's success screen. Phase 2 (gateway) will complete on the callback.
class _UpiPanel extends StatelessWidget {
  const _UpiPanel({
    required this.settings,
    required this.order,
    required this.amount,
    required this.showRef,
    required this.refController,
    required this.onShowRef,
  });

  final PosSettings settings;
  final OrderView order;
  final double amount;
  final bool showRef;
  final TextEditingController refController;
  final VoidCallback onShowRef;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final upiId = settings.upiId;
    final payee = settings.upiPayeeName;
    final refField = showRef
        ? Padding(
            padding: EdgeInsets.only(top: t.spacing.sm),
            child: AppTextField(key: const ValueKey('pay-upi-ref'), label: 'UPI reference (optional)', controller: refController),
          )
        : Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('pay-upi-ref-toggle'),
              label: 'Enter UPI reference by hand',
              icon: Icons.edit_note,
              variant: AppButtonVariant.ghost,
              onPressed: onShowRef,
            ),
          );

    if (upiId == null || upiId.isEmpty) {
      return _PayCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(formatRupees(amount, alwaysPaise: true), style: PosTokens.heroAmount(t)),
            SizedBox(height: t.spacing.sm),
            const InlineAlert(
              message: 'No UPI ID set for this outlet, so there is no QR. '
                  'A manager can add it in Settings → Tax, invoice & payments → Invoice & UPI.',
              tone: StatusTone.info,
            ),
            refField,
          ],
        ),
      );
    }

    final uri = upiPayUri(
      upiId: upiId,
      payeeName: payee,
      amount: amount,
      note: 'Order ${order.orderNumber}',
    );
    final qr = Container(
      key: const ValueKey('pay-upi-qr'),
      // QR on white with a quiet zone in dark mode too, or phone cameras miss it.
      // White is the QR standard, not a theme colour.
      color: const Color(0xFFFFFFFF),
      padding: EdgeInsets.all(t.spacing.sm),
      child: QrImageView(
        data: uri,
        size: PosTokens.qrSize - t.spacing.sm * 2,
        backgroundColor: const Color(0xFFFFFFFF),
        semanticsLabel: 'UPI QR for ${formatRupees(amount, alwaysPaise: true)}',
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Scan with any UPI app', style: text.bodySmall),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(formatRupees(amount, alwaysPaise: true), style: PosTokens.heroAmount(t)),
        ),
        Text([if (payee != null && payee.isNotEmpty) payee, 'UPI ID $upiId'].join(' · '), style: text.bodySmall),
        SizedBox(height: t.spacing.sm),
        Row(
          children: [
            SizedBox.square(
              dimension: t.typography.body.size,
              child: CircularProgressIndicator(strokeWidth: t.borderWidth.thick),
            ),
            SizedBox(width: t.spacing.sm),
            Expanded(
              child: Text(
                'Waiting for the guest. Confirm when their app shows success.',
                style: text.bodyMedium,
              ),
            ),
          ],
        ),
      ],
    );
    return _PayCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth >= PosTokens.qrSize * 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (side)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [qr, SizedBox(width: t.spacing.md), Expanded(child: details)],
                )
              else ...[
                Center(child: qr),
                SizedBox(height: t.spacing.md),
                details,
              ],
              SizedBox(height: t.spacing.sm),
              refField,
            ],
          );
        },
      ),
    );
  }
}

/// Quick notes (₹500, ₹1,000, ₹2,000, Exact), the keypad and the change to give.
class _CashPanel extends StatelessWidget {
  const _CashPanel({
    required this.cash,
    required this.plan,
    required this.onKey,
    required this.onQuick,
    required this.onExact,
  });

  final String cash;
  final TenderPlan plan;
  final ValueChanged<String> onKey;
  final ValueChanged<int> onQuick;
  final VoidCallback onExact;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '00', '0', '⌫'];
    Widget amountRow(String label, String value, {bool strong = false}) => Row(
          children: [
            Expanded(child: Text(label, style: strong ? text.titleLarge : text.bodyMedium)),
            Text(value, style: strong ? text.titleLarge : text.bodyMedium),
          ],
        );
    return _PayCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          amountRow('Received', cash.isEmpty ? '—' : formatRupees(parseRupeeInput(cash), alwaysPaise: true), strong: true),
          if (plan.changeToGive > 0) amountRow('Change to give', formatRupees(plan.changeToGive, alwaysPaise: true), strong: true),
          if (!plan.isCovered && plan.due > 0) amountRow('Still to pay', formatRupees(plan.remaining, alwaysPaise: true)),
          SizedBox(height: t.spacing.md),
          Row(
            children: [
              for (final q in quickCashAmounts) ...[
                Expanded(
                  child: AppButton(label: formatRupees(q), onPressed: () => onQuick(q)),
                ),
                SizedBox(width: t.spacing.sm),
              ],
              Expanded(child: AppButton(label: 'Exact', variant: AppButtonVariant.soft, onPressed: onExact)),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: t.spacing.sm,
            crossAxisSpacing: t.spacing.sm,
            childAspectRatio: 2.2,
            children: [
              for (final k in keys)
                Material(
                  color: pos.sunk,
                  borderRadius: BorderRadius.circular(t.radius.md),
                  child: InkWell(
                    key: ValueKey('pay-key-$k'),
                    borderRadius: BorderRadius.circular(t.radius.md),
                    onTap: () => onKey(k),
                    child: Center(child: Text(k, style: text.titleLarge)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardPanel extends StatelessWidget {
  const _CardPanel({required this.amount});

  final double amount;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return _PayCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Charge on the card terminal', style: text.bodySmall),
          Text(formatRupees(amount, alwaysPaise: true), style: PosTokens.heroAmount(t)),
          SizedBox(height: t.spacing.xs),
          Text('Complete here once the terminal shows approved.', style: text.bodyMedium),
        ],
      ),
    );
  }
}
