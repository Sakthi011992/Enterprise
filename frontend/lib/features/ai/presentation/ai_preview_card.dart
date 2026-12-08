import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_l10n.dart';

const _pageSize = 50;

/// Preview of the change set: tabs, per-row issues, inline edit of rows that need input, "create missing
/// categories", "Skip rows with issues" and "Apply N changes".
class AiPreviewCard extends ConsumerStatefulWidget {
  const AiPreviewCard({super.key});

  @override
  ConsumerState<AiPreviewCard> createState() => _AiPreviewCardState();
}

class _AiPreviewCardState extends ConsumerState<AiPreviewCard> {
  int _shown = _pageSize;
  final Set<String> _editing = {};

  @override
  Widget build(BuildContext context) {
    final l = context.aiL10n;
    final t = context.tokens;
    final flow = ref.watch(aiFlowProvider);
    final ctrl = ref.read(aiFlowProvider.notifier);
    final preview = flow.preview;
    if (preview == null) return const SizedBox.shrink();
    final counts = flow.counts;
    final items = flow.itemsOn(flow.tab);
    final visible = items.take(_shown).toList();
    final isMenu = preview.kind == AiKinds.menu;
    final overLimit = preview.items.where((i) => i.issues.contains('OVER_LIMIT')).length;
    final hasUnknownCategory = preview.items.any((i) => i.issues.contains('UNKNOWN_CATEGORY'));
    final tabs = <(AiPreviewTab, String, int)>[
      (AiPreviewTab.created, l.ai_tab_new, counts.created),
      (AiPreviewTab.update, l.ai_tab_update, counts.update),
      (AiPreviewTab.needsInput, l.ai_tab_needs, counts.needsInput),
      (AiPreviewTab.all, l.ai_tab_all, counts.total),
    ];
    final tabKeys = {
      AiPreviewTab.created: 'ai-tab-new',
      AiPreviewTab.update: 'ai-tab-update',
      AiPreviewTab.needsInput: 'ai-tab-needs',
      AiPreviewTab.all: 'ai-tab-all',
    };

    return AppCard(
      title: preview.title.isEmpty ? l.ai_prev_title : '${l.ai_prev_title} · ${preview.title}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (final (tab, label, n) in tabs)
                PosChoiceChip(
                  key: ValueKey(tabKeys[tab]!),
                  label: l.ai_tab_count(label, n),
                  selected: flow.tab == tab,
                  onTap: () {
                    setState(() => _shown = _pageSize);
                    ctrl.setTab(tab);
                  },
                ),
            ],
          ),
          if (overLimit > 0) ...[
            SizedBox(height: t.spacing.md),
            InlineAlert(
              key: const ValueKey('ai-over-limit'),
              tone: StatusTone.warning,
              message: l.ai_over_limit(overLimit),
            ),
          ],
          SizedBox(height: t.spacing.md),
          if (items.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.md),
              child: Text(l.ai_rows_none, key: const ValueKey('ai-rows-none')),
            )
          else
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 860;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide) _HeaderRow(menu: isMenu),
                  for (final item in visible) ...[
                    _ItemRow(
                      key: ValueKey('ai-row-${item.id}'),
                      item: item,
                      menu: isMenu,
                      wide: wide,
                      createCategories: flow.createCategories,
                      editing: _editing.contains(item.id),
                      onToggleEdit: () => setState(() {
                        if (!_editing.remove(item.id)) _editing.add(item.id);
                      }),
                      onSaved: () => setState(() => _editing.remove(item.id)),
                    ),
                  ],
                ],
              );
            }),
          if (items.length > visible.length)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                key: const ValueKey('ai-more'),
                label: l.ai_show_more(items.length - visible.length),
                variant: AppButtonVariant.ghost,
                onPressed: () => setState(() => _shown += _pageSize),
              ),
            ),
          SizedBox(height: t.spacing.md),
          if (hasUnknownCategory)
            InkWell(
              onTap: () => ctrl.setCreateCategories(!flow.createCategories),
              child: Row(children: [
                Checkbox(
                  key: const ValueKey('ai-create-cats'),
                  value: flow.createCategories,
                  onChanged: (v) => ctrl.setCreateCategories(v ?? false),
                ),
                Expanded(child: Text(l.ai_create_cats)),
              ]),
            ),
          Text(
            l.ai_nothing_changes,
            key: const ValueKey('ai-nothing-changes'),
            style: TextStyle(color: t.color.content.secondary),
          ),
          SizedBox(height: t.spacing.sm),
          if (counts.needsInput > 0 && !flow.skipIssues)
            Padding(
              padding: EdgeInsets.only(bottom: t.spacing.sm),
              child: Text(
                l.ai_apply_blocked(counts.needsInput),
                key: const ValueKey('ai-apply-blocked'),
                style: TextStyle(color: context.ext.onWarningSubtle),
              ),
            ),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (counts.needsInput > 0)
                PosChoiceChip(
                  key: const ValueKey('ai-skip-issues'),
                  label: l.ai_skip_issues,
                  selected: flow.skipIssues,
                  onTap: () => ctrl.setSkipIssues(!flow.skipIssues),
                ),
              AppButton(
                key: const ValueKey('ai-apply'),
                label: l.ai_apply(flow.applyCount),
                variant: AppButtonVariant.primary,
                loading: flow.busy,
                onPressed: flow.canApply && !flow.busy ? ctrl.apply : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.menu});

  final bool menu;

  @override
  Widget build(BuildContext context) {
    final l = context.aiL10n;
    final t = context.tokens;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: t.color.content.secondary);
    Widget h(int flex, String s) => Expanded(flex: flex, child: Text(s, style: style));
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs),
      child: Row(children: [
        h(1, l.ai_col_row),
        h(3, l.ai_col_item),
        if (menu) ...[
          h(2, l.ai_col_category),
          h(1, l.ai_col_price),
          h(1, l.ai_col_30),
          h(1, l.ai_col_bottle),
          h(2, l.ai_col_tax),
        ] else
          h(4, l.ai_col_detail),
        h(3, l.ai_col_result),
      ]),
    );
  }
}

String _dash(String s) => s.isEmpty ? '—' : s;

/// First of the non-name fields of a non-menu row, for the "Detail" column.
String _detail(AiChangeItem i) {
  for (final k in ['persona', 'phone', 'email', 'unit', 'category', 'percentOff']) {
    final v = i.data[k];
    if (v != null && v.toString().isNotEmpty) return v.toString();
  }
  return '';
}

class _ItemRow extends ConsumerWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.menu,
    required this.wide,
    required this.createCategories,
    required this.editing,
    required this.onToggleEdit,
    required this.onSaved,
  });

  final AiChangeItem item;
  final bool menu;
  final bool wide;
  final bool createCategories;
  final bool editing;
  final VoidCallback onToggleEdit;
  final VoidCallback onSaved;

  List<String> get _issues =>
      [for (final x in item.issues) if (!(createCategories && x == 'UNKNOWN_CATEGORY')) x];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final issues = _issues;
    final blocked = item.needsInput && issues.isNotEmpty;
    final onlyOverLimit = issues.isNotEmpty && issues.every((x) => x == 'OVER_LIMIT');

    final result = Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!blocked)
          StatusBadge(
            key: ValueKey('ai-result-${item.id}'),
            label: item.action == 'SKIP' ? l.ai_res_skip : (item.isUpdate ? l.ai_res_update : l.ai_res_ready),
            tone: item.action == 'SKIP' ? StatusTone.neutral : (item.isUpdate ? StatusTone.info : StatusTone.success),
          )
        else
          for (final x in issues)
            StatusBadge(
              key: ValueKey('ai-issue-${item.id}-$x'),
              label: aiIssueLabel(l, x),
              tone: StatusTone.warning,
            ),
        if (blocked && !onlyOverLimit)
          AppButton(
            key: ValueKey('ai-edit-${item.id}'),
            label: l.ai_edit,
            icon: Icons.edit_outlined,
            size: AppControlSize.sm,
            variant: AppButtonVariant.ghost,
            onPressed: onToggleEdit,
          ),
      ],
    );

    final Widget body;
    if (wide) {
      Widget c(int flex, String s) => Expanded(flex: flex, child: Padding(padding: EdgeInsets.only(right: t.spacing.xs), child: Text(_dash(s), overflow: TextOverflow.ellipsis)));
      body = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        c(1, item.row?.toString() ?? ''),
        c(3, item.name),
        if (menu) ...[
          c(2, item.category),
          c(1, item.price),
          c(1, item.variantPrice('30 ml')),
          c(1, item.variantPrice('bottle')),
          c(2, item.taxClass),
        ] else
          c(4, _detail(item)),
        Expanded(flex: 3, child: result),
      ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          '${item.row == null ? '' : '${item.row} · '}${_dash(item.name)}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (menu)
          Text(
            [
              if (item.category.isNotEmpty) item.category,
              if (item.price.isNotEmpty) item.price,
              if (item.variantPrice('30 ml').isNotEmpty) '${l.ai_col_30} ${item.variantPrice('30 ml')}',
              if (item.variantPrice('bottle').isNotEmpty) '${l.ai_col_bottle} ${item.variantPrice('bottle')}',
              if (item.taxClass.isNotEmpty) item.taxClass,
            ].join(' · '),
            style: TextStyle(color: t.color.content.secondary),
          )
        else if (_detail(item).isNotEmpty)
          Text(_detail(item), style: TextStyle(color: t.color.content.secondary)),
        SizedBox(height: t.spacing.xs),
        result,
      ]);
    }

    return Container(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.color.border.subtle))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        body,
        if (editing && blocked) _RowEditor(item: item, menu: menu, onSaved: onSaved),
      ]),
    );
  }
}

/// Inline editor of one row: the fields the issues point at, "Update existing" / "Skip row" for duplicates, Save.
class _RowEditor extends ConsumerStatefulWidget {
  const _RowEditor({required this.item, required this.menu, required this.onSaved});

  final AiChangeItem item;
  final bool menu;
  final VoidCallback onSaved;

  @override
  ConsumerState<_RowEditor> createState() => _RowEditorState();
}

class _RowEditorState extends ConsumerState<_RowEditor> {
  late final _name = TextEditingController(text: widget.item.name);
  late final _category = TextEditingController(text: widget.item.category);
  late final _price = TextEditingController(text: widget.item.price);
  late final _ml30 = TextEditingController(text: widget.item.variantPrice('30 ml'));
  late final _bottle = TextEditingController(text: widget.item.variantPrice('bottle'));
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _price.dispose();
    _ml30.dispose();
    _bottle.dispose();
    super.dispose();
  }

  /// The existing variants as a map, so a list form from the server is kept.
  Map<String, String> _variants() {
    final v = widget.item.data['variants'];
    final out = <String, String>{};
    if (v is Map) {
      v.forEach((k, x) => out[k.toString()] = x?.toString() ?? '');
    } else if (v is List) {
      for (final e in v) {
        if (e is Map) out[e['label']?.toString() ?? ''] = e['price']?.toString() ?? '';
      }
    }
    return out;
  }

  Future<void> _save() async {
    final id = widget.item.id;
    final data = <String, dynamic>{'name': _name.text.trim()};
    if (widget.menu) {
      data['category'] = _category.text.trim();
      if (_price.text.trim().isNotEmpty || widget.item.data.containsKey('price')) data['price'] = _price.text.trim();
      final variants = _variants();
      if (_ml30.text.trim().isNotEmpty || variants.containsKey('30 ml')) variants['30 ml'] = _ml30.text.trim();
      if (_bottle.text.trim().isNotEmpty || variants.containsKey('bottle')) variants['bottle'] = _bottle.text.trim();
      if (variants.isNotEmpty) data['variants'] = variants;
    }
    setState(() => _saving = true);
    final ok = await ref.read(aiFlowProvider.notifier).editRow(id, data: data);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  Future<void> _action(String action) async {
    setState(() => _saving = true);
    final ok = await ref.read(aiFlowProvider.notifier).editRow(widget.item.id, action: action);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.aiL10n;
    final t = context.tokens;
    final id = widget.item.id;
    Widget field(String key, String label, TextEditingController c) => SizedBox(
          width: 190,
          child: AppTextField(key: ValueKey('ai-edit-$key-$id'), label: label, controller: c),
        );
    return Container(
      key: ValueKey('ai-editor-$id'),
      margin: EdgeInsets.only(top: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        color: t.color.background.surface,
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: [
          field('name', l.ai_field_name, _name),
          if (widget.menu) ...[
            field('category', l.ai_field_category, _category),
            field('price', l.ai_field_price, _price),
            field('30', l.ai_col_30, _ml30),
            field('bottle', l.ai_col_bottle, _bottle),
          ],
        ]),
        SizedBox(height: t.spacing.sm),
        Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: [
          if (widget.item.issues.contains('DUPLICATE')) ...[
            AppButton(
              key: ValueKey('ai-row-update-$id'),
              label: l.ai_row_update_existing,
              onPressed: _saving ? null : () => _action('UPDATE'),
            ),
            AppButton(
              key: ValueKey('ai-row-skip-$id'),
              label: l.ai_row_skip,
              onPressed: _saving ? null : () => _action('SKIP'),
            ),
          ],
          AppButton(
            key: ValueKey('ai-edit-save-$id'),
            label: l.ai_edit_save,
            variant: AppButtonVariant.primary,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ]),
      ]),
    );
  }
}
