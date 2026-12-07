import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../guest/presentation/guest_theme.dart';
import '../../queue/presentation/public/public_widgets.dart' show publicText;
import '../data/online_order_models.dart';

export '../../queue/presentation/public/public_widgets.dart' show PublicCard, PublicNotice, publicText;

/// Every string on these pages comes from the ARB files (`ord_` keys).
extension OrderL10nContext on BuildContext {
  AppLocalizations get ordL10n => AppLocalizations.of(this);
}

/// Light, phone-first frame for the ordering pages: one centred column up to
/// [maxWidth], scrolls when the keyboard is up. Used by tracking and the
/// notices. The menu has its own wider layout.
class OrderFrame extends StatelessWidget {
  const OrderFrame({super.key, this.title, this.subtitle, required this.child, this.maxWidth = 640});

  final String? title;
  final String? subtitle;
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => GuestThemeScope(
        child: Builder(builder: (context) {
          final t = context.tokens;
          return Scaffold(
            backgroundColor: t.color.background.canvas,
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(t.spacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (title != null && title!.isNotEmpty)
                          Text(
                            title!,
                            style: publicText(context, t.typography.display, t.color.content.primary,
                                display: true, size: 28),
                          ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          SizedBox(height: t.spacing.xs),
                          Text(
                            subtitle!,
                            style: publicText(context, t.typography.body, t.color.content.secondary),
                          ),
                        ],
                        if (title != null || subtitle != null) SizedBox(height: t.spacing.lg),
                        child,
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

/// The veg / non-veg / egg mark: a square outline with a filled dot.
class FoodDot extends StatelessWidget {
  const FoodDot({super.key, required this.type, this.size = 16});

  final FoodType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (type == FoodType.none) return SizedBox(width: size, height: size);
    final t = context.tokens;
    final color = switch (type) {
      FoodType.veg => t.color.background.success,
      FoodType.nonVeg => t.color.background.danger,
      _ => t.color.background.warning,
    };
    final label = switch (type) {
      FoodType.veg => context.ordL10n.ord_food_veg,
      FoodType.nonVeg => context.ordL10n.ord_food_non_veg,
      _ => context.ordL10n.ord_food_egg,
    };
    return Semantics(
      label: label,
      child: Container(
        key: Key('ord-dot-${type.name}'),
        width: size,
        height: size,
        padding: EdgeInsets.all(size / 4.5),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.5),
          borderRadius: BorderRadius.circular(3),
        ),
        child: DecoratedBox(decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      ),
    );
  }
}

/// A rounded pill used for category chips, slots, mode toggle and payment.
class OrderPill extends StatelessWidget {
  const OrderPill({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = selected ? t.color.content.onAccent : t.color.content.primary;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: selected ? t.color.background.accent : t.color.background.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? t.color.background.accent : t.color.border.strong,
            width: t.borderWidth.hairline,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 16, color: fg), SizedBox(width: t.spacing.xs)],
                Flexible(
                  child: Text(
                    label,
                    style: publicText(context, t.typography.label, fg, weight: FontWeight.w600),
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

/// "- 2 +" quantity control.
class OrderStepper extends StatelessWidget {
  const OrderStepper({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 99,
  });

  /// Keys are `<prefix>-dec`, `<prefix>-inc` and `<prefix>-qty`.
  final String keyPrefix;
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget btn(String suffix, IconData icon, String tip, VoidCallback? onTap) => Semantics(
          button: true,
          label: tip,
          child: Material(
            color: t.color.background.accent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              key: Key('$keyPrefix-$suffix'),
              borderRadius: BorderRadius.circular(8),
              onTap: onTap,
              child: SizedBox(
                width: 34,
                height: 34,
                child: Icon(icon, size: 18, color: t.color.content.onAccent),
              ),
            ),
          ),
        );
    final l = context.ordL10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn('dec', Icons.remove, l.ord_qty_less, value > min ? () => onChanged(value - 1) : null),
        SizedBox(
          width: 36,
          child: Text(
            '$value',
            key: Key('$keyPrefix-qty'),
            textAlign: TextAlign.center,
            style: publicText(context, t.typography.body, t.color.content.primary, weight: FontWeight.w700),
          ),
        ),
        btn('inc', Icons.add, l.ord_qty_more, value < max ? () => onChanged(value + 1) : null),
      ],
    );
  }
}

/// One label and amount line.
class OrderAmountRow extends StatelessWidget {
  const OrderAmountRow({super.key, required this.label, required this.amount, this.strong = false, this.amountKey});

  final String label;
  final String amount;
  final bool strong;

  /// Key of the amount text, for tests.
  final Key? amountKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = publicText(
      context,
      t.typography.body,
      strong ? t.color.content.primary : t.color.content.secondary,
      weight: strong ? FontWeight.w700 : null,
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs / 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: style)),
          SizedBox(width: t.spacing.md),
          Text(amount, key: amountKey, style: style),
        ],
      ),
    );
  }
}

/// Text for a quote error code. [pincode] is what the customer typed.
String orderQuoteErrorText(AppLocalizations l, String code, {required String minOrder, String pincode = ''}) =>
    switch (code) {
      QuoteErrors.minOrder => l.ord_err_min_order(ordMoney(minOrder)),
      QuoteErrors.pincode => l.ord_err_pincode(pincode),
      QuoteErrors.deliveryOff => l.ord_err_delivery_off,
      QuoteErrors.pickupOff => l.ord_err_pickup_off,
      _ => l.ord_err_quote_other,
    };

/// "Opens at 11:00 am" or the paused text, for a closed outlet.
String orderClosedText(AppLocalizations l, OrderOpen open) {
  if (open.reason == 'PAUSED') return l.ord_closed_paused;
  final at = open.opensAt;
  return (at == null || at.isEmpty) ? l.ord_closed_title : l.ord_closed_opens_at(ordClockText(at));
}
