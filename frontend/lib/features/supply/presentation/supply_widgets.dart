import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/supply_models.dart';
import 'supply_l10n.dart';

export '../../pos/presentation/dialogs/dialog_frame.dart' show PosDialogFrame, PosChoiceChip;

/// Tables need about this much room; below it the lists become cards.
const supTableMinWidth = 1000.0;

/// An API money string as rupees; a dash when there is none.
String supMoney(String? wire, {bool paise = false}) {
  if (wire == null) return '—';
  final v = num.tryParse(wire) ?? 0;
  return v < 0 ? '−${formatRupees(-v, alwaysPaise: paise)}' : formatRupees(v, alwaysPaise: paise);
}

/// Underlined tab row. Keys are `sup-tabbar-<name>`, never the same as a tab
/// body's keys.
class SupTabBar<T extends Enum> extends StatelessWidget {
  const SupTabBar({super.key, required this.tabs, required this.selected, required this.onSelect, this.keyPrefix = 'sup-tabbar'});

  final List<(T, String)> tabs;
  final T selected;
  final ValueChanged<T> onSelect;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (tab, label) in tabs)
              Semantics(
                button: true,
                selected: tab == selected,
                label: label,
                child: InkWell(
                  key: ValueKey('$keyPrefix-${tab.name}'),
                  onTap: () => onSelect(tab),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: tab == selected ? t.color.border.accent : Colors.transparent,
                          width: t.borderWidth.thick,
                        ),
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontWeight: tab == selected ? FontWeight.w600 : FontWeight.w500,
                          color: tab == selected ? t.color.content.primary : t.color.content.secondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A failure message above a form's actions; nothing when there is none.
class SupErrorLine extends StatelessWidget {
  const SupErrorLine(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m == null || m.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.spacing.sm),
      child: InlineAlert(message: m),
    );
  }
}

/// A label with its value on one line.
class SupKeyValue extends StatelessWidget {
  const SupKeyValue({super.key, required this.label, required this.value, this.strong = false, this.valueKey});

  final String label;
  final String value;
  final bool strong;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = TextStyle(
      fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
      color: strong ? t.color.content.primary : t.color.content.secondary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          SizedBox(width: t.spacing.sm),
          Flexible(child: Text(value, key: valueKey, textAlign: TextAlign.end, style: style)),
        ],
      ),
    );
  }
}

/// A bordered card on the raised surface.
class SupCard extends StatelessWidget {
  const SupCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: padding ?? EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: child,
    );
  }
}

/// A section heading inside a tab body.
class SupSectionTitle extends StatelessWidget {
  const SupSectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(top: t.spacing.md, bottom: t.spacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// A scrolling tab body with the page's side padding.
class SupScroll extends StatelessWidget {
  const SupScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: children,
    );
  }
}

/// Shows an [AsyncValue] as a skeleton, an error with retry, or [builder].
class SupAsync<T> extends StatelessWidget {
  const SupAsync({super.key, required this.value, required this.builder, this.onRetry});

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    return value.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: DelayedSkeleton(child: SkeletonList(rows: 3)),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorState(message: supErrorMessage(l, e), onRetry: onRetry),
      ),
      data: builder,
    );
  }
}

/// Status pill of an indent.
class IndentStatusBadge extends StatelessWidget {
  const IndentStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final tone = switch (status) {
      IndentStatus.received => StatusTone.success,
      IndentStatus.rejected => StatusTone.danger,
      IndentStatus.dispatched => StatusTone.warning,
      IndentStatus.submitted || IndentStatus.accepted => StatusTone.info,
      _ => StatusTone.neutral,
    };
    return StatusBadge(label: supStatusLabel(l, status), tone: tone);
  }
}
