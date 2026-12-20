import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass.dart';
import '../../../core/theme/screen_tokens.dart';
import '../../../core/theme/theme_mode_toggle.dart';

/// Sign-in layout: the venue's brand panel on the left (wide screens) and the
/// form on a solid panel on the right. Phones show the venue name above the
/// form instead.
class AuthScaffold extends ConsumerWidget {
  const AuthScaffold({super.key, required this.child, this.title, this.subtitle});

  final Widget child;

  /// Heading above the form, such as "Sign in".
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final wide = MediaQuery.sizeOf(context).width >= SignInTokens.splitBreakpoint;
    final last = ref.watch(sessionStoreProvider).lastSignIn;
    final venue = (last?.venue.isNotEmpty ?? false) ? last!.venue : 'POS Billing';
    final heading = Theme.of(context).textTheme;

    final form = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(t.spacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: SignInTokens.formMaxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!wide) ...[
                _VenueMark(name: venue),
                SizedBox(height: t.spacing.lg),
              ],
              if (title != null) ...[
                Text(title!, key: const Key('auth-title'), style: heading.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                if (subtitle != null) ...[
                  SizedBox(height: t.spacing.xs),
                  Text(subtitle!, style: heading.bodyMedium?.copyWith(color: t.color.content.secondary)),
                ],
                SizedBox(height: t.spacing.md),
              ],
              child,
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: t.color.background.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 13, child: _BrandPanel(venue: venue, last: last)),
                      Expanded(
                        flex: 10,
                        // Solid behind the form, so fields read clearly on glass themes.
                        child: ColoredBox(color: t.solid(t.color.background.surface), child: form),
                      ),
                    ],
                  )
                : form,
          ),
          Positioned(
            top: t.spacing.sm,
            right: t.spacing.sm,
            child: const SafeArea(child: ThemeModeToggle()),
          ),
        ],
      ),
    );
  }
}

/// Logo tile and venue name.
class _VenueMark extends StatelessWidget {
  const _VenueMark({required this.name, this.onDark = false});

  final String name;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final accent = t.color.background.accent;
    final onAccent = t.color.content.onAccent;
    return Row(
      children: [
        Container(
          width: SignInTokens.logoTile,
          height: SignInTokens.logoTile,
          decoration: BoxDecoration(
            color: onDark ? onAccent : accent,
            borderRadius: BorderRadius.circular(t.radius.md),
          ),
          child: Icon(Icons.local_bar_rounded, color: onDark ? accent : onAccent, size: SignInTokens.logoTile * 0.6),
        ),
        SizedBox(width: t.spacing.sm),
        Flexible(
          child: Text(
            name,
            key: const Key('auth-venue'),
            overflow: TextOverflow.ellipsis,
            style: AppFonts.apply(
              t.typography.displayFamily,
              TextStyle(
                color: onDark ? onAccent : t.color.content.primary,
                fontSize: t.typography.title.size,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.venue, required this.last});

  final String venue;
  final ({String venue, String name, String role})? last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final accent = t.color.background.accent;
    final hsl = HSLColor.fromColor(accent);
    final onAccent = t.color.content.onAccent;
    // Light text (most light themes): the middle of the gradient goes deeper.
    // Dark text (dark themes, whose accent is pale): it goes paler instead, so
    // the headline keeps its contrast all the way across.
    final lightText = onAccent.computeLuminance() > 0.5;
    final deep = hsl
        .withLightness((lightText ? hsl.lightness * 0.55 : hsl.lightness + (1 - hsl.lightness) * 0.5).clamp(0.0, 1.0))
        .toColor();
    final violet = hsl.withHue((hsl.hue + 40) % 360).toColor();
    final who = last == null || last!.name.isEmpty
        ? null
        : 'Signed in on this device last: ${last!.name}${last!.role.isEmpty ? '' : ', ${last!.role.toLowerCase()}'}';
    return Container(
      key: const Key('auth-brand'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent, deep, violet],
          stops: const [0, 0.55, 1],
        ),
      ),
      padding: EdgeInsets.all(t.spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _VenueMark(name: venue, onDark: true),
          const Spacer(),
          Text(
            'Bills, kitchen, stock and books in one place.',
            style: AppFonts.apply(
              t.typography.displayFamily,
              TextStyle(
                color: onAccent,
                fontSize: SignInTokens.brandHeadline,
                height: 1.1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (who != null) ...[
            SizedBox(height: t.spacing.md),
            Text(who,
                key: const Key('auth-last'),
                style: TextStyle(color: onAccent.withValues(alpha: 0.85), fontSize: t.typography.body.size)),
          ],
          const Spacer(),
          Text('Powered by POS Billing',
              style: TextStyle(color: onAccent.withValues(alpha: 0.7), fontSize: t.typography.caption.size)),
        ],
      ),
    );
  }
}
