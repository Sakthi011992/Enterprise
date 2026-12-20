import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/glass.dart';
import '../../../../core/theme/theme_tokens.dart';
import '../../domain/theme_draft.dart';

/// Renders real POS surfaces using the in-progress draft tokens.
///
/// Deliberately shows a billing line, a total, and a form — the screens a
/// cashier actually stares at all day — rather than abstract swatches. A palette
/// can look fine as squares and still be unreadable on a receipt line.
/// Which screen the preview shows. Each one is where a palette is most likely
/// to fail: small tiles on the till, timers on the kitchen screen, a phone in
/// a dark bar, and a big self-order screen.
enum PreviewSurface { pos, kds, guest, kiosk }

class ThemePreviewPane extends StatelessWidget {
  const ThemePreviewPane({
    super.key,
    required this.draft,
    required this.mode,
    this.surface = PreviewSurface.pos,
  });

  final ThemeDraft draft;
  final Brightness mode;
  final PreviewSurface surface;

  @override
  Widget build(BuildContext context) {
    final ThemeTokens tokens;
    try {
      tokens = ThemeTokens.fromJson(
        draft.toJson()['modes'][mode == Brightness.dark ? 'dark' : 'light'],
        'preview',
      );
    } on TokenParseException catch (err) {
      // Mid-edit the draft can be briefly invalid. Say which token is wrong
      // instead of showing a blank pane or crashing the editor.
      return _PreviewError(message: err.toString());
    }

    final themeData = AppTheme.from(tokens, mode);

    return Container(
      color: context.tokens.color.background.surface,
      child: Theme(
        data: themeData,
        child: TokenTheme(
          tokens: tokens,
          child: Builder(
            builder: (inner) => GlassBackdrop(
              tokens: tokens,
              child: Container(
                color: tokens.color.background.canvas,
                child: ListView(
                  key: ValueKey('theme-preview-${surface.name}'),
                  padding: EdgeInsets.all(tokens.spacing.lg),
                  children: [
                    ...switch (surface) {
                      PreviewSurface.pos => [
                          const _TilesPreview(),
                          SizedBox(height: tokens.spacing.md),
                          const _BillPreview(),
                          SizedBox(height: tokens.spacing.lg),
                          const _FormPreview(),
                          SizedBox(height: tokens.spacing.lg),
                          const _StatusPreview(),
                        ],
                      PreviewSurface.kds => [const _KdsPreview()],
                      PreviewSurface.guest => [const _GuestPreview()],
                      PreviewSurface.kiosk => [const _KioskPreview()],
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BillPreview extends StatelessWidget {
  const _BillPreview();

  static const _lines = [
    ('Filter coffee', 2, '90.00'),
    ('Masala dosa', 1, '120.00'),
    ('Bottled water', 3, '60.00'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Invoice INV-000241', style: text.titleMedium),
                Chip(label: const Text('Pending'), visualDensity: VisualDensity.compact),
              ],
            ),
            Divider(height: t.spacing.lg),
            for (final (name, qty, amount) in _lines)
              Padding(
                padding: EdgeInsets.only(bottom: t.spacing.sm),
                child: Row(
                  children: [
                    Expanded(child: Text(name, style: text.bodyMedium)),
                    Text('×$qty', style: text.bodySmall),
                    SizedBox(width: t.spacing.md),
                    Text('₹$amount', style: text.bodyMedium),
                  ],
                ),
              ),
            Divider(height: t.spacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Subtotal', style: text.bodySmall),
                Text('₹270.00', style: text.bodySmall),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Tax (5%)', style: text.bodySmall),
                Text('₹13.50', style: text.bodySmall),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total', style: text.titleLarge),
                Text('₹283.50', style: text.titleLarge),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _previewItems = [
  ('Chicken 65', '320'),
  ('Paneer tikka', '290'),
  ('Kingfisher', '240'),
  ('Old Monk', '180'),
  ('Lime soda', '130'),
  ('Biryani', '360'),
];

/// Till product tiles: small text on a card, the commonest contrast failure.
class _TilesPreview extends StatelessWidget {
  const _TilesPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: t.spacing.sm,
      crossAxisSpacing: t.spacing.sm,
      childAspectRatio: 1.6,
      children: [
        for (final (name, price) in _previewItems)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: EdgeInsets.all(t.spacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(name, style: text.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('₹$price', style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Two kitchen tickets: one on time, one late.
class _KdsPreview extends StatelessWidget {
  const _KdsPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    Widget ticket(String table, String time, Color head, List<String> lines) => Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: head,
                  padding: EdgeInsets.all(t.spacing.sm),
                  child: Row(
                    children: [
                      Expanded(child: Text(table, style: text.titleSmall?.copyWith(color: t.color.content.onAccent))),
                      Text(time, style: text.titleMedium?.copyWith(color: t.color.content.onAccent)),
                    ],
                  ),
                ),
                for (final line in lines)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.xs),
                    child: Text(line, style: text.bodyMedium),
                  ),
                Padding(
                  padding: EdgeInsets.all(t.spacing.sm),
                  child: ElevatedButton(onPressed: () {}, child: const Text('Bump')),
                ),
              ],
            ),
          ),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ticket('T4', '04:12', t.color.background.success, ['2 × Chicken 65', '1 × Biryani']),
        SizedBox(width: t.spacing.sm),
        ticket('T9', '17:40', t.color.background.danger, ['3 × Paneer tikka', 'No onion']),
      ],
    );
  }
}

/// A guest's phone menu: dish rows with an ADD button.
class _GuestPreview extends StatelessWidget {
  const _GuestPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Table 4 · Starters', style: text.titleMedium),
                SizedBox(height: t.spacing.sm),
                for (final (name, price) in _previewItems.take(4))
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: text.bodyMedium),
                              Text('₹$price · Serves 2', style: text.bodySmall?.copyWith(color: t.color.content.muted)),
                            ],
                          ),
                        ),
                        OutlinedButton(onPressed: () {}, child: const Text('ADD')),
                      ],
                    ),
                  ),
                SizedBox(height: t.spacing.sm),
                ElevatedButton(onPressed: () {}, child: const Text('View cart · 2 items')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The self-order kiosk's welcome: big type, big buttons.
class _KioskPreview extends StatelessWidget {
  const _KioskPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(t.spacing.xl),
        child: Column(
          children: [
            Text('Welcome', style: text.displaySmall),
            SizedBox(height: t.spacing.xs),
            Text('Tap to start your order', style: text.bodyLarge?.copyWith(color: t.color.content.secondary)),
            SizedBox(height: t.spacing.lg),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () {}, child: const Text('Eat here'))),
                SizedBox(width: t.spacing.md),
                Expanded(child: ElevatedButton(onPressed: () {}, child: const Text('Take away'))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FormPreview extends StatelessWidget {
  const _FormPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TextField(
          decoration: InputDecoration(labelText: 'Amount received', hintText: '0.00'),
        ),
        SizedBox(height: t.spacing.md),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(onPressed: () {}, child: const Text('Cancel')),
            ),
            SizedBox(width: t.spacing.sm),
            Expanded(
              child: ElevatedButton(onPressed: () {}, child: const Text('Take payment')),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusPreview extends StatelessWidget {
  const _StatusPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    Widget swatch(String label, Color background, Color foreground) => Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.spacing.sm,
            vertical: t.spacing.xs,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(t.radius.sm),
          ),
          child: Text(label, style: text.labelMedium?.copyWith(color: foreground)),
        );

    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.sm,
      children: [
        swatch('Paid', t.color.background.success, t.color.content.onAccent),
        swatch('Refunded', t.color.background.danger, t.color.content.onAccent),
        swatch('Partial', t.color.background.warning, t.color.content.onAccent),
        swatch('Accent', t.color.background.accent, t.color.content.onAccent),
      ],
    );
  }
}

class _PreviewError extends StatelessWidget {
  const _PreviewError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      color: t.color.background.surface,
      padding: EdgeInsets.all(t.spacing.lg),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.warning_amber_rounded, color: t.color.background.warning),
          SizedBox(height: t.spacing.sm),
          Text(
            'Preview paused',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: t.color.content.secondary),
          ),
        ],
      ),
    );
  }
}
