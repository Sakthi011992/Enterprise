import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip, PosDialogFrame;
import '../data/outlet_prices_models.dart';
import '../data/outlet_prices_repository.dart';

/// "Adjust prices": an outlet, categories, a percent and a rounding step, a
/// preview table, then apply (PLAN 2.7). Pops `true` once applied.
class OutletPricesAdjustDialog extends ConsumerStatefulWidget {
  const OutletPricesAdjustDialog({
    super.key,
    required this.outlets,
    required this.categories,
    this.initialOutletId,
  });

  final List<OpOutlet> outlets;

  /// `(id, name)` pairs from the matrix.
  final List<(String, String)> categories;
  final String? initialOutletId;

  @override
  ConsumerState<OutletPricesAdjustDialog> createState() => _OutletPricesAdjustDialogState();
}

class _OutletPricesAdjustDialogState extends ConsumerState<OutletPricesAdjustDialog> {
  late String _outletId = widget.outlets.any((o) => o.id == widget.initialOutletId)
      ? widget.initialOutletId!
      : (widget.outlets.isEmpty ? '' : widget.outlets.first.id);
  late final Set<String> _categoryIds = {for (final c in widget.categories) c.$1};
  final _percent = TextEditingController();
  String _mode = 'PERCENT';
  String _rounding = 'NEAREST_5';
  List<OpBulkChange>? _preview;
  String? _percentError;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _percent.dispose();
    super.dispose();
  }

  void _invalidate() => setState(() {
        _preview = null;
        _error = null;
      });

  OpBulkRequest? _request({required bool dryRun}) {
    final l = context.moL10n;
    String? percent;
    if (_mode == 'PERCENT') {
      final v = double.tryParse(_percent.text.trim());
      if (v == null || v < -100 || v > 1000) {
        setState(() => _percentError = l.mo_adj_err_percent);
        return null;
      }
      percent = _percent.text.trim();
    }
    if (_categoryIds.isEmpty || _outletId.isEmpty) {
      setState(() => _error = l.mo_adj_err_categories);
      return null;
    }
    setState(() => _percentError = null);
    return OpBulkRequest(
      outletId: _outletId,
      categoryIds: [for (final c in widget.categories) if (_categoryIds.contains(c.$1)) c.$1],
      mode: _mode,
      percent: percent,
      rounding: _rounding,
      dryRun: dryRun,
    );
  }

  Future<void> _runPreview() async {
    final req = _request(dryRun: true);
    if (req == null) return;
    final l = context.moL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final changes = await ref.read(outletPricesRepositoryProvider).bulk(req);
      if (mounted) {
        setState(() {
          _preview = changes;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = moErrorMessage(l, e);
        });
      }
    }
  }

  Future<void> _apply() async {
    final req = _request(dryRun: false);
    if (req == null) return;
    final l = context.moL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(outletPricesRepositoryProvider).bulk(req);
      if (mounted) Navigator.of(context).pop(_preview?.length ?? 0);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = moErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    final preview = _preview;
    return PosDialogFrame(
      width: 680,
      title: l.mo_adj_title,
      subtitle: l.mo_adj_subtitle,
      actions: [
        AppButton(
          key: const ValueKey('mo-adj-cancel'),
          label: l.mo_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('mo-adj-preview'),
          label: l.mo_adj_preview,
          onPressed: _busy ? null : _runPreview,
        ),
        AppButton(
          key: const ValueKey('mo-adj-apply'),
          label: l.mo_adj_apply,
          variant: AppButtonVariant.primary,
          loading: _busy && preview != null,
          onPressed: (_busy || preview == null || preview.isEmpty) ? null : _apply,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            InlineAlert(key: const ValueKey('mo-adj-error'), message: _error!),
            SizedBox(height: t.spacing.md),
          ],
          AppSelect<String>(
            key: const ValueKey('mo-adj-outlet'),
            label: l.mo_adj_outlet,
            value: _outletId.isEmpty ? null : _outletId,
            items: [for (final o in widget.outlets) AppSelectItem<String>(o.id, '${o.name} (${o.code})')],
            onChanged: (v) {
              if (v == null) return;
              _outletId = v;
              _invalidate();
            },
          ),
          SizedBox(height: t.spacing.md),
          Text(l.mo_adj_categories, style: text.titleSmall),
          SizedBox(height: t.spacing.xs),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (final c in widget.categories)
                PosChoiceChip(
                  key: ValueKey('mo-adj-cat-${c.$1}'),
                  label: c.$2,
                  selected: _categoryIds.contains(c.$1),
                  onTap: () {
                    if (!_categoryIds.remove(c.$1)) _categoryIds.add(c.$1);
                    _invalidate();
                  },
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              PosChoiceChip(
                key: const ValueKey('mo-adj-mode-PERCENT'),
                label: l.mo_adj_mode_percent,
                selected: _mode == 'PERCENT',
                onTap: () {
                  _mode = 'PERCENT';
                  _invalidate();
                },
              ),
              PosChoiceChip(
                key: const ValueKey('mo-adj-mode-CLEAR'),
                label: l.mo_adj_mode_clear,
                selected: _mode == 'CLEAR',
                onTap: () {
                  _mode = 'CLEAR';
                  _invalidate();
                },
              ),
            ],
          ),
          if (_mode == 'PERCENT') ...[
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('mo-adj-percent'),
              label: l.mo_adj_percent,
              controller: _percent,
              hint: '10',
              helperText: l.mo_adj_percent_help,
              errorText: _percentError,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              onChanged: (_) => _invalidate(),
            ),
            SizedBox(height: t.spacing.md),
            AppSelect<String>(
              key: const ValueKey('mo-adj-rounding'),
              label: l.mo_adj_rounding,
              value: _rounding,
              items: [
                AppSelectItem<String>('NONE', l.mo_adj_round_none),
                AppSelectItem<String>('NEAREST_1', l.mo_adj_round_1),
                AppSelectItem<String>('NEAREST_5', l.mo_adj_round_5),
                AppSelectItem<String>('NEAREST_10', l.mo_adj_round_10),
              ],
              onChanged: (v) {
                if (v == null) return;
                _rounding = v;
                _invalidate();
              },
            ),
          ],
          if (preview != null) ...[
            SizedBox(height: t.spacing.lg),
            Text(l.mo_adj_preview_title(preview.length), key: const ValueKey('mo-adj-preview-count'), style: text.titleSmall),
            SizedBox(height: t.spacing.xs),
            if (preview.isEmpty)
              Text(l.mo_adj_preview_empty)
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: preview.length,
                  itemBuilder: (context, i) {
                    final c = preview[i];
                    return Container(
                      key: ValueKey('mo-adj-row-$i'),
                      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.color.border.subtle))),
                      child: Row(
                        children: [
                          Expanded(child: Text(c.name)),
                          Text(moMoney(c.from), style: TextStyle(color: t.color.content.secondary)),
                          const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.arrow_forward, size: 14)),
                          Text(
                            c.to == null ? l.mo_adj_to_base : moMoney(c.to),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
