import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import 'accounting_l10n.dart';

/// Tables need about this much room; below it the lists become cards.
const accTableMinWidth = 1000.0;

/// Rupees with the board's minus sign: `−₹330`.
String accRupees(num v, {bool paise = false}) =>
    v < 0 ? '−${formatRupees(-v, alwaysPaise: paise)}' : formatRupees(v, alwaysPaise: paise);

/// An API money string as rupees; a dash when there is none.
String accWire(String? wire, {bool paise = false}) =>
    wire == null ? '—' : accRupees(num.tryParse(wire) ?? 0, paise: paise);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "20 Nov" from `YYYY-MM-DD`; empty when it is not a date.
String accDate(String? wire) {
  final d = wireToDate(wire);
  return d == null ? '' : '${d.day} ${_months[d.month - 1]}';
}

/// "Fri 20 Nov" from `YYYY-MM-DD`.
String accDayTitle(String? wire) {
  final d = wireToDate(wire);
  return d == null ? '' : '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
}

/// A label with its value on one line.
class AccKeyValue extends StatelessWidget {
  const AccKeyValue({super.key, required this.label, required this.value, this.strong = false, this.valueKey});

  final String label;
  final String value;
  final bool strong;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = TextStyle(
      fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
      color: strong ? t.color.content.primary : t.color.content.secondary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          SizedBox(width: t.spacing.sm),
          Flexible(child: Text(value, key: valueKey, textAlign: TextAlign.end, style: style)),
        ],
      ),
    );
  }
}

/// Ageing buckets as a wrapping strip of small tiles.
class AccAgeingStrip extends StatelessWidget {
  const AccAgeingStrip({super.key, required this.ageing, this.keyPrefix = 'acc-age'});

  final BillAgeing ageing;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final items = [
      ('current', l.acc_age_current, ageing.current),
      ('d1', l.acc_age_1_30, ageing.d1to30),
      ('d31', l.acc_age_31_60, ageing.d31to60),
      ('d61', l.acc_age_61_90, ageing.d61to90),
      ('d90', l.acc_age_90_plus, ageing.d90plus),
    ];
    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.sm,
      children: [
        for (final (id, label, amount) in items)
          Container(
            key: ValueKey('$keyPrefix-$id'),
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            decoration: BoxDecoration(
              color: t.color.background.surface,
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
                Text(accWire(amount), style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Underlined tab row, as on Customers & bookings.
class AccTabBar<T extends Enum> extends StatelessWidget {
  const AccTabBar({super.key, required this.tabs, required this.selected, required this.onSelect});

  final List<(T, String)> tabs;
  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (tab, label) in tabs)
              Semantics(
                button: true,
                selected: tab == selected,
                label: label,
                child: InkWell(
                  key: ValueKey('acc-tabbar-${tab.name}'),
                  onTap: () => onSelect(tab),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: tab == selected ? t.color.border.accent : Colors.transparent,
                          width: t.borderWidth.thick,
                        ),
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontWeight: tab == selected ? FontWeight.w600 : FontWeight.w500,
                          color: tab == selected ? t.color.content.primary : t.color.content.secondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A dialog body that scrolls and shows a failure message above its actions.
class AccErrorLine extends StatelessWidget {
  const AccErrorLine(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m == null || m.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.spacing.sm),
      child: InlineAlert(message: m),
    );
  }
}
