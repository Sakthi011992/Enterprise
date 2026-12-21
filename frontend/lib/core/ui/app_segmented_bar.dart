import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/screen_tokens.dart';
import '../theme/token_ext.dart';
import 'app_select.dart';

/// One option in an [AppSegmentedBar].
class AppSegment {
  const AppSegment({
    required this.label,
    required this.selected,
    this.icon,
    this.onTap,
    this.key,
  });

  final String label;
  final IconData? icon;
  final bool selected;

  /// Null makes the segment read-only (dimmed unless selected).
  final VoidCallback? onTap;

  /// Key put on the tappable segment, so tests can find it.
  final Key? key;
}

/// A single row of joined options, used for the selectors at the top of a
/// screen (order type, outlet, period, status filter, tab).
///
/// * When every segment gets at least [minSegmentWidth], the segments share the
///   width equally. On wide screens the bar is capped (see [maxWidth]) and
///   left-aligned, with icon and label side by side. On narrow screens
///   (< 600 px) segments with icons show the icon above the label, with
///   tighter side padding and up to two label lines, so they only need
///   [SegmentedBarTokens.minStackedSegmentWidth] each. A 360 dp phone fits
///   four or five icon segments at equal width without clipping.
/// * When the options don't fit (many or long labels), the bar keeps its
///   natural width and scrolls sideways, or, when [overflowSelectLabel] is
///   set, becomes a dropdown with that label so no option is cut off at the
///   screen edge (single-choice bars such as outlets).
///
/// Selection is per segment, so multi-select filters work too. Needs a bounded
/// width: inside a [Row], wrap it in [Expanded] or [Flexible].
class AppSegmentedBar extends StatelessWidget {
  const AppSegmentedBar({
    super.key,
    required this.segments,
    this.maxWidth = 560,
    this.maxSegmentWidth = 160,
    this.minSegmentWidth = 84,
    this.compactBreakpoint = 600,
    this.overflowSelectLabel,
  });

  final List<AppSegment> segments;
  final double maxWidth;
  final double maxSegmentWidth;
  final double minSegmentWidth;
  final double compactBreakpoint;

  /// Label of the dropdown shown instead of a sideways-scrolling bar when the
  /// options don't fit. Null keeps the scrolling bar.
  final String? overflowSelectLabel;

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite ? constraints.maxWidth : maxWidth;
        final cap = math.min(maxWidth, maxSegmentWidth * segments.length);
        final width = math.min(available, cap);
        final compact = available < compactBreakpoint;
        final canStack = compact && segments.any((s) => s.icon != null);
        final perSegment = width / segments.length;
        final stacked = canStack && perSegment >= SegmentedBarTokens.minStackedSegmentWidth;
        final fits = stacked || perSegment >= minSegmentWidth;

        List<Widget> children(bool expand) => [
              for (var i = 0; i < segments.length; i++)
                if (expand)
                  Expanded(child: _Segment(segment: segments[i], stacked: stacked, last: i == segments.length - 1))
                else
                  _Segment(segment: segments[i], stacked: false, last: i == segments.length - 1),
            ];

        if (fits) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: width,
              child: _Frame(
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children(true)),
                ),
              ),
            ),
          );
        }
        final selectLabel = overflowSelectLabel;
        if (selectLabel != null) {
          final selected = segments.indexWhere((s) => s.selected);
          return AppSelect<int>(
            key: const ValueKey('segmented-bar-select'),
            label: selectLabel,
            value: selected < 0 ? null : selected,
            items: [for (var i = 0; i < segments.length; i++) AppSelectItem(i, segments[i].label)],
            onChanged: (i) {
              if (i != null && i != selected) segments[i].onTap?.call();
            },
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: _Frame(
            child: IntrinsicHeight(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children(false),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final radius = BorderRadius.circular(t.radius.lg);
    return Container(
      decoration: BoxDecoration(
        color: t.color.background.surface,
        borderRadius: radius,
        border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.segment, required this.stacked, required this.last});

  final AppSegment segment;
  final bool stacked;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = segment;
    final enabled = s.onTap != null;
    final foreground = s.selected ? context.ext.onAccentSubtle : t.color.content.primary;
    final base = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    final style = base.copyWith(
      color: foreground,
      fontWeight: FontWeight.w600,
      fontSize: stacked ? (base.fontSize ?? 14) - 2 : base.fontSize,
    );
    final text = Text(
      s.label,
      style: style,
      maxLines: stacked ? SegmentedBarTokens.stackedLabelLines : 1,
      softWrap: stacked,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
    );
    final icon = s.icon == null ? null : Icon(s.icon, size: stacked ? 20 : 18, color: foreground);
    final Widget content = icon == null
        ? text
        : stacked
            ? Column(mainAxisSize: MainAxisSize.min, children: [icon, SizedBox(height: t.spacing.xs), text])
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [icon, SizedBox(width: t.spacing.sm), Flexible(child: text)],
              );

    return Semantics(
      button: true,
      selected: s.selected,
      enabled: enabled,
      label: s.label,
      excludeSemantics: true,
      child: Opacity(
        opacity: (enabled || s.selected) ? 1 : 0.45,
        child: Material(
          color: s.selected ? context.ext.accentSubtle : Colors.transparent,
          child: InkWell(
            key: s.key,
            onTap: s.onTap,
            child: Container(
              constraints: BoxConstraints(minHeight: stacked ? 56 : 44),
              padding: EdgeInsets.symmetric(
                horizontal: stacked ? t.spacing.xs : t.spacing.md,
                vertical: t.spacing.sm,
              ),
              decoration: BoxDecoration(
                border: last
                    ? null
                    : BorderDirectional(
                        end: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
                      ),
              ),
              child: Center(widthFactor: 1, child: content),
            ),
          ),
        ),
      ),
    );
  }
}
