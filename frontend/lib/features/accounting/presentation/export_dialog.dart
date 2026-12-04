import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/ledger_models.dart';
import '../data/ledger_providers.dart';
import '../data/ledger_repository.dart';
import '../domain/ledger_rules.dart';
import 'ledger_l10n.dart';
import 'ledger_widgets.dart';

/// "Export to Tally / Xero" (the `/accounting` header action): pick a date
/// range and Tally XML or the CSV journal, then the file is handed to the
/// user's device (a browser download on the web). PLAN 2.7, D-11.
Future<void> showAccountingExportDialog(BuildContext context) async {
  final l = context.accLedgerL10n;
  final saved = await showDialog<String>(context: context, builder: (_) => const _ExportDialog());
  if (saved != null && context.mounted) showAppToast(context, l.acc_l_export_saved(saved));
}

class _ExportDialog extends ConsumerStatefulWidget {
  const _ExportDialog();

  @override
  ConsumerState<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<_ExportDialog> {
  late final TextEditingController _from;
  late final TextEditingController _to;
  ExportFormat _format = ExportFormat.tally;
  bool _busy = false;
  String? _error;
  String? _rangeError;

  @override
  void initState() {
    super.initState();
    final range = presetRange(PlPreset.thisMonth, ref.read(ledgerClockProvider)())!;
    _from = TextEditingController(text: range.from);
    _to = TextEditingController(text: range.to);
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    final l = context.accLedgerL10n;
    final from = _from.text.trim();
    final to = _to.text.trim();
    final problem = dateRangeProblem(from, to);
    if (problem != null) {
      setState(() => _rangeError = problem == 'order' ? l.acc_l_range_order : l.acc_l_date_invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _rangeError = null;
    });
    try {
      final file = await ref.read(ledgerRepositoryProvider).exportFile(format: _format, from: from, to: to);
      await ref.read(ledgerExportSaverProvider)(file);
      if (mounted) Navigator.of(context).pop(file.filename);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ledgerErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    return LedgerDialogFrame(
      title: l.acc_l_export_title,
      actions: [
        AppButton(
          key: const ValueKey('export-cancel'),
          label: l.acc_l_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('export-run'),
          label: l.acc_l_export_run,
          variant: AppButtonVariant.primary,
          icon: Icons.download_outlined,
          loading: _busy,
          onPressed: _export,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              SizedBox(
                width: 190,
                child: LedgerDateField(
                  key: const ValueKey('export-from'),
                  label: l.acc_l_from,
                  controller: _from,
                  errorText: _rangeError,
                ),
              ),
              SizedBox(
                width: 190,
                child: LedgerDateField(key: const ValueKey('export-to'), label: l.acc_l_to, controller: _to),
              ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Text(l.acc_l_export_format, style: text.labelLarge),
          SizedBox(height: t.spacing.xs),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              ChoiceChip(
                key: const ValueKey('export-format-tally'),
                label: Text(l.acc_l_export_tally),
                selected: _format == ExportFormat.tally,
                onSelected: _busy ? null : (_) => setState(() => _format = ExportFormat.tally),
              ),
              ChoiceChip(
                key: const ValueKey('export-format-csv'),
                label: Text(l.acc_l_export_csv),
                selected: _format == ExportFormat.csv,
                onSelected: _busy ? null : (_) => setState(() => _format = ExportFormat.csv),
              ),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            _format == ExportFormat.tally ? l.acc_l_export_tally_hint : l.acc_l_export_csv_hint,
            key: const ValueKey('export-hint'),
            style: text.bodySmall?.copyWith(color: t.color.content.secondary),
          ),
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(key: const ValueKey('export-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}
