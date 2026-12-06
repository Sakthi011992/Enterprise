import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../domain/supply_rules.dart';
import 'incoming_tab.dart';
import 'indent_card.dart';
import 'indent_detail_dialog.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

enum _When { all, today, tomorrow }

/// Supply > Dispatch board: open requests by needed-by date, plus the pick
/// list that adds them up per stock item.
class BoardTab extends ConsumerStatefulWidget {
  const BoardTab({super.key});

  @override
  ConsumerState<BoardTab> createState() => _BoardTabState();
}

class _BoardTabState extends ConsumerState<BoardTab> {
  _When _when = _When.all;

  String? _date() {
    final now = ref.read(supplyClockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_when) {
      _When.all => null,
      _When.today => supDateWire(today),
      _When.tomorrow => supDateWire(today.add(const Duration(days: 1))),
    };
  }

  String _label(_When w) {
    final l = context.supL10n;
    return switch (w) {
      _When.all => l.sup_board_all_open,
      _When.today => l.sup_board_today,
      _When.tomorrow => l.sup_board_tomorrow,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.supplyDispatch, AccessLevel.edit);
    final date = _date();
    final async = ref.watch(supplyBoardProvider(date));
    return SupScroll(
      children: [
        Text(l.sup_board_hint, style: Theme.of(context).textTheme.bodySmall),
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final w in _When.values)
              PosChoiceChip(
                key: ValueKey('sup-board-when-${w.name}'),
                label: _label(w),
                selected: _when == w,
                onTap: () => setState(() => _when = w),
              ),
          ],
        ),
        SupAsync<SupplyBoard>(
          value: async,
          onRetry: () => ref.invalidate(supplyBoardProvider(date)),
          builder: (board) {
            if (board.indents.isEmpty) {
              return Padding(
                padding: EdgeInsets.only(top: t.spacing.lg),
                child: EmptyState(
                  key: const ValueKey('sup-board-empty'),
                  title: l.sup_board_empty,
                  message: l.sup_board_empty_hint,
                  icon: Icons.checklist_outlined,
                ),
              );
            }
            // Group by needed-by date, earliest first.
            final groups = <String, List<Indent>>{};
            for (final i in board.indents) {
              groups.putIfAbsent(i.neededBy, () => []).add(i);
            }
            final days = groups.keys.toList()..sort();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SupSectionTitle(l.sup_pick_list),
                _PickList(lines: board.pickList),
                for (final d in days) ...[
                  SupSectionTitle(l.sup_needed_by_on(supShortDate(d))),
                  for (final i in groups[d]!)
                    KeyedSubtree(
                      key: ValueKey('sup-board-indent-${i.id}'),
                      child: IndentCard(
                        indent: i,
                        counterpart: i.toOutletName,
                        onTap: () => showIndentDetailDialog(context, i.id),
                        actions: supplierActions(context, ref, i, canEdit: canEdit, keyPrefix: 'sup-board'),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PickList extends StatelessWidget {
  const _PickList({required this.lines});

  final List<PickLine> lines;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    return SupCard(
      child: Column(
        children: [
          for (var n = 0; n < lines.length; n++) ...[
            if (n > 0) const Divider(height: 1),
            Padding(
              key: ValueKey('sup-board-pick-${lines[n].stockItemId}'),
              padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
              child: Wrap(
                spacing: t.spacing.md,
                runSpacing: t.spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(lines[n].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    supQty(lines[n].qtyNum, lines[n].unit),
                    key: ValueKey('sup-board-pick-qty-${lines[n].stockItemId}'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(l.sup_pick_requests(lines[n].indents),
                      style: TextStyle(color: t.color.content.secondary)),
                  Text(l.sup_on_hand_qty(supQty(lines[n].onHandNum, lines[n].unit)),
                      style: TextStyle(color: t.color.content.secondary)),
                  if (lines[n].qtyNum > lines[n].onHandNum)
                    StatusBadge(
                      key: ValueKey('sup-board-short-${lines[n].stockItemId}'),
                      label: l.sup_pick_short_by(supQty(lines[n].qtyNum - lines[n].onHandNum, lines[n].unit)),
                      tone: StatusTone.warning,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
