import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/glass.dart';
import '../theme/token_ext.dart';
import 'ui_style.dart';

/// Raised surface with a hairline border. Optional title row with actions.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.title,
    this.actions = const [],
  });

  final Widget child;
  final EdgeInsets? padding;
  final String? title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final heading = title;
    return GlassBlur(
      borderRadius: BorderRadius.circular(t.radius.lg),
      child: Container(
        decoration: BoxDecoration(
          color: t.color.background.raised,
          borderRadius: BorderRadius.circular(t.radius.lg),
          border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
          boxShadow: context.ext.cardShadow,
        ),
        child: Padding(
          padding: padding ?? const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (heading != null || actions.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: heading == null
                          ? const SizedBox.shrink()
                          : Text(
                              heading,
                              style: kitTextStyle(t, t.typography.title, t.color.content.primary, display: true),
                            ),
                    ),
                    ...actions,
                  ],
                ),
                SizedBox(height: t.spacing.md),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}
