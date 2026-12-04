import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';

export '../../pos/presentation/dialogs/dialog_frame.dart' show PosDialogFrame, PosChoiceChip;

/// Tables need about this much room; below it the lists become cards.
const hrTableMinWidth = 1000.0;

/// The roster's shift drawer sits beside the grid from this width; below it,
/// it opens as a bottom sheet.
const hrDrawerInlineMinWidth = 1320.0;

/// Rupees with the board's minus sign: `−₹330`.
String hrRupees(num v, {bool paise = false}) =>
    v < 0 ? '−${formatRupees(-v, alwaysPaise: paise)}' : formatRupees(v, alwaysPaise: paise);

/// An API money string as rupees; a dash when there is none.
String hrWire(String? wire, {bool paise = false}) =>
    wire == null ? '—' : hrRupees(num.tryParse(wire) ?? 0, paise: paise);

/// Underlined tab row, as on Customers & bookings. Keys are `hr-tabbar-<name>`,
/// never the same as a tab body's keys.
class HrTabBar<T extends Enum> extends StatelessWidget {
  const HrTabBar({super.key, required this.tabs, required this.selected, required this.onSelect});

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
                  key: ValueKey('hr-tabbar-${tab.name}'),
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

/// A failure message above a form's actions; nothing when there is none.
class HrErrorLine extends StatelessWidget {
  const HrErrorLine(this.message, {super.key, this.actionLabel, this.onAction});

  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m == null || m.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.spacing.sm),
      child: InlineAlert(message: m, actionLabel: actionLabel, onAction: onAction),
    );
  }
}

/// A label with its value on one line.
class HrKeyValue extends StatelessWidget {
  const HrKeyValue({super.key, required this.label, required this.value, this.strong = false, this.valueKey});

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

/// A small tile with a caption and a big value (payroll summary, tips pool).
class HrStatTile extends StatelessWidget {
  const HrStatTile({super.key, required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.surface,
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: t.color.content.secondary)),
          const SizedBox(height: 4),
          Text(value, key: valueKey, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// A loading placeholder that waits a beat before showing.
class HrLoading extends StatelessWidget {
  const HrLoading({super.key});

  @override
  Widget build(BuildContext context) => const DelayedSkeleton(child: SkeletonList());
}

/// A plain `YYYY-MM-DD` field.
class HrDateField extends StatelessWidget {
  const HrDateField({
    super.key,
    required this.label,
    required this.controller,
    this.errorText,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => AppTextField(
        label: label,
        controller: controller,
        hint: 'YYYY-MM-DD',
        errorText: errorText,
        keyboardType: TextInputType.datetime,
        onChanged: onChanged,
      );
}

/// The TextField's own controller text may be edited in place: a wrapper with a width.
class HrSized extends StatelessWidget {
  const HrSized({super.key, required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(width: width, child: child);
}

/// A list row on a card: used by the phone layouts.
class HrCardRow extends StatelessWidget {
  const HrCardRow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: child,
    );
  }
}

/// A section card with a title, an optional trailing widget and a body.
class HrSection extends StatelessWidget {
  const HrSection({super.key, required this.title, this.trailing, required this.child});

  final String title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final trailing = this.trailing;
    return AppCard(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (trailing != null) trailing,
            ],
          ),
          SizedBox(height: t.spacing.md),
          child,
        ],
      ),
    );
  }
}

/// A table that becomes one card per row below [hrTableMinWidth]. Cell 0 is the row's title on a
/// card; with [lastIsActions] the last cell (buttons) sits under the other cells in a wrap.
class HrTable extends StatelessWidget {
  const HrTable({
    super.key,
    required this.headers,
    required this.rows,
    this.flex,
    this.rowKeys,
    this.lastIsActions = false,
  });

  final List<String> headers;
  final List<List<Widget>> rows;
  final List<int>? flex;
  final List<Key?>? rowKeys;
  final bool lastIsActions;

  int _flex(int i) => flex == null || i >= flex!.length ? 1 : flex![i];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= hrTableMinWidth) {
        final head = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.color.content.secondary);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (var i = 0; i < headers.length; i++)
                  Expanded(flex: _flex(i), child: Padding(padding: const EdgeInsets.all(8), child: Text(headers[i], style: head))),
              ],
            ),
            Divider(height: 1, color: t.color.border.standard),
            for (var r = 0; r < rows.length; r++)
              Container(
                key: rowKeys == null ? null : rowKeys![r],
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.color.border.subtle, width: t.borderWidth.hairline)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (var i = 0; i < rows[r].length; i++)
                      Expanded(flex: _flex(i), child: Padding(padding: const EdgeInsets.all(8), child: rows[r][i])),
                  ],
                ),
              ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var r = 0; r < rows.length; r++)
            KeyedSubtree(
              key: rowKeys == null ? null : rowKeys![r],
              child: HrCardRow(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DefaultTextStyle.merge(style: const TextStyle(fontWeight: FontWeight.w600), child: rows[r][0]),
                    for (var i = 1; i < rows[r].length; i++)
                      if (lastIsActions && i == rows[r].length - 1)
                        Padding(padding: EdgeInsets.only(top: t.spacing.sm), child: rows[r][i])
                      else
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Text(headers[i], style: TextStyle(fontSize: 13, color: t.color.content.secondary))),
                              Flexible(child: Align(alignment: Alignment.centerRight, child: rows[r][i])),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// A label with a switch, for dialogs and the settings form.
class HrSwitchRow extends StatelessWidget {
  const HrSwitchRow({super.key, required this.label, required this.value, required this.onChanged, this.hint, this.switchKey});

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hint = this.hint;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              if (hint != null) Text(hint, style: TextStyle(fontSize: 13, color: t.color.content.secondary)),
            ],
          ),
        ),
        Switch(key: switchKey, value: value, onChanged: onChanged),
      ],
    );
  }
}
