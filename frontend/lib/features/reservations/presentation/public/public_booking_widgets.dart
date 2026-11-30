import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../../guest/presentation/guest_theme.dart';
import '../../../queue/presentation/public/public_widgets.dart' show publicText;

export '../../../queue/presentation/public/public_widgets.dart' show PublicCard, PublicNotice, publicText;

/// Phone-first frame for the public booking pages: light theme, one centred
/// column up to 640 px, scrolls when the keyboard is up.
class PublicBookingFrame extends StatelessWidget {
  const PublicBookingFrame({super.key, this.title, this.subtitle, required this.child});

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
                  constraints: const BoxConstraints(maxWidth: 640),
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
