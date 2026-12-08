import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';

/// Width from which wide tables and side-by-side panels are used; below it cards and columns (PLAN 0.7).
const pltWideBreakpoint = 1000.0;

/// Rupees for a money value, "—" when there is none.
String pltMoney(num? value) => value == null ? '—' : formatRupees(value);

/// A whole number with Indian digit grouping (612000 -> 6,12,000).
String pltCount(num value) => groupIndian(value.round().toString());

/// A percent with at most one decimal: 6.2 -> "6.2%", 41 -> "41%".
String pltPct(num value) {
  final r = (value * 10).round() / 10;
  return '${r == r.roundToDouble() ? r.round().toString() : r.toString()}%';
}

/// Section heading inside a card.
class PltHeading extends StatelessWidget {
  const PltHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      text,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: t.color.content.primary),
    );
  }
}

/// Small grey text.
class PltMuted extends StatelessWidget {
  const PltMuted(this.text, {super.key, this.selectable = false});

  final String text;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 13, color: context.tokens.color.content.secondary);
    return selectable ? SelectableText(text, style: style) : Text(text, style: style);
  }
}

/// A label with a switch on the right (overrides, add-ons, beta flags).
class PltSwitchRow extends StatelessWidget {
  const PltSwitchRow({super.key, required this.label, this.sublabel, required this.value, required this.onChanged});

  final String label;
  final String? sublabel;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final sub = sublabel;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: t.color.content.primary)),
                if (sub != null) PltMuted(sub),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// A multi-line text input with its label above (the kit's text field is single-line).
class PltTextArea extends StatelessWidget {
  const PltTextArea({super.key, required this.label, required this.controller, this.onChanged, this.hint, this.lines = 3});

  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? hint;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.color.content.primary)),
        SizedBox(height: t.spacing.xs),
        TextField(
          controller: controller,
          onChanged: onChanged,
          minLines: lines,
          maxLines: lines + 2,
          decoration: InputDecoration(
            hintText: hint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(t.radius.md)),
          ),
        ),
      ],
    );
  }
}

/// Digits only, for number fields.
final pltDigitsOnly = <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly];

/// Centered spinner while a list loads.
class PltLoading extends StatelessWidget {
  const PltLoading({super.key});

  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
}

/// A grey tile with a label and a big value (KPI and support signals).
class PltStatTile extends StatelessWidget {
  const PltStatTile({super.key, required this.label, required this.value, this.caption, this.valueKey});

  final String label;
  final String value;
  final String? caption;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cap = caption;
    return Container(
      padding: EdgeInsets.all(t.spacing.md - 4),
      decoration: BoxDecoration(
        color: t.color.background.surface,
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          PltMuted(label),
          const SizedBox(height: 2),
          Text(
            value,
            key: valueKey,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: t.color.content.primary),
          ),
          if (cap != null) PltMuted(cap),
        ],
      ),
    );
  }
}

/// A dialog frame: title, scrolling body, actions. Width is capped so it reads well on wide screens.
class PltDialog extends StatelessWidget {
  const PltDialog({super.key, required this.title, required this.child, required this.actions, this.width = 520});

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      title: Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: t.color.content.primary)),
      content: SizedBox(width: width, child: SingleChildScrollView(child: child)),
      actions: actions,
    );
  }
}
