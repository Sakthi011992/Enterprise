// Small building blocks shared by the redesigned till screens (Dec 2026):
// a 56 px quantity stepper, a section label, and one way to open a sheet that
// is a bottom sheet on a phone and a centred dialog on a tablet or the web.

import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';

/// Opens [builder] as a bottom sheet on narrow screens and as a centred dialog
/// on wide ones (handoff: "centred sheet" on tablet, dialog on web). Both sit on
/// the solid card colour, so prices are never on a blurred background.
Future<T?> showPosSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 520,
}) {
  final wide = MediaQuery.sizeOf(context).width >= PosTokens.wideBreakpoint;
  final t = context.tokens;
  final pos = context.pos;
  if (wide) {
    return showDialog<T>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: pos.card,
        insetPadding: EdgeInsets.all(t.spacing.md),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radius.lg),
          side: BorderSide(color: pos.cardBorder, width: t.borderWidth.hairline),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: DensityScope(density: AppDensity.pos, child: Builder(builder: builder)),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    // Above the app's bottom navigation bar, so the Add button is never hidden.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: pos.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(t.radius.lg)),
    ),
    builder: (sheetContext) => DensityScope(density: AppDensity.pos, child: Builder(builder: builder)),
  );
}

/// Upper-case label above a group of controls in a sheet ("SIZE", "SEAT").
class PosSectionLabel extends StatelessWidget {
  const PosSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }
}

/// − value + with till-sized (56 px) buttons. [onChanged] gets the new value;
/// the − button is disabled at [min].
class PosStepper extends StatelessWidget {
  const PosStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 99,
    this.lessTooltip = 'Less',
    this.moreTooltip = 'More',
  });

  final int value;
  final ValueChanged<int>? onChanged;
  final int min;
  final int max;
  final String lessTooltip;
  final String moreTooltip;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          key: const ValueKey('pos-stepper-less'),
          icon: Icons.remove,
          tooltip: lessTooltip,
          onPressed: change != null && value > min ? () => change(value - 1) : null,
        ),
        SizedBox(
          width: PosTokens.tillTarget,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        _StepButton(
          key: const ValueKey('pos-stepper-more'),
          icon: Icons.add,
          tooltip: moreTooltip,
          onPressed: change != null && value < max ? () => change(value + 1) : null,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({super.key, required this.icon, required this.tooltip, this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox.square(
      dimension: PosTokens.tillTarget,
      child: IconButton.outlined(
        tooltip: tooltip,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          side: BorderSide(color: context.pos.cardBorder, width: t.borderWidth.hairline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radius.md)),
        ),
        onPressed: onPressed,
      ),
    );
  }
}

/// A row of seat segments: Seat 1 … Seat [covers]. Hidden by callers when the
/// table has one guest (there is nothing to choose).
class PosSeatBar extends StatelessWidget {
  const PosSeatBar({super.key, required this.covers, required this.seat, required this.onSeat});

  final int covers;
  final int? seat;
  final ValueChanged<int> onSeat;

  @override
  Widget build(BuildContext context) {
    final count = covers < 1 ? 1 : covers;
    return AppSegmentedBar(
      key: const ValueKey('pos-seat-bar'),
      minSegmentWidth: PosTokens.tillTarget,
      segments: [
        for (var s = 1; s <= count; s++)
          AppSegment(
            key: ValueKey('pos-seat-$s'),
            label: count <= 4 ? 'Seat $s' : '$s',
            selected: seat == s,
            onTap: () => onSeat(s),
          ),
      ],
    );
  }
}
