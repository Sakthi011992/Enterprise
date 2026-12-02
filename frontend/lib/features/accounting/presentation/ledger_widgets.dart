import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue;

import '../../../core/ui/ui.dart';
import '../data/ledger_models.dart';
import '../domain/ledger_rules.dart';
import 'ledger_l10n.dart';

/// Width from which wide tables are shown; narrower screens get cards.
const double kLedgerWideTable = 1000;

/// Date input typed as `YYYY-MM-DD` with a calendar button. The caller owns
/// the [controller] and passes its key to this widget.
class LedgerDateField extends StatelessWidget {
  const LedgerDateField({
    super.key,
    required this.label,
    required this.controller,
    this.errorText,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.accLedgerL10n;
    return AppTextField(
      label: label,
      controller: controller,
      hint: l.acc_l_date_hint,
      errorText: errorText,
      keyboardType: TextInputType.datetime,
      onChanged: onChanged,
      suffix: IconButton(
        tooltip: l.acc_l_pick_date,
        icon: const Icon(Icons.calendar_month_outlined),
        onPressed: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: parseIsoDate(controller.text) ?? DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked == null) return;
          controller.text = isoDate(picked);
          onChanged?.call(controller.text);
        },
      ),
    );
  }
}

/// Select items for the account pickers: "4100 · Food sales". Groups are left
/// out unless [includeGroups]; [types] and [onlyActive] narrow the list.
List<AppSelectItem<String>> accountItems(
  List<LedgerAccount> accounts, {
  Set<String>? types,
  bool includeGroups = false,
  bool onlyActive = false,
}) =>
    [
      for (final a in accounts)
        if ((includeGroups || !a.isGroup) &&
            (types == null || types.contains(a.type)) &&
            (!onlyActive || a.active))
          AppSelectItem(a.id, a.label),
    ];

/// A money amount; negative amounts use the danger colour (and a minus sign,
/// so colour is not the only cue).
class MoneyText extends StatelessWidget {
  const MoneyText(this.paise, {super.key, this.bold = false, this.plain = false, this.align});

  final int paise;
  final bool bold;

  /// Without the rupee symbol, for table cells.
  final bool plain;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme.bodyMedium;
    return Text(
      plain ? inrPlain(paise) : inr(paise),
      textAlign: align,
      style: text?.copyWith(
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        color: paise < 0 ? t.color.content.danger : t.color.content.primary,
      ),
    );
  }
}

/// Section title with an optional trailing widget.
class LedgerSectionTitle extends StatelessWidget {
  const LedgerSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: Row(
        children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// A card-like container used by the tabs for table frames and rows.
class LedgerSurface extends StatelessWidget {
  const LedgerSurface({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: padding ?? EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: child,
    );
  }
}

/// Hairline between rows.
class LedgerDivider extends StatelessWidget {
  const LedgerDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Divider(height: 1, thickness: t.borderWidth.hairline, color: t.color.border.subtle);
  }
}

/// Loading skeleton, error with retry, or the data.
class LedgerAsync<T> extends StatelessWidget {
  const LedgerAsync({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    final l = context.accLedgerL10n;
    return value.when(
      loading: () => const DelayedSkeleton(child: SkeletonList()),
      error: (e, _) => ErrorState(message: ledgerErrorMessage(l, e), onRetry: onRetry),
      data: builder,
    );
  }
}

/// Dialog shell shared by the ledger dialogs: title, scrolling body and a
/// wrapping row of actions.
class LedgerDialogFrame extends StatelessWidget {
  const LedgerDialogFrame({
    super.key,
    required this.title,
    required this.child,
    required this.actions,
    this.maxWidth = 560,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Dialog(
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.all(t.spacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radius.lg),
        side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.all(t.spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              SizedBox(height: t.spacing.sm),
              Flexible(child: SingleChildScrollView(child: child)),
              SizedBox(height: t.spacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scrolls its children when the parent gives it a bounded height (the tab is
/// inside a tab view) and lays them out as a plain column when the height is
/// unbounded (the host scrolls).
class LedgerScroll extends StatelessWidget {
  const LedgerScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final padding = EdgeInsets.all(t.spacing.md);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.hasBoundedHeight) {
          return ListView(padding: padding, children: children);
        }
        return Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );
      },
    );
  }
}
