import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/ledger_models.dart';
import '../data/ledger_providers.dart';
import '../data/ledger_repository.dart';
import '../domain/ledger_rules.dart';
import 'ledger_l10n.dart';
import 'ledger_widgets.dart';

final _journalProvider = FutureProvider.autoDispose.family<JournalView, String>(
  (ref, id) => ref.watch(ledgerRepositoryProvider).journal(id),
);

/// Journal detail as a bottom sheet: header, lines with totals and, for a
/// journal that can still be reversed, the Reverse action.
Future<void> showJournalSheet(BuildContext context, String journalId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (_) => JournalSheet(journalId: journalId),
    );

class JournalSheet extends ConsumerWidget {
  const JournalSheet({super.key, required this.journalId});

  final String journalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final value = ref.watch(_journalProvider(journalId));
    final canEdit = can(ref, Perm.accountingLedger, AccessLevel.edit);
    final maxHeight = MediaQuery.of(context).size.height * 0.85;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(t.spacing.lg),
        child: LedgerAsync<JournalView>(
          value: value,
          onRetry: () => ref.invalidate(_journalProvider(journalId)),
          builder: (j) => _JournalBody(journal: j, canEdit: canEdit),
        ),
      ),
    );
  }
}

class _JournalBody extends ConsumerWidget {
  const _JournalBody({required this.journal, required this.canEdit});

  final JournalView journal;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    Widget amountCell(String money) => SizedBox(
          width: 96,
          child: Text(
            parsePaise(money) == 0 ? '' : inrPlain(parsePaise(money) ?? 0),
            textAlign: TextAlign.end,
            style: text.bodyMedium,
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(journal.number, key: const ValueKey('jr-number'), style: text.titleLarge),
            StatusBadge(label: journalSourceLabel(l, journal.source)),
          ],
        ),
        SizedBox(height: t.spacing.xs),
        Text(shortDate(journal.date), style: text.bodySmall),
        SizedBox(height: t.spacing.xs),
        Text(journal.narration, key: const ValueKey('jr-narration'), style: text.bodyMedium),
        if (journal.reversalOfId != null) ...[
          SizedBox(height: t.spacing.sm),
          InlineAlert(
            key: const ValueKey('jr-reversal-of'),
            tone: StatusTone.info,
            message: l.acc_l_jr_reversal_of(journal.reversalOfNumber ?? journal.reversalOfId!),
          ),
        ],
        if (journal.reversedById != null) ...[
          SizedBox(height: t.spacing.sm),
          InlineAlert(
            key: const ValueKey('jr-reversed'),
            tone: StatusTone.warning,
            message: l.acc_l_jr_reversed,
          ),
        ],
        SizedBox(height: t.spacing.md),
        Row(
          children: [
            Expanded(child: Text(l.acc_l_col_account, style: text.labelMedium)),
            SizedBox(width: 96, child: Text(l.acc_l_col_debit, textAlign: TextAlign.end, style: text.labelMedium)),
            SizedBox(width: 96, child: Text(l.acc_l_col_credit, textAlign: TextAlign.end, style: text.labelMedium)),
          ],
        ),
        const LedgerDivider(),
        for (final line in journal.lines) ...[
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs + 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${line.accountCode} · ${line.accountName}', style: text.bodyMedium),
                      if (line.memo != null) Text(line.memo!, style: text.bodySmall),
                    ],
                  ),
                ),
                amountCell(line.debit),
                amountCell(line.credit),
              ],
            ),
          ),
          const LedgerDivider(),
        ],
        Padding(
          padding: EdgeInsets.symmetric(vertical: t.spacing.xs + 2),
          child: Row(
            children: [
              Expanded(child: Text(l.acc_l_total, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
              SizedBox(
                width: 96,
                child: Text(
                  inrPlain(journal.totalDebitPaise),
                  key: const ValueKey('jr-total-debit'),
                  textAlign: TextAlign.end,
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              SizedBox(
                width: 96,
                child: Text(
                  inrPlain(journal.totalCreditPaise),
                  key: const ValueKey('jr-total-credit'),
                  textAlign: TextAlign.end,
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: t.spacing.md),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            if (canEdit && journal.canReverse)
              AppButton(
                key: const ValueKey('jr-reverse'),
                label: l.acc_l_jr_reverse,
                variant: AppButtonVariant.danger,
                onPressed: () async {
                  final done = await showDialog<bool>(
                    context: context,
                    builder: (_) => _ReverseDialog(journal: journal),
                  );
                  if (done == true && context.mounted) {
                    refreshLedgerData(ref);
                    showAppToast(context, l.acc_l_jr_reversed_toast(journal.number));
                    Navigator.of(context).pop();
                  }
                },
              ),
            AppButton(
              key: const ValueKey('jr-close'),
              label: l.acc_l_close,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReverseDialog extends ConsumerStatefulWidget {
  const _ReverseDialog({required this.journal});

  final JournalView journal;

  @override
  ConsumerState<_ReverseDialog> createState() => _ReverseDialogState();
}

class _ReverseDialogState extends ConsumerState<_ReverseDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _reasonError;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l = context.accLedgerL10n;
    final reason = _reason.text.trim();
    if (reason.length < 3) {
      setState(() => _reasonError = l.acc_l_jr_reason_short);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _reasonError = null;
    });
    try {
      await ref.read(ledgerRepositoryProvider).reverseJournal(widget.journal.id, reason);
      if (mounted) Navigator.of(context).pop(true);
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
    return LedgerDialogFrame(
      title: l.acc_l_jr_reverse_title(widget.journal.number),
      actions: [
        AppButton(
          key: const ValueKey('jr-reverse-cancel'),
          label: l.acc_l_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('jr-reverse-confirm'),
          label: l.acc_l_jr_reverse,
          variant: AppButtonVariant.danger,
          loading: _busy,
          onPressed: _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.acc_l_jr_reverse_hint, style: Theme.of(context).textTheme.bodySmall),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('jr-reason'),
            label: l.acc_l_jr_reason,
            controller: _reason,
            errorText: _reasonError,
            onChanged: (_) => setState(() => _reasonError = null),
          ),
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(key: const ValueKey('jr-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}

// --- Manual journal ----------------------------------------------------------------

/// New manual journal. Resolves to the posted journal, or null when cancelled.
Future<JournalView?> showManualJournalDialog(BuildContext context) =>
    showDialog<JournalView>(context: context, builder: (_) => const _ManualJournalDialog());

class _LineControllers {
  _LineControllers() : debit = TextEditingController(), credit = TextEditingController();

  String? accountId;
  final TextEditingController debit;
  final TextEditingController credit;

  void dispose() {
    debit.dispose();
    credit.dispose();
  }
}

class _ManualJournalDialog extends ConsumerStatefulWidget {
  const _ManualJournalDialog();

  @override
  ConsumerState<_ManualJournalDialog> createState() => _ManualJournalDialogState();
}

class _ManualJournalDialogState extends ConsumerState<_ManualJournalDialog> {
  late final TextEditingController _date =
      TextEditingController(text: isoDate(ref.read(ledgerClockProvider)()));
  final _narration = TextEditingController();
  final List<_LineControllers> _lines = [_LineControllers(), _LineControllers()];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _date.dispose();
    _narration.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  JournalCheck get _check => checkJournal([
        for (final line in _lines)
          JournalLineInput(accountId: line.accountId, debit: line.debit.text, credit: line.credit.text),
      ]);

  bool get _headerValid => parseIsoDate(_date.text) != null && _narration.text.trim().isNotEmpty;

  void _touch() => setState(() => _error = null);

  Future<void> _post() async {
    final l = context.accLedgerL10n;
    final lines = <JournalDraftLine>[];
    for (final line in _lines) {
      final d = parsePaise(line.debit.text.trim().isEmpty ? '0' : line.debit.text) ?? 0;
      final c = parsePaise(line.credit.text.trim().isEmpty ? '0' : line.credit.text) ?? 0;
      lines.add(JournalDraftLine(
        accountId: line.accountId!,
        debit: d > 0 ? paiseText(d) : null,
        credit: c > 0 ? paiseText(c) : null,
      ));
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final posted = await ref.read(ledgerRepositoryProvider).createJournal(
            JournalDraft(date: _date.text.trim(), narration: _narration.text.trim(), lines: lines),
          );
      if (mounted) Navigator.of(context).pop(posted);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ledgerErrorMessage(l, e);
        });
      }
    }
  }

  Widget _lineCard(int index, List<LedgerAccount> accounts) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final line = _lines[index];
    final items = accountItems(accounts, onlyActive: true);
    final selected = items.any((i) => i.value == line.accountId) ? line.accountId : null;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: LedgerSurface(
        padding: EdgeInsets.all(t.spacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSelect<String>(
              key: ValueKey('mj-account-$index'),
              label: l.acc_l_mj_line_account(index + 1),
              value: selected,
              items: items,
              onChanged: (v) => setState(() {
                line.accountId = v;
                _error = null;
              }),
            ),
            SizedBox(height: t.spacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: AppTextField(
                    key: ValueKey('mj-debit-$index'),
                    label: l.acc_l_col_debit,
                    controller: line.debit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (v) {
                      if (v.trim().isNotEmpty && line.credit.text.isNotEmpty) line.credit.clear();
                      _touch();
                    },
                  ),
                ),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: AppTextField(
                    key: ValueKey('mj-credit-$index'),
                    label: l.acc_l_col_credit,
                    controller: line.credit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (v) {
                      if (v.trim().isNotEmpty && line.debit.text.isNotEmpty) line.debit.clear();
                      _touch();
                    },
                  ),
                ),
                IconButton(
                  key: ValueKey('mj-remove-$index'),
                  tooltip: l.acc_l_mj_remove_line,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _lines.length > 2
                      ? () => setState(() {
                            _lines.removeAt(index).dispose();
                            _error = null;
                          })
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final accounts = ref.watch(ledgerAccountsProvider);
    final check = _check;
    final canPost = !_busy && _headerValid && check.canPost;
    final diff = check.difference;
    return LedgerDialogFrame(
      maxWidth: 720,
      title: l.acc_l_mj_title,
      actions: [
        AppButton(
          key: const ValueKey('mj-cancel'),
          label: l.acc_l_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('mj-post'),
          label: l.acc_l_mj_post,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: canPost ? _post : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LedgerDateField(
            key: const ValueKey('mj-date'),
            label: l.acc_l_mj_date,
            controller: _date,
            errorText: parseIsoDate(_date.text) == null ? l.acc_l_date_invalid : null,
            onChanged: (_) => _touch(),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('mj-narration'),
            label: l.acc_l_mj_narration,
            controller: _narration,
            onChanged: (_) => _touch(),
          ),
          SizedBox(height: t.spacing.md),
          accounts.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => ErrorState(
              message: ledgerErrorMessage(l, e),
              onRetry: () => ref.invalidate(ledgerAccountsProvider),
            ),
            data: (list) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _lines.length; i++) _lineCard(i, list),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(
                    key: const ValueKey('mj-add-line'),
                    label: l.acc_l_mj_add_line,
                    icon: Icons.add,
                    size: AppControlSize.sm,
                    onPressed: () => setState(() => _lines.add(_LineControllers())),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.md),
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.acc_l_mj_total_debit(inr(check.totalDebit)), key: const ValueKey('mj-total-debit')),
              Text(l.acc_l_mj_total_credit(inr(check.totalCredit)), key: const ValueKey('mj-total-credit')),
              if (check.balanced)
                StatusBadge(
                  key: const ValueKey('mj-balanced'),
                  label: l.acc_l_mj_balanced,
                  tone: StatusTone.success,
                )
              else if (check.totalDebit != 0 || check.totalCredit != 0)
                StatusBadge(
                  key: const ValueKey('mj-unbalanced'),
                  label: l.acc_l_mj_out_by(inr(diff.abs())),
                  tone: StatusTone.danger,
                ),
            ],
          ),
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(key: const ValueKey('mj-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}
