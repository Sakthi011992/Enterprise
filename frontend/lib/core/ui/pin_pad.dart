import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../theme/token_ext.dart';
import 'ui_style.dart';

/// Numeric keypad for PIN entry: a 3 by 4 grid of 64 px keys (1-9, empty, 0,
/// backspace), a row of dots for the digits entered, and hardware keyboard
/// support. When the length is reached it calls [onCompleted] and clears.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.length,
    required this.onCompleted,
    this.errorText,
    this.enabled = true,
    this.keySize = kPinKeySize,
  });

  final int length;
  final ValueChanged<String> onCompleted;
  final String? errorText;
  final bool enabled;

  /// Width and height of each key. The staff sign-in screen uses 72.
  final double keySize;

  @override
  State<PinPad> createState() => _PinPadState();
}

/// Default key size, dp.
const double kPinKeySize = 64;
const String _digitChars = '0123456789';

class _PinPadState extends State<PinPad> {
  String _entered = '';

  void _addDigit(String digit) {
    if (!widget.enabled || _entered.length >= widget.length) return;
    setState(() => _entered += digit);
    if (_entered.length == widget.length) {
      final pin = _entered;
      widget.onCompleted(pin);
      setState(() => _entered = '');
    }
  }

  void _backspace() {
    if (!widget.enabled || _entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.enabled) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null && ch.length == 1 && _digitChars.contains(ch)) {
      _addDigit(ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final err = widget.errorText;
    final opacity = widget.enabled ? 1.0 : 0.5;

    Widget keyRow(List<Widget> keys) => Padding(
          padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final key in keys)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.xs),
                  child: key,
                ),
            ],
          ),
        );

    Widget digitKey(String digit) => _PinKey(
          size: widget.keySize,
          semanticsLabel: digit,
          onTap: widget.enabled ? () => _addDigit(digit) : null,
          child: Text(digit, style: kitTextStyle(t, t.typography.title, t.color.content.primary)),
        );

    final backspace = _PinKey(
      size: widget.keySize,
      semanticsLabel: 'Delete digit',
      onTap: widget.enabled ? _backspace : null,
      child: Icon(Icons.backspace_outlined, color: t.color.content.primary),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Opacity(
        opacity: opacity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Dots(length: widget.length, filled: _entered.length),
            if (err != null && err.isNotEmpty) ...[
              SizedBox(height: t.spacing.sm),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 16, color: t.color.content.danger),
                  SizedBox(width: t.spacing.xs),
                  Flexible(
                    child: Text(
                      err,
                      textAlign: TextAlign.center,
                      style: kitTextStyle(t, t.typography.caption, t.color.content.danger),
                    ),
                  ),
                ],
              ),
            ],
            SizedBox(height: t.spacing.md),
            keyRow([digitKey('1'), digitKey('2'), digitKey('3')]),
            keyRow([digitKey('4'), digitKey('5'), digitKey('6')]),
            keyRow([digitKey('7'), digitKey('8'), digitKey('9')]),
            keyRow([SizedBox(width: widget.keySize, height: widget.keySize), digitKey('0'), backspace]),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.length, required this.filled});

  final int length;
  final int filled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: '$filled of $length digits entered',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < length; i++)
            Container(
              margin: EdgeInsets.symmetric(horizontal: t.spacing.xs),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? t.color.background.accent : null,
                border: Border.all(
                  color: i < filled ? t.color.background.accent : t.color.border.strong,
                  width: t.borderWidth.thick,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PinKey extends StatefulWidget {
  const _PinKey({required this.child, required this.onTap, required this.semanticsLabel, required this.size});

  final Widget child;
  final double size;
  final VoidCallback? onTap;
  final String semanticsLabel;

  @override
  State<_PinKey> createState() => _PinKeyState();
}

class _PinKeyState extends State<_PinKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final radius = BorderRadius.circular(t.radius.md);
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.semanticsLabel,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: Container(
              width: widget.size,
              height: widget.size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: radius,
                color: _pressed ? ext.selectedRow : t.color.background.raised,
                border: Border.all(
                  color: _pressed ? t.color.border.accent : t.color.border.strong,
                  width: t.borderWidth.hairline,
                ),
                boxShadow: _pressed ? const [] : ext.cardShadow,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
