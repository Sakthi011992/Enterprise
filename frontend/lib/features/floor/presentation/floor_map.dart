// The floor map and list for the floor plan screen (Dec 2026 redesign,
// option B, agents/designer/designs/floor-plan/HANDOFF.md).
//
// * Map: tables at their saved grid cell (posX / posY from floor setup) on a
//   dotted grid, drawn in their shape (square, round, long). Pinch or the
//   + / − buttons zoom; drag pans.
// * Tile: name, status icon + label, guests, minutes open, spend and the
//   server's initials. A phone shows a compact tile (name, icon, time).
// * List: open checks, longest open first.
//
// Every colour, radius, space and text style comes from the theme tokens
// (`context.tokens`, `context.ext`) or the till tokens (`context.pos`).

import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../guest_requests/presentation/floor_guest_widgets.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/floor_repository.dart';
import '../domain/floor_stats.dart';

/// Background and text colour pairs for server initials, from the theme's
/// subtle tones. Each server keeps one pair (see [serverColorIndex]).
List<(Color, Color)> serverColours(ExtTokens ext) => [
      (ext.accentSubtle, ext.onAccentSubtle),
      (ext.infoSubtle, ext.onInfoSubtle),
      (ext.successSubtle, ext.onSuccessSubtle),
      (ext.brassSubtle, ext.onBrassSubtle),
      (ext.warningSubtle, ext.onWarningSubtle),
      (ext.neutralSubtle, ext.onNeutralSubtle),
    ];

/// The spatial floor map for one area.
class FloorMap extends StatefulWidget {
  const FloorMap({
    super.key,
    required this.tables,
    required this.selectedId,
    required this.compact,
    required this.now,
    required this.onTable,
    this.reservationLabels = const {},
  });

  final List<FloorTable> tables;
  final String? selectedId;

  /// Phone: small tiles with name, icon and time only.
  final bool compact;
  final DateTime now;
  final ValueChanged<FloorTable> onTable;

  /// Table id → "21:30 · Arjun · 6" for reserved tables.
  final Map<String, String> reservationLabels;

  @override
  State<FloorMap> createState() => _FloorMapState();
}

class _FloorMapState extends State<FloorMap> {
  final _view = TransformationController();
  static const _minScale = 0.5;
  static const _maxScale = 2.0;
  static const _step = 1.25;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// Zooms by [factor] around the centre of the visible map.
  void _zoom(double factor, Size viewport) {
    final current = _view.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(_minScale, _maxScale);
    final applied = target / current;
    final centre = Offset(viewport.width / 2, viewport.height / 2);
    final focal = _view.toScene(centre);
    _view.value = _view.value.clone()
      ..translate(focal.dx, focal.dy)
      ..scale(applied)
      ..translate(-focal.dx, -focal.dy);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final tile = widget.compact ? PosTokens.floorTilePhone : PosTokens.floorTileTablet;
    final gap = t.spacing.sm;
    final (cols, rows) = gridExtent(widget.tables);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        // Grow cells to fill the width, up to the design's cell size; never
        // smaller than a tile plus its gap (the map then pans).
        final fit = (viewport.width - 2 * gap) / cols;
        final cell = fit.clamp(tile + 2 * gap, PosTokens.floorCell);
        final size = cell - 2 * gap;
        final mapWidth = cols * cell + 2 * gap;
        final mapHeight = rows * cell + 2 * gap;

        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: pos.sunk,
                  borderRadius: BorderRadius.circular(t.radius.lg),
                  border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(t.radius.lg),
                  child: InteractiveViewer(
                    key: const ValueKey('floor-map'),
                    transformationController: _view,
                    constrained: false,
                    minScale: _minScale,
                    maxScale: _maxScale,
                    boundaryMargin: EdgeInsets.all(PosTokens.floorCell),
                    child: SizedBox(
                      width: mapWidth < viewport.width ? viewport.width : mapWidth,
                      height: mapHeight < viewport.height ? viewport.height : mapHeight,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _DotGridPainter(
                                color: t.color.content.muted,
                                cell: cell,
                                origin: gap,
                                dot: t.borderWidth.thick,
                              ),
                            ),
                          ),
                          for (final table in widget.tables)
                            Positioned(
                              left: gap + table.posX.clamp(0, 11) * cell + (cell - size) / 2,
                              top: gap + table.posY.clamp(0, 7) * cell + (cell - size) / 2,
                              child: FloorTableTile(
                                key: ValueKey('floor-table-${table.id}'),
                                table: table,
                                size: size,
                                compact: widget.compact,
                                selected: table.id == widget.selectedId,
                                now: widget.now,
                                reservationLabel: widget.reservationLabels[table.id],
                                onTap: () => widget.onTable(table),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: t.spacing.sm,
              bottom: t.spacing.sm,
              child: _ZoomButtons(
                onIn: () => _zoom(_step, viewport),
                onOut: () => _zoom(1 / _step, viewport),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({required this.onIn, required this.onOut});

  final VoidCallback onIn;
  final VoidCallback onOut;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    Widget button(Key key, IconData icon, String tip, VoidCallback onTap) => SizedBox(
          width: PosTokens.tillTarget,
          height: PosTokens.tillTarget,
          child: IconButton(key: key, icon: Icon(icon), tooltip: tip, onPressed: onTap),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: pos.card,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(const ValueKey('floor-zoom-in'), Icons.add, 'Zoom in', onIn),
          Container(width: PosTokens.tillTarget, height: t.borderWidth.hairline, color: pos.cardBorder),
          button(const ValueKey('floor-zoom-out'), Icons.remove, 'Zoom out', onOut),
        ],
      ),
    );
  }
}

/// Dots at every grid corner, so the map reads as a floor and not a list.
class _DotGridPainter extends CustomPainter {
  const _DotGridPainter({required this.color, required this.cell, required this.origin, required this.dot});

  final Color color;
  final double cell;
  final double origin;
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.35);
    for (var x = origin; x <= size.width; x += cell) {
      for (var y = origin; y <= size.height; y += cell) {
        canvas.drawCircle(Offset(x, y), dot, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter old) =>
      old.color != color || old.cell != cell || old.origin != origin || old.dot != dot;
}

/// One table on the map.
class FloorTableTile extends StatelessWidget {
  const FloorTableTile({
    super.key,
    required this.table,
    required this.size,
    required this.compact,
    required this.selected,
    required this.now,
    required this.onTap,
    this.reservationLabel,
  });

  final FloorTable table;
  final double size;
  final bool compact;
  final bool selected;
  final DateTime now;
  final VoidCallback onTap;
  final String? reservationLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final style = tileStyle(table, now);
    final colours = toneColorsOf(context, style.tone);
    final order = table.order;
    final minutes = minutesOpen(table, now);
    final round = table.shape == 'ROUND';
    final long = table.shape == 'LONG';
    final radius = round
        ? size / 2
        : long
            ? t.radius.pill
            : t.radius.md;
    final fg = colours.foreground;
    final seated = isSeated(table);

    final semantics = [
      table.name,
      style.label,
      if (order != null) '${order.covers} guests',
      if (minutes != null && seated) formatMinutes(minutes),
      if (order != null) formatWire(order.grandTotal),
      if (order?.waiterName != null) 'server ${order!.waiterName}',
      if (reservationLabel != null) reservationLabel!,
    ].join(', ');

    final Widget content;
    if (compact) {
      content = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(table.name, maxLines: 1, style: text.labelLarge?.copyWith(color: fg)),
          Icon(style.icon, size: t.typography.label.size, color: fg),
          if (seated && minutes != null)
            Text(formatMinutes(minutes), maxLines: 1, style: text.labelSmall?.copyWith(color: fg)),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: round ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  table.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge?.copyWith(color: fg),
                ),
              ),
              if (order?.waiterName != null) ...[
                SizedBox(width: t.spacing.xs),
                ServerDot(name: order!.waiterName!),
              ],
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(style.icon, size: t.typography.caption.size, color: fg),
              SizedBox(width: t.spacing.xs),
              Flexible(
                child: Text(style.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: fg)),
              ),
            ],
          ),
          if (order != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.person_outline, size: t.typography.caption.size, color: fg),
                Flexible(
                  child: Text(
                  [
                    '${order.covers}',
                    if (minutes != null) formatMinutes(minutes),
                  ].join(' · '),
                  key: ValueKey('floor-tile-meta-${table.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(color: fg, fontFeatures: kTabularFigures),
                  ),
                ),
              ],
            ),
          if (order != null)
            Text(
              formatWire(order.grandTotal),
              maxLines: 1,
              style: text.labelLarge?.copyWith(color: fg, fontFeatures: kTabularFigures),
            )
          else if (reservationLabel != null)
            Text(reservationLabel!, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: text.labelSmall?.copyWith(color: fg))
          else
            Text('${table.seats} seats', maxLines: 1, style: text.labelSmall?.copyWith(color: fg)),
          TableGuestBadges(tableId: table.id, status: table.status),
        ],
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: colours.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(
            color: selected ? t.color.border.focus : fg.withValues(alpha: 0.5),
            width: selected ? t.borderWidth.thick * 2 : t.borderWidth.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Padding(
              padding: EdgeInsets.all(round ? t.spacing.md : t.spacing.sm),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: round ? Alignment.center : Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: size - 2 * t.spacing.sm),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Server initials in a coloured circle; the same server always gets the same colour.
class ServerDot extends StatelessWidget {
  const ServerDot({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final palette = serverColours(context.ext);
    final (bg, fg) = palette[serverColorIndex(name, palette.length)];
    return Tooltip(
      message: name,
      child: Container(
        width: PosTokens.serverDot,
        height: PosTokens.serverDot,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Text(initialsOf(name), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg)),
      ),
    );
  }
}

/// List view: open checks, longest open first.
class FloorCheckList extends StatelessWidget {
  const FloorCheckList({super.key, required this.tables, required this.now, required this.onTable});

  final List<FloorTable> tables;
  final DateTime now;
  final ValueChanged<FloorTable> onTable;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final checks = openChecks(tables);
    if (checks.isEmpty) {
      return const EmptyState(
        title: 'No open checks',
        message: 'Tables with an open order show here, longest open first.',
        icon: Icons.receipt_long_outlined,
      );
    }
    return ListView.separated(
      key: const ValueKey('floor-list'),
      itemCount: checks.length,
      separatorBuilder: (_, __) => SizedBox(height: t.spacing.sm),
      itemBuilder: (context, i) {
        final table = checks[i];
        final order = table.order!;
        final style = tileStyle(table, now);
        final colours = toneColorsOf(context, style.tone);
        final minutes = minutesOpen(table, now);
        return Material(
          key: ValueKey('floor-check-${table.id}'),
          color: pos.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.radius.md),
            side: BorderSide(color: pos.cardBorder, width: t.borderWidth.hairline),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(t.radius.md),
            onTap: () => onTable(table),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: PosTokens.tillTarget),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                child: Row(
                  children: [
                    Icon(style.icon, color: colours.foreground),
                    SizedBox(width: t.spacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(table.name, style: text.labelLarge),
                          Text(
                            [
                              style.label,
                              '${order.covers} guests',
                              if (minutes != null) formatMinutes(minutes),
                              if (order.orderNumber.isNotEmpty) 'Order #${order.orderNumber}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (order.waiterName != null) ...[
                      ServerDot(name: order.waiterName!),
                      SizedBox(width: t.spacing.sm),
                    ],
                    Text(formatWire(order.grandTotal),
                        style: text.labelLarge?.copyWith(fontFeatures: kTabularFigures)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
