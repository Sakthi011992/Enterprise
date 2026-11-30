import 'package:flutter/material.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../guest/presentation/guest_theme.dart';

/// Text style from a theme token style, the way the UI kit builds them.
TextStyle publicText(
  BuildContext context,
  TypeStyleToken style,
  Color color, {
  bool display = false,
  double? size,
  FontWeight? weight,
}) {
  final t = context.tokens;
  return AppFonts.apply(
    display ? t.typography.displayFamily : t.typography.bodyFamily,
    TextStyle(
      fontSize: size ?? style.size,
      fontWeight: weight ?? style.fontWeight,
      height: style.height,
      letterSpacing: style.letterSpacing,
      color: color,
      fontFeatures: kTabularFigures,
    ),
  );
}

/// Phone-first frame for the public queue pages: light theme, one centred
/// column up to 480 px, scrolls when the keyboard is up.
class PublicQueueFrame extends StatelessWidget {
  const PublicQueueFrame({super.key, this.title, this.subtitle, required this.child});

  final String? title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => GuestThemeScope(
        child: Builder(builder: (context) {
          final t = context.tokens;
          return Scaffold(
            backgroundColor: t.color.background.canvas,
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(t.spacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (title != null && title!.isNotEmpty)
                          Text(
                            title!,
                            style: publicText(context, t.typography.display, t.color.content.primary,
                                display: true, size: 26),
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

/// A raised card on the canvas.
class PublicCard extends StatelessWidget {
  const PublicCard({super.key, required this.child, this.background, this.borderColor});

  final Widget child;
  final Color? background;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.all(t.spacing.lg),
      decoration: BoxDecoration(
        color: background ?? t.color.background.surface,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: borderColor ?? t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: child,
    );
  }
}

/// Icon, title and body for pages that end here (paused, self-join off,
/// not found, closed token).
class PublicNotice extends StatelessWidget {
  const PublicNotice({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.tone = StatusTone.neutral,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? body;
  final StatusTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final colors = toneColorsOf(context, tone);
    return PublicCard(
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(shape: BoxShape.circle, color: colors.background),
            alignment: Alignment.center,
            child: Icon(icon, size: 28, color: colors.foreground),
          ),
          SizedBox(height: t.spacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: publicText(context, t.typography.title, t.color.content.primary, display: true),
          ),
          if (body != null) ...[
            SizedBox(height: t.spacing.xs),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: publicText(context, t.typography.body, t.color.content.secondary),
            ),
          ],
          if (action != null) ...[SizedBox(height: t.spacing.md), action!],
        ],
      ),
    );
  }
}
