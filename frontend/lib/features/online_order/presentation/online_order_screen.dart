import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/theme/glass.dart';
import '../../../core/ui/ui.dart';
import '../../guest/presentation/guest_theme.dart';
import '../application/online_order_controllers.dart';
import '../data/online_order_models.dart';
import 'online_order_cart_sheet.dart';
import 'online_order_checkout.dart';
import 'online_order_item_sheet.dart';
import 'online_order_widgets.dart';

/// Own online ordering page at `/o/:outletCode`: no login, outside the staff
/// shell. Header with open / closed and the pickup / delivery toggle, category
/// chips, the menu (two columns from 900 px), a floating cart bar, the cart
/// sheet and checkout. After placing it opens `/o/s/:publicToken`.
class OnlineOrderScreen extends ConsumerWidget {
  const OnlineOrderScreen({super.key, required this.outletCode, this.onPlaced});

  final String outletCode;

  /// Called with the new `publicToken`. Default: go to `/o/s/:publicToken`.
  final void Function(BuildContext context, String publicToken)? onPlaced;

  static void _goTracking(BuildContext context, String token) => context.go('/o/s/$token');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menu = ref.watch(onlineOrderMenuProvider(outletCode));
    return menu.when(
      loading: () => const OrderFrame(
        child: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (e, _) {
        final l = context.ordL10n;
        final err = ApiError.from(e);
        if (err.code == 'ONLINE_ORDERING_OFF' || err.status == 404) {
          return OrderFrame(
            child: PublicNotice(
              key: const Key('ord-off'),
              icon: Icons.storefront_outlined,
              title: l.ord_off_title,
              body: l.ord_off_body,
            ),
          );
        }
        return OrderFrame(
          child: PublicNotice(
            key: const Key('ord-load-failed'),
            icon: Icons.error_outline,
            tone: StatusTone.danger,
            title: err.isNetwork ? l.ord_err_network : l.ord_err_generic,
            action: AppButton(
              key: const Key('ord-retry'),
              label: l.ord_retry,
              icon: Icons.refresh,
              onPressed: () => ref.invalidate(onlineOrderMenuProvider(outletCode)),
            ),
          ),
        );
      },
      data: (m) => _MenuView(outletCode: outletCode, menu: m, onPlaced: onPlaced ?? _goTracking),
    );
  }
}

class _MenuView extends ConsumerStatefulWidget {
  const _MenuView({required this.outletCode, required this.menu, required this.onPlaced});

  final String outletCode;
  final OrderMenu menu;
  final void Function(BuildContext context, String publicToken) onPlaced;

  @override
  ConsumerState<_MenuView> createState() => _MenuViewState();
}

class _MenuViewState extends ConsumerState<_MenuView> {
  final Map<String, GlobalKey> _sections = {};
  String? _selectedCat;

  OrderCartController get _cart => ref.read(onlineOrderCartProvider(widget.outletCode).notifier);

  @override
  void initState() {
    super.initState();
    // Start on delivery when the outlet does not offer pickup.
    if (!widget.menu.pickup && widget.menu.delivery) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _cart.setMode(OrderModes.delivery);
      });
    }
  }

  bool get _orderable => widget.menu.open.open;

  Future<void> _add(OrderItem item) async {
    if (!_orderable || !item.available) return;
    if (item.simple) {
      _cart.add(CartLine(
        productId: item.productId,
        name: item.name,
        foodType: item.foodType,
        unitPrice: num.parse(item.price),
      ));
      return;
    }
    final line = await showModalBottomSheet<CartLine>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => GuestThemeScope(child: OrderItemSheet(item: item)),
    );
    if (line != null && mounted) _cart.add(line);
  }

  Future<void> _openCart() async {
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) =>
          GuestThemeScope(child: OrderCartSheet(outletCode: widget.outletCode, menu: widget.menu)),
    );
    if (go != true || !mounted) return;
    await _checkout();
  }

  Future<void> _checkout() async {
    final token = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => OnlineCheckoutPage(outletCode: widget.outletCode, menu: widget.menu),
      ),
    );
    if (token != null && mounted) widget.onPlaced(context, token);
  }

  void _jump(String categoryId) {
    setState(() => _selectedCat = categoryId);
    final ctx = _sections[categoryId]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = widget.menu;
    final cart = ref.watch(onlineOrderCartProvider(widget.outletCode));
    final categories = [for (final c in menu.categories) if (c.items.isNotEmpty) c];
    return GuestThemeScope(
      child: Builder(builder: (context) {
        final t = context.tokens;
        final l = context.ordL10n;
        return Scaffold(
          backgroundColor: t.color.background.canvas,
          body: SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 900;
              final maxW = wide ? 1000.0 : 640.0;
              final side = box.maxWidth >= GuestTokens.orderPanelBreakpoint;
              if (side) {
                // Wide screens: the menu and "Your order" side by side.
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(t.spacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Header(menu: menu, mode: cart.mode, onMode: _cart.setMode),
                          SizedBox(height: t.spacing.md),
                          if (categories.length > 1) ...[
                            Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: [
                              for (final c in categories)
                                OrderPill(
                                  key: Key('ord-cat-${c.id}'),
                                  label: '${c.name}  ${c.items.length}',
                                  selected: c.id == (_selectedCat ?? categories.first.id),
                                  onTap: () => _jump(c.id),
                                ),
                            ]),
                            SizedBox(height: t.spacing.md),
                          ],
                          if (categories.isEmpty)
                            PublicNotice(
                              key: const Key('ord-empty'),
                              icon: Icons.restaurant_menu,
                              title: l.ord_empty_title,
                              body: l.ord_empty_body,
                            ),
                          for (final c in categories)
                            _Section(
                              key: _sections.putIfAbsent(c.id, () => GlobalKey()),
                              category: c,
                              wide: true,
                              orderable: _orderable,
                              inCart: _cart.qtyOfProduct,
                              onAdd: _add,
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: GuestTokens.orderPanelWidth,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(0, t.spacing.md, t.spacing.md, t.spacing.md),
                      child: _OrderPanel(cart: cart, onCheckout: _checkout, onEdit: _openCart),
                    ),
                  ),
                ]);
              }
              return Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxW),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.md, 110),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Header(menu: menu, mode: cart.mode, onMode: _cart.setMode),
                              SizedBox(height: t.spacing.md),
                              if (categories.length > 1) ...[
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final c in categories)
                                        Padding(
                                          padding: EdgeInsets.only(right: t.spacing.sm),
                                          child: OrderPill(
                                            key: Key('ord-cat-${c.id}'),
                                            label: '${c.name}  ${c.items.length}',
                                            selected: c.id == (_selectedCat ?? categories.first.id),
                                            onTap: () => _jump(c.id),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                SizedBox(height: t.spacing.md),
                              ],
                              if (categories.isEmpty)
                                PublicNotice(
                                  key: const Key('ord-empty'),
                                  icon: Icons.restaurant_menu,
                                  title: l.ord_empty_title,
                                  body: l.ord_empty_body,
                                ),
                              for (final c in categories)
                                _Section(
                                  key: _sections.putIfAbsent(c.id, () => GlobalKey()),
                                  category: c,
                                  wide: wide,
                                  orderable: _orderable,
                                  inCart: _cart.qtyOfProduct,
                                  onAdd: _add,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (cart.count > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxW),
                          child: Padding(
                            padding: EdgeInsets.all(t.spacing.md),
                            child: _CartBar(cart: cart, onTap: _openCart),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }),
          ),
        );
      }),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.menu, required this.mode, required this.onMode});

  final OrderMenu menu;
  final String mode;
  final ValueChanged<String> onMode;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.ordL10n;
    final secondary = publicText(context, t.typography.caption, t.color.content.secondary);
    final delivery = mode == OrderModes.delivery;
    final minutes = delivery ? menu.deliveryMinutes : menu.prepMinutes;
    final info = <String>[
      if (num.parse(menu.minOrder) > 0) l.ord_info_min_order(ordMoney(menu.minOrder)),
      if (delivery && num.parse(menu.deliveryFee) > 0)
        menu.freeDeliveryAbove != null
            ? l.ord_info_delivery_free_above(ordMoney(menu.deliveryFee), ordMoney(menu.freeDeliveryAbove))
            : l.ord_info_delivery_fee(ordMoney(menu.deliveryFee)),
      if (minutes > 0) l.ord_info_minutes(minutes),
    ];
    return PublicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            menu.outlet.name,
            key: const Key('ord-outlet-name'),
            style: publicText(context, t.typography.display, t.color.content.primary,
                display: true, size: 28),
          ),
          if (menu.outlet.address.isNotEmpty) ...[
            SizedBox(height: t.spacing.xs),
            Text(menu.outlet.address, style: secondary),
          ],
          SizedBox(height: t.spacing.sm),
          if (menu.open.open)
            Row(
              key: const Key('ord-open'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 10, color: t.color.background.success),
                SizedBox(width: t.spacing.xs),
                Text(
                  l.ord_open_now,
                  style: publicText(context, t.typography.label, t.color.background.success,
                      weight: FontWeight.w700),
                ),
              ],
            )
          else
            InlineAlert(
              key: const Key('ord-closed'),
              message: orderClosedText(l, menu.open),
              tone: StatusTone.warning,
            ),
          if (info.isNotEmpty) ...[
            SizedBox(height: t.spacing.sm),
            Text(info.join(' · '), key: const Key('ord-info'), style: secondary),
          ],
          SizedBox(height: t.spacing.md),
          AppSegmentedBar(
            key: const Key('ord-mode'),
            segments: [
              AppSegment(
                key: const Key('ord-mode-delivery'),
                label: l.ord_mode_delivery,
                icon: Icons.delivery_dining_outlined,
                selected: mode == OrderModes.delivery,
                onTap: menu.delivery ? () => onMode(OrderModes.delivery) : null,
              ),
              AppSegment(
                key: const Key('ord-mode-pickup'),
                label: l.ord_mode_pickup,
                icon: Icons.storefront_outlined,
                selected: mode == OrderModes.pickup,
                onTap: menu.pickup ? () => onMode(OrderModes.pickup) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.category,
    required this.wide,
    required this.orderable,
    required this.inCart,
    required this.onAdd,
  });

  final OrderCategory category;
  final bool wide;
  final bool orderable;
  final int Function(String productId) inCart;
  final void Function(OrderItem item) onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final gap = t.spacing.md;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            category.name,
            key: Key('ord-section-${category.id}'),
            style: publicText(context, t.typography.title, t.color.content.primary, display: true),
          ),
          SizedBox(height: t.spacing.sm),
          LayoutBuilder(builder: (context, box) {
            final colW = wide ? (box.maxWidth - gap) / 2 : box.maxWidth;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final item in category.items)
                  SizedBox(
                    width: colW,
                    child: _ItemCard(
                      item: item,
                      orderable: orderable,
                      inCart: inCart(item.productId),
                      onAdd: () => onAdd(item),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.orderable,
    required this.inCart,
    required this.onAdd,
  });

  final OrderItem item;
  final bool orderable;
  final int inCart;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.ordL10n;
    final canAdd = orderable && item.available;
    final price = item.variants.isEmpty
        ? ordMoney(item.price)
        : l.ord_from_price(ordMoney(item.variants.map((v) => num.parse(v.price)).reduce((a, b) => a < b ? a : b)));
    return Opacity(
      opacity: item.available ? 1 : 0.55,
      child: Material(
        key: Key('ord-item-${item.productId}'),
        color: t.color.background.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radius.lg),
          side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(t.radius.lg),
          onTap: canAdd ? onAdd : null,
          child: Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.foodType != FoodType.none) ...[
                        FoodDot(type: item.foodType),
                        SizedBox(height: t.spacing.xs),
                      ],
                      Text(
                        item.name,
                        style: publicText(context, t.typography.title, t.color.content.primary,
                            weight: FontWeight.w700),
                      ),
                      SizedBox(height: t.spacing.xs / 2),
                      Text(
                        price,
                        style: publicText(context, t.typography.body, t.color.content.primary,
                            weight: FontWeight.w700),
                      ),
                      if (item.description.isNotEmpty) ...[
                        SizedBox(height: t.spacing.xs),
                        Text(
                          item.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: publicText(context, t.typography.caption, t.color.content.secondary),
                        ),
                      ],
                      if (!item.available) ...[
                        SizedBox(height: t.spacing.xs),
                        Text(
                          l.ord_sold_out,
                          key: Key('ord-soldout-${item.productId}'),
                          style: publicText(context, t.typography.caption, t.color.content.danger,
                              weight: FontWeight.w700),
                        ),
                      ] else if (inCart > 0) ...[
                        SizedBox(height: t.spacing.xs),
                        Text(
                          l.ord_in_cart(inCart),
                          key: Key('ord-incart-${item.productId}'),
                          style: publicText(context, t.typography.caption, t.color.background.success,
                              weight: FontWeight.w700),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: t.spacing.md),
                SizedBox(
                  width: GuestTokens.dishPhoto,
                  height: GuestTokens.dishPhoto + t.spacing.md,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      _Thumb(item: item),
                      if (item.available)
                        Positioned(
                          left: t.spacing.sm,
                          right: t.spacing.sm,
                          bottom: 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: t.solid(t.color.background.surface),
                              borderRadius: BorderRadius.circular(t.radius.md),
                            ),
                            child: AppButton(
                              key: Key('ord-add-${item.productId}'),
                              label: l.ord_add.toUpperCase(),
                              size: AppControlSize.sm,
                              variant: AppButtonVariant.soft,
                              onPressed: canAdd ? onAdd : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget letter() => Container(
          color: context.ext.accentSubtle,
          alignment: Alignment.center,
          child: Text(
            item.name.isEmpty ? '?' : item.name.substring(0, 1).toUpperCase(),
            style: publicText(context, t.typography.display, context.ext.onAccentSubtle, display: true),
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(t.radius.md),
      child: SizedBox(
        width: GuestTokens.dishPhoto,
        height: GuestTokens.dishPhoto,
        child: item.imageUrl == null
            ? letter()
            : Image.network(
                item.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => letter(),
              ),
      ),
    );
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar({required this.cart, required this.onTap});

  final OrderCartState cart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.ordL10n;
    final fg = t.color.content.onAccent;
    final total = cart.quote != null && !cart.quoting ? ordMoney(cart.quote!.total) : ordMoney(cart.estimate);
    return Material(
      key: const Key('ord-cart-bar'),
      color: t.color.background.accent,
      elevation: 4,
      borderRadius: BorderRadius.circular(t.radius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radius.lg),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.md),
          child: Row(
            children: [
              Icon(Icons.shopping_bag_outlined, color: fg),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: Text(
                  l.ord_cart_bar_items(cart.count),
                  key: const Key('ord-cart-count'),
                  style: publicText(context, t.typography.body, fg, weight: FontWeight.w700),
                ),
              ),
              Text(
                total,
                key: const Key('ord-cart-bar-total'),
                style: publicText(context, t.typography.body, fg, weight: FontWeight.w700),
              ),
              SizedBox(width: t.spacing.sm),
              Text(l.ord_view_cart, style: publicText(context, t.typography.body, fg)),
              Icon(Icons.chevron_right, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wide screens: the cart beside the menu, always in view.
class _OrderPanel extends StatelessWidget {
  const _OrderPanel({required this.cart, required this.onCheckout, required this.onEdit});

  final OrderCartState cart;
  final VoidCallback onCheckout;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.ordL10n;
    final primary = t.color.content.primary;
    final total = cart.quote != null && !cart.quoting ? ordMoney(cart.quote!.total) : ordMoney(cart.estimate);
    return PublicCard(
      key: const Key('ord-side-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(l.ord_cart_title,
                  style: publicText(context, t.typography.title, primary, display: true)),
            ),
            if (cart.count > 0)
              AppButton(
                key: const Key('ord-side-edit'),
                label: 'Edit',
                size: AppControlSize.sm,
                variant: AppButtonVariant.ghost,
                onPressed: onEdit,
              ),
          ]),
          SizedBox(height: t.spacing.sm),
          if (cart.count == 0)
            Text(l.ord_cart_empty,
                style: publicText(context, t.typography.body, t.color.content.secondary))
          else ...[
            for (final line in cart.lines)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                child: Row(children: [
                  FoodDot(type: line.foodType, size: GuestTokens.foodMark),
                  SizedBox(width: t.spacing.sm),
                  Expanded(
                    child: Text(line.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: publicText(context, t.typography.label, primary)),
                  ),
                  Text('× ${line.qty}',
                      style: publicText(context, t.typography.caption, t.color.content.secondary)),
                  SizedBox(width: t.spacing.md),
                  Text(ordMoney(line.lineTotal),
                      style: publicText(context, t.typography.label, primary, weight: FontWeight.w600)),
                ]),
              ),
            Divider(height: t.spacing.lg, color: t.color.border.standard),
            Row(children: [
              Expanded(
                child: Text(l.ord_total,
                    style: publicText(context, t.typography.body, primary, weight: FontWeight.w700)),
              ),
              Text(total,
                  key: const Key('ord-side-total'),
                  style: publicText(context, t.typography.body, primary, weight: FontWeight.w800)),
            ]),
            SizedBox(height: t.spacing.md),
            AppButton(
              key: const Key('ord-side-checkout'),
              label: l.ord_checkout,
              icon: Icons.arrow_forward,
              variant: AppButtonVariant.primary,
              onPressed: onCheckout,
            ),
          ],
        ],
      ),
    );
  }
}
