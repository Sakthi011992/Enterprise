import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../theme/pos_tokens.dart';
import '../theme/screen_tokens.dart';

/// Backspace key value sent to [AppNumberPad.onKey].
const String kPadBackspace = 'back';

/// 3 x 4 number keypad (1-9, backspace, 0, decimal point) with 64 dp keys and
/// hardware keyboard support. Sends each key to [onKey]; the caller owns the
/// text. Set [decimal] false to leave the point key empty.
class AppNumberPad extends StatelessWidget {
  const AppNumberPad({super.key, required this.onKey, this.decimal = true, this.enabled = true});

  final ValueChanged<String> onKey;
  final bool decimal;
  final bool enabled;

  KeyEventResult _hardware(FocusNode node, KeyEvent e) {
    if (!enabled || e is KeyUpEvent) return KeyEventResult.ignored;
    final ch = e.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      onKey(ch);
      return KeyEventResult.handled;
    }
    if (decimal && ch == '.') {
      onKey('.');
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      onKey(kPadBackspace);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', kPadBackspace, '0', '.'];
    return Focus(
      autofocus: true,
      onKeyEvent: _hardware,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: KeypadTokens.maxWidth),
        child: LayoutBuilder(builder: (context, c) {
          final gap = t.spacing.sm;
          final w = (c.maxWidth - gap * 2) / 3;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final k in keys)
                SizedBox(
                  width: w,
                  height: KeypadTokens.key,
                  child: (k == '.' && !decimal)
                      ? const SizedBox.shrink()
                      : Material(
                          color: context.pos.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(t.radius.md),
                            side: BorderSide(color: context.pos.cardBorder, width: t.borderWidth.hairline),
                          ),
                          child: InkWell(
                            key: ValueKey('pad-$k'),
                            borderRadius: BorderRadius.circular(t.radius.md),
                            onTap: enabled ? () => onKey(k) : null,
                            child: Center(
                              child: k == kPadBackspace
                                  ? Icon(Icons.backspace_outlined, semanticLabel: 'Delete', color: t.color.content.primary)
                                  : Text(
                                      k,
                                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                            ),
                          ),
                        ),
                ),
            ],
          );
        }),
      ),
    );
  }
}

/// Applies a pad key to [text]: digits append, the point appears once, and
/// backspace drops the last character. Keeps at most [maxLength] characters.
String applyPadKey(String text, String key, {int maxLength = 8}) {
  if (key == kPadBackspace) return text.isEmpty ? text : text.substring(0, text.length - 1);
  if (key == '.') return text.contains('.') ? text : (text.isEmpty ? '0.' : '$text.');
  if (text.length >= maxLength) return text;
  if (text == '0') return key;
  return '$text$key';
}
