import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/pos_tokens.dart';
import '../theme/screen_tokens.dart';
import 'status_tone.dart';

/// One number on a solid card: a small label, a big value and an optional
/// caption. [tone] colours the value (for example warning for "12 below par")
/// and [captionIcon] sits before the caption so change is not shown by colour
/// alone.
class AppStatTile extends StatelessWidget {
  const AppStatTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.captionIcon,
    this.tone,
    this.onTap,
  });

  final String label;
  final String value;
  final String? caption;
  final IconData? captionIcon;
  final StatusTone? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final toneColor = tone == null ? null : toneColorsOf(context, tone!).foreground;
    return Material(
      color: context.pos.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radius.lg),
        side: BorderSide(color: context.pos.cardBorder, width: t.borderWidth.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelMedium?.copyWith(color: t.color.content.secondary),
              ),
              SizedBox(height: t.spacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFamily: t.typography.displayFamily,
                    fontFeatures: kTabularFigures,
                    color: toneColor,
                  ),
                ),
              ),
              if (caption != null) ...[
                SizedBox(height: t.spacing.xs),
                Row(
                  children: [
                    if (captionIcon != null) ...[
                      Icon(captionIcon, size: 14, color: toneColor ?? t.color.content.secondary),
                      SizedBox(width: t.spacing.xs),
                    ],
                    Flexible(
                      child: Text(
                        caption!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Stat tiles in one row on wide screens and two per row on phones.
class AppStatGrid extends StatelessWidget {
  const AppStatGrid({super.key, required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LayoutBuilder(builder: (context, c) {
      final gap = t.spacing.sm;
      var perRow = (c.maxWidth / BackOfficeTokens.statMinWidth).floor().clamp(1, tiles.length);
      if (perRow < tiles.length && perRow > 2) perRow = 2;
      final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final tile in tiles) SizedBox(width: width, child: tile)],
      );
    });
  }
}
