import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../data/crm_models.dart';
import '../data/crm_repository.dart';
import '../domain/crm_rules.dart';
import 'crm_l10n.dart';

/// Adjust points (board "Adjust points"). Returns the updated customer, or
/// null when closed without saving.
Future<CrmCustomer?> showAdjustPointsDialog(BuildContext context, {required CrmCustomer customer}) =>
    showDialog<CrmCustomer>(
      context: context,
      builder: (_) => _AdjustPointsDialog(customer: customer),
    );

class _AdjustPointsDialog extends ConsumerStatefulWidget {
  const _AdjustPointsDialog({required this.customer});

  final CrmCustomer customer;

  @override
  ConsumerState<_AdjustPointsDialog> createState() => _AdjustPointsDialogState();
}

class _AdjustPointsDialogState extends ConsumerState<_AdjustPointsDialog> {
  final _points = TextEditingController();
  final _reason = TextEditingController();
  bool _touched = false;
  bool _saving = false;
  String? _serverError;

  @override
  void dispose() {
    _points.dispose();
    _reason.dispose();
    super.dispose();
  }

  AdjustError? get _error =>
      validateAdjust(points: _points.text, reason: _reason.text, balance: widget.customer.pointsBalance);

  Future<void> _save() async {
    final l = context.crmL10n;
    final points = int.parse(_points.text.trim().replaceFirst('+', ''));
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      final updated = await ref
          .read(crmRepositoryProvider)
          .adjustPoints(widget.customer.id, points: points, reason: _reason.text.trim());
      if (!mounted) return;
      showAppToast(context, l.crm_adjust_toast(widget.customer.name, formatCount(updated.pointsBalance)));
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _serverError = crmErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    final error = _error;
    final pointsError = _touched && (error == AdjustError.zero || error == AdjustError.notANumber ||
            error == AdjustError.tooLarge || error == AdjustError.negativeBalance)
        ? crmAdjustError(l, error!)
        : null;
    final reasonError = _touched && (error == AdjustError.reasonShort || error == AdjustError.reasonLong)
        ? crmAdjustError(l, error!)
        : null;
    return PosDialogFrame(
      title: l.crm_adjust_title,
      subtitle: l.crm_adjust_subtitle(widget.customer.name, formatCount(widget.customer.pointsBalance)),
      width: 440,
      actions: [
        AppButton(
          label: l.crm_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('crm-adjust-save'),
          label: l.crm_adjust_save,
          variant: AppButtonVariant.primary,
          loading: _saving,
          onPressed: error == null && !_saving ? _save : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('crm-adjust-points-field'),
            label: l.crm_adjust_points_label,
            hint: l.crm_adjust_points_hint,
            controller: _points,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            errorText: pointsError,
            onChanged: (_) => setState(() {
              _touched = true;
              _serverError = null;
            }),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('crm-adjust-reason-field'),
            label: l.crm_adjust_reason_label,
            hint: l.crm_adjust_reason_hint,
            controller: _reason,
            errorText: reasonError,
            onChanged: (_) => setState(() {
              _touched = true;
              _serverError = null;
            }),
          ),
          if (_serverError != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: _serverError!),
          ],
        ],
      ),
    );
  }
}

/// Erase confirm (type ERASE). Returns the anonymised customer, or null.
Future<CrmCustomer?> showEraseDialog(BuildContext context, {required CrmCustomer customer}) =>
    showDialog<CrmCustomer>(
      context: context,
      builder: (_) => _EraseDialog(customer: customer),
    );

class _EraseDialog extends ConsumerStatefulWidget {
  const _EraseDialog({required this.customer});

  final CrmCustomer customer;

  @override
  ConsumerState<_EraseDialog> createState() => _EraseDialogState();
}

class _EraseDialogState extends ConsumerState<_EraseDialog> {
  final _typed = TextEditingController();
  bool _erasing = false;
  String? _serverError;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _erase() async {
    final l = context.crmL10n;
    setState(() {
      _erasing = true;
      _serverError = null;
    });
    try {
      final erased = await ref.read(crmRepositoryProvider).erase(widget.customer.id);
      if (!mounted) return;
      showAppToast(context, l.crm_erase_toast);
      Navigator.of(context).pop(erased);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erasing = false;
        _serverError = crmErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    return PosDialogFrame(
      title: l.crm_erase_title(widget.customer.name),
      width: 460,
      actions: [
        AppButton(
          label: l.crm_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('crm-erase-confirm'),
          label: l.crm_erase_confirm,
          variant: AppButtonVariant.danger,
          loading: _erasing,
          onPressed: eraseConfirmed(_typed.text) && !_erasing ? _erase : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.crm_erase_message, style: TextStyle(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('crm-erase-field'),
            label: l.crm_erase_type_label(eraseWord),
            controller: _typed,
            onChanged: (_) => setState(() => _serverError = null),
          ),
          if (_serverError != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: _serverError!),
          ],
        ],
      ),
    );
  }
}

/// Reads a CSV file chosen by the user. Returns its text, or null when the
/// picker was cancelled. Replaceable in tests.
typedef CsvPicker = Future<String?> Function();

Future<String?> _pickCsvText() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['csv'],
    withData: true,
  );
  final bytes = result?.files.single.bytes;
  if (bytes == null) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

/// CSV import (board `Import`). Shows the result summary and returns the
/// result so the list can refresh, or null when nothing was imported.
Future<CrmImportResult?> showImportDialog(BuildContext context, {CsvPicker? pick}) =>
    showDialog<CrmImportResult>(
      context: context,
      builder: (_) => _ImportDialog(pick: pick ?? _pickCsvText),
    );

class _ImportDialog extends ConsumerStatefulWidget {
  const _ImportDialog({required this.pick});

  final CsvPicker pick;

  @override
  ConsumerState<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<_ImportDialog> {
  final _csv = TextEditingController();
  bool _busy = false;
  String? _error;
  CrmImportResult? _result;

  @override
  void dispose() {
    _csv.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final text = await widget.pick();
    if (text == null || !mounted) return;
    setState(() {
      _csv.text = text;
      _error = null;
    });
  }

  Future<void> _upload() async {
    final l = context.crmL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(crmRepositoryProvider).importCsv(csvBytes(_csv.text));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = crmErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    final result = _result;
    if (result != null) {
      return PosDialogFrame(
        title: l.crm_import_done_title,
        width: 460,
        actions: [
          AppButton(
            key: const ValueKey('crm-import-close'),
            label: l.crm_close,
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(context).pop(result),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.crm_import_summary(result.created, result.updated),
              key: const ValueKey('crm-import-summary'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (result.errors.isNotEmpty) ...[
              SizedBox(height: t.spacing.md),
              Text(l.crm_import_errors_title(result.errors.length),
                  style: TextStyle(color: t.color.content.secondary)),
              SizedBox(height: t.spacing.xs),
              for (final e in result.errors)
                Padding(
                  padding: EdgeInsets.only(bottom: t.spacing.xs),
                  child: Text(
                    l.crm_import_error_row(e.row, crmCodeMessage(l, e.code) ?? e.code),
                    key: ValueKey('crm-import-error-${e.row}'),
                  ),
                ),
            ],
          ],
        ),
      );
    }
    return PosDialogFrame(
      title: l.crm_import_title,
      subtitle: l.crm_import_hint,
      width: 520,
      actions: [
        AppButton(
          label: l.crm_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('crm-import-upload'),
          label: l.crm_import_upload,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _csv.text.trim().isEmpty || _busy ? null : _upload,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('crm-import-choose'),
              label: l.crm_import_choose,
              icon: Icons.upload_file,
              onPressed: _busy ? null : _choose,
            ),
          ),
          SizedBox(height: t.spacing.sm),
          TextField(
            key: const ValueKey('crm-import-text'),
            controller: _csv,
            minLines: 5,
            maxLines: 8,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              hintText: l.crm_import_paste_hint,
              border: const OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: _error!),
          ],
        ],
      ),
    );
  }
}
