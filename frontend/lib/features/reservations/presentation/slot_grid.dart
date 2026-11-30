import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../domain/reservation_rules.dart';

/// One time on a [SlotGrid].
class SlotOption {
  const SlotOption({required this.start, required this.available});

  final DateTime start;
  final bool available;
}

/// Key of the chip of a slot: `res-slot-2130` for 9:30 pm (24-hour clock).
String slotKeyOf(DateTime start, {String prefix = 'res-slot'}) =>
    '$prefix-${start.hour.toString().padLeft(2, '0')}${start.minute.toString().padLeft(2, '0')}';

/// Time chips (board `GuestBooking`): the chosen one is dark, full slots are
/// struck out and cannot be tapped.
class SlotGrid extends StatelessWidget {
  const SlotGrid({
    super.key,
    required this.slots,
    required this.selected,
    required this.onSelect,
    this.keyPrefix = 'res-slot',
    this.chipHeight = 44,
  });

  final List<SlotOption> slots;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;
  final String keyPrefix;
  final double chipHeight;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.sm,
      children: [
        for (final s in slots)
          _SlotChip(
            key: Key(slotKeyOf(s.start, prefix: keyPrefix)),
            label: reservationTime(s.start),
            selected: selected != null && selected!.isAtSameMomentAs(s.start),
            available: s.available,
            height: chipHeight,
            onTap: s.available ? () => onSelect(s.start) : null,
          ),
      ],
    );
  }
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({
    super.key,
    required this.label,
    required this.selected,
    required this.available,
    required this.height,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool available;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bg = selected ? t.color.background.inverse : t.color.background.raised;
    final fg = selected
        ? t.color.content.onInverse
        : (available ? t.color.content.primary : t.color.content.muted);
    return Semantics(
      button: true,
      enabled: available,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: Container(
          constraints: BoxConstraints(minWidth: 72, minHeight: height),
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(t.radius.md),
            border: Border.all(
              color: selected ? t.color.background.inverse : t.color.border.strong,
              width: t.borderWidth.hairline,
            ),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                decoration: available ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
