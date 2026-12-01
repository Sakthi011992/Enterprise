import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/ledger_models.dart';
import '../data/ledger_providers.dart';
import '../data/ledger_repository.dart';
import '../domain/ledger_rules.dart';
import 'ledger_l10n.dart';
import 'ledger_widgets.dart';

enum _BankFilter { unmatched, matched, ignored, all }

/// Bank reconciliation tab: import a statement CSV, then match each line to
/// ledger lines (several lines that add up, or one card/UPI settlement with
/// its fee), unmatch, ignore, or turn a payment into an expense (PLAN 2.7).
class BankReconTab extends ConsumerStatefulWidget {
  const BankReconTab({super.key});

  @override
  ConsumerState<BankReconTab> createState() => _BankReconTabState();
}

class _BankReconTabState extends ConsumerState<BankReconTab> {
  _BankFilter _filter = _BankFilter.unmatched;
  bool _importing = false;
  String? _busyId;
  String? _error;
  BankImportResult? _result;

  Future<void> _import() async {
    final l = context.accLedgerL10n;
    final file = await ref.read(ledgerCsvPickerProvider)();
    if (file == null || !mounted) return;
    setState(() {
      _importing = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await ref.read(ledgerRepositoryProvider).importBankCsv(file.bytes, filename: file.name);
      if (!mounted) return;
      setState(() => _result = result);
      ref.invalidate(ledgerBankLinesProvider);
    } catch (e) {
      if (mounted) setState(() => _error = ledgerErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _run(BankLine line, Future<void> Function() action, String toast) async {
    final l = context.accLedgerL10n;
    setState(() {
      _busyId = line.id;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      ref.invalidate(ledgerBankLinesProvider);
      ref.invalidate(ledgerAccountsProvider);
      showAppToast(context, toast);
    } catch (e) {
      if (mounted) setState(() => _error = ledgerErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _match(BankLine line) async {
    final l = context.accLedgerL10n;
    final done = await showDialog<bool>(context: context, builder: (_) => _MatchDialog(line: line));
    if (done != true || !mounted) return;
    ref.invalidate(ledgerBankLinesProvider);
    ref.invalidate(ledgerAccountsProvider);
    showAppToast(context, l.acc_l_bank_matched_toast);
  }

  Future<void> _createExpense(BankLine line) async {
    final l = context.accLedgerL10n;
    final done = await showDialog<bool>(context: context, builder: (_) => _ExpenseDialog(line: line));
    if (done != true || !mounted) return;
    ref.invalidate(ledgerBankLinesProvider);
    ref.invalidate(ledgerAccountsProvider);
    showAppToast(context, l.acc_l_bank_expense_toast);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final canEdit = can(ref, Perm.accountingLedger, AccessLevel.edit);
    final lines = ref.watch(ledgerBankLinesProvider);
    final repo = ref.read(ledgerRepositoryProvider);

    return LedgerScroll(
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (canEdit)
              AppButton(
                key: const ValueKey('bank-import'),
                label: l.acc_l_bank_import,
                icon: Icons.upload_file_outlined,
                variant: AppButtonVariant.primary,
                loading: _importing,
                onPressed: _import,
              ),
            Text(l.acc_l_bank_import_hint, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        if (_result != null) ...[
          SizedBox(height: t.spacing.sm),
          InlineAlert(
            key: const ValueKey('bank-import-result'),
            tone: _result!.errors.isEmpty ? StatusTone.success : StatusTone.warning,
            message: [
              l.acc_l_bank_import_result(_result!.imported, _result!.duplicates),
              if (_result!.errors.isNotEmpty) l.acc_l_bank_import_errors(_result!.errors.take(5).join('; ')),
            ].join(' '),
          ),
        ],
        if (_error != null) ...[
          SizedBox(height: t.spacing.sm),
          InlineAlert(key: const ValueKey('bank-error'), message: _error!),
        ],
        SizedBox(height: t.spacing.md),
        LedgerAsync<List<BankLine>>(
          value: lines,
          onRetry: () => ref.invalidate(ledgerBankLinesProvider),
          builder: (all) {
            int count(_BankFilter f) => all.where((x) => _matches(f, x)).length;
            final shown = all.where((x) => _matches(_filter, x)).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  children: [
                    for (final f in _BankFilter.values)
                      ChoiceChip(
                        key: ValueKey('bank-filter-${f.name}'),
                        label: Text(l.acc_l_bank_filter(_filterLabel(l, f), count(f))),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                  ],
                ),
                SizedBox(height: t.spacing.md),
                if (shown.isEmpty)
                  EmptyState(
                    key: const ValueKey('bank-empty'),
                    title: all.isEmpty ? l.acc_l_bank_none : l.acc_l_bank_none_filter,
                  )
                else
                  for (final line in shown)
                    Padding(
                      padding: EdgeInsets.only(bottom: t.spacing.sm),
                      child: _BankCard(
                        line: line,
                        canEdit: canEdit,
                        busy: _busyId != null,
                        onMatch: () => _match(line),
                        onUnmatch: () => _run(line, () => repo.unmatchBankLine(line.id), l.acc_l_bank_unmatched_toast),
                        onIgnore: () => _run(line, () => repo.ignoreBankLine(line.id), l.acc_l_bank_ignored_toast),
                        onCreateExpense: () => _createExpense(line),
                      ),
                    ),
              ],
            );
          },
        ),
      ],
    );
  }

  static bool _matches(_BankFilter f, BankLine line) => switch (f) {
        _BankFilter.unmatched => line.isUnmatched,
        _BankFilter.matched => line.isMatched,
        _BankFilter.ignored => line.isIgnored,
        _BankFilter.all => true,
      };

  static String _filterLabel(AppLocalizations l, _BankFilter f) => switch (f) {
        _BankFilter.unmatched => l.acc_l_bank_unmatched,
        _BankFilter.matched => l.acc_l_bank_matched,
        _BankFilter.ignored => l.acc_l_bank_ignored,
        _BankFilter.all => l.acc_l_bank_all,
      };
}

class _BankCard extends StatelessWidget {
  const _BankCard({
    required this.line,
    required this.canEdit,
    required this.busy,
    required this.onMatch,
    required this.onUnmatch,
    required this.onIgnore,
    required this.onCreateExpense,
  });

  final BankLine line;
  final bool canEdit;
  final bool busy;
  final VoidCallback onMatch;
  final VoidCallback onUnmatch;
  final VoidCallback onIgnore;
  final VoidCallback onCreateExpense;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    final best = line.bestSuggestion;
    final fee = best != null && best.isClearing && line.isMoneyIn && best.paise > line.amountPaise
        ? best.paise - line.amountPaise
        : null;
    final (statusLabel, tone) = switch (line.status) {
      BankStatuses.matched => (l.acc_l_bank_matched, StatusTone.success),
      BankStatuses.ignored => (l.acc_l_bank_ignored, StatusTone.neutral),
      _ => (l.acc_l_bank_unmatched, StatusTone.warning),
    };
    return LedgerSurface(
      key: ValueKey('bank-line-${line.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(shortDate(line.date), style: text.bodySmall),
                    Text(line.description, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                    if (line.reference != null) Text(l.acc_l_bank_ref(line.reference!), style: text.bodySmall),
                  ],
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    line.isMoneyIn
                        ? l.acc_l_bank_money_in(inr(line.amountPaise))
                        : l.acc_l_bank_money_out(inr(line.amountPaise)),
                    key: ValueKey('bank-amount-${line.id}'),
                    style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: t.spacing.xs),
                  StatusBadge(label: statusLabel, tone: tone),
                ],
              ),
            ],
          ),
          if (line.isUnmatched && best != null) ...[
            SizedBox(height: t.spacing.sm),
            Text(
              l.acc_l_bank_suggested(best.narration, best.score),
              key: ValueKey('bank-suggestion-${line.id}'),
              style: text.bodySmall?.copyWith(color: t.color.content.secondary),
            ),
            if (fee != null)
              Text(
                l.acc_l_bank_fee_line(inr(fee)),
                key: ValueKey('bank-fee-${line.id}'),
                style: text.bodySmall?.copyWith(color: t.color.content.secondary),
              ),
          ],
          if (line.isMatched && line.matchedSummary != null) ...[
            SizedBox(height: t.spacing.sm),
            Text(
              l.acc_l_bank_matched_to(line.matchedSummary!),
              key: ValueKey('bank-matched-${line.id}'),
              style: text.bodySmall?.copyWith(color: t.color.content.secondary),
            ),
          ],
          if (canEdit && !line.isIgnored) ...[
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                if (line.isUnmatched) ...[
                  AppButton(
                    key: ValueKey('bank-match-${line.id}'),
                    label: l.acc_l_bank_match,
                    variant: AppButtonVariant.primary,
                    size: AppControlSize.sm,
                    onPressed: busy ? null : onMatch,
                  ),
                  if (!line.isMoneyIn)
                    AppButton(
                      key: ValueKey('bank-expense-${line.id}'),
                      label: l.acc_l_bank_create_expense,
                      size: AppControlSize.sm,
                      onPressed: busy ? null : onCreateExpense,
                    ),
                  AppButton(
                    key: ValueKey('bank-ignore-${line.id}'),
                    label: l.acc_l_bank_ignore,
                    size: AppControlSize.sm,
                    onPressed: busy ? null : onIgnore,
                  ),
                ] else
                  AppButton(
                    key: ValueKey('bank-unmatch-${line.id}'),
                    label: l.acc_l_bank_unmatch,
                    size: AppControlSize.sm,
                    onPressed: busy ? null : onUnmatch,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// --- Match dialog -----------------------------------------------------------------

class _MatchDialog extends ConsumerStatefulWidget {
  const _MatchDialog({required this.line});

  final BankLine line;

  @override
  ConsumerState<_MatchDialog> createState() => _MatchDialogState();
}

class _MatchDialogState extends ConsumerState<_MatchDialog> {
  late final Future<List<BankSuggestion>> _candidates =
      ref.read(ledgerRepositoryProvider).bankCandidates(widget.line);
  late final Set<String> _selected = {
    if (widget.line.bestSuggestion != null) widget.line.bestSuggestion!.journalLineId,
  };
  bool _busy = false;
  String? _error;

  /// Suggestions first (best score first), then the other candidates by date.
  List<BankSuggestion> _merged(List<BankSuggestion> candidates) {
    final byId = {for (final c in candidates) c.journalLineId: c};
    for (final s in widget.line.suggestions) {
      byId[s.journalLineId] = s;
    }
    final all = byId.values.toList()
      ..sort((a, b) {
        final c = b.score.compareTo(a.score);
        return c != 0 ? c : a.date.compareTo(b.date);
      });
    return all;
  }

  Future<void> _submit() async {
    final l = context.accLedgerL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(ledgerRepositoryProvider).matchBankLine(widget.line.id, _selected.toList());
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
    final text = Theme.of(context).textTheme;
    final line = widget.line;
    return FutureBuilder<List<BankSuggestion>>(
      future: _candidates,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final all = _merged(snapshot.data ?? const []);
        final chosen = [for (final s in all) if (_selected.contains(s.journalLineId)) s];
        final check = checkBankMatch(
          line.amountPaise,
          [for (final s in chosen) (paise: s.paise, accountKey: s.accountKey)],
        );
        return LedgerDialogFrame(
          maxWidth: 640,
          title: l.acc_l_match_title,
          actions: [
            AppButton(
              key: const ValueKey('match-cancel'),
              label: l.acc_l_cancel,
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            ),
            AppButton(
              key: const ValueKey('match-confirm'),
              label: l.acc_l_bank_match,
              variant: AppButtonVariant.primary,
              loading: _busy,
              onPressed: check.ok && !_busy ? _submit : null,
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(line.description, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              Text(
                l.acc_l_match_bank_amount(
                  line.isMoneyIn ? l.acc_l_bank_money_in(inr(line.amountPaise)) : l.acc_l_bank_money_out(inr(line.amountPaise)),
                ),
                key: const ValueKey('match-bank-amount'),
                style: text.bodyMedium,
              ),
              SizedBox(height: t.spacing.sm),
              Text(l.acc_l_match_pick, style: text.bodySmall),
              SizedBox(height: t.spacing.xs),
              if (loading)
                const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
              else if (snapshot.hasError)
                InlineAlert(message: ledgerErrorMessage(l, snapshot.error!))
              else if (all.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
                  child: Text(l.acc_l_match_none, key: const ValueKey('match-none'), style: text.bodyMedium),
                )
              else
                for (final s in all) _candidateRow(context, s),
              SizedBox(height: t.spacing.sm),
              _summary(context, l, line, check),
              if (_error != null) ...[
                SizedBox(height: t.spacing.sm),
                InlineAlert(key: const ValueKey('match-error'), message: _error!),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _candidateRow(BuildContext context, BankSuggestion s) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    final on = _selected.contains(s.journalLineId);
    void toggle() => setState(() {
          if (!_selected.remove(s.journalLineId)) _selected.add(s.journalLineId);
          _error = null;
        });
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('match-cand-${s.journalLineId}'),
        onTap: _busy ? null : toggle,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
          child: Row(
            children: [
              Checkbox(value: on, onChanged: _busy ? null : (_) => toggle()),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.narration, style: text.bodyMedium),
                    Text(
                      [
                        if (s.date.isNotEmpty) shortDate(s.date),
                        if (s.accountName != null) s.accountName!,
                      ].join(' · '),
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(inr(s.paise), style: text.bodyMedium),
                  if (s.score > 0) Text(l.acc_l_match_score(s.score), style: text.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, AppLocalizations l, BankLine line, BankMatchCheck check) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final Widget status;
    switch (check.kind) {
      case BankMatchKind.exact:
        status = StatusBadge(
          key: const ValueKey('match-exact'),
          label: l.acc_l_match_exact,
          tone: StatusTone.success,
        );
      case BankMatchKind.clearingFee:
        status = StatusBadge(
          key: const ValueKey('match-fee'),
          label: l.acc_l_match_fee(inr(check.diffPaise)),
          tone: StatusTone.info,
        );
      case BankMatchKind.mismatch:
        status = StatusBadge(
          key: const ValueKey('match-mismatch'),
          label: l.acc_l_match_off_by(inr(check.diffPaise.abs())),
          tone: StatusTone.danger,
        );
      case BankMatchKind.empty:
        status = Text(l.acc_l_match_select, key: const ValueKey('match-empty'), style: text.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LedgerDivider(),
        SizedBox(height: t.spacing.xs),
        Row(
          children: [
            Expanded(child: Text(l.acc_l_match_selected, style: text.bodyMedium)),
            Text(
              inr(check.selectedPaise),
              key: const ValueKey('match-selected-total'),
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        if (check.kind == BankMatchKind.clearingFee) ...[
          Row(
            children: [
              Expanded(child: Text(l.acc_l_match_received, style: text.bodyMedium)),
              Text(inr(line.amountPaise), key: const ValueKey('match-received'), style: text.bodyMedium),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text(l.acc_l_match_fee_label, style: text.bodyMedium)),
              Text(inr(check.diffPaise), key: const ValueKey('match-fee-amount'), style: text.bodyMedium),
            ],
          ),
        ],
        SizedBox(height: t.spacing.xs),
        Align(alignment: Alignment.centerLeft, child: status),
      ],
    );
  }
}

// --- Create expense -------------------------------------------------------------------

class _ExpenseDialog extends ConsumerStatefulWidget {
  const _ExpenseDialog({required this.line});

  final BankLine line;

  @override
  ConsumerState<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<_ExpenseDialog> {
  late final TextEditingController _paidTo = TextEditingController(text: widget.line.description);
  String? _category;
  bool _busy = false;
  String? _error;
  String? _paidToError;

  @override
  void dispose() {
    _paidTo.dispose();
    super.dispose();
  }

  Future<void> _submit(String category) async {
    final l = context.accLedgerL10n;
    final paidTo = _paidTo.text.trim();
    if (paidTo.isEmpty) {
      setState(() => _paidToError = l.acc_l_expense_paid_to_required);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _paidToError = null;
    });
    try {
      await ref
          .read(ledgerRepositoryProvider)
          .createExpenseFromBankLine(widget.line.id, category: category, paidTo: paidTo);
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
    final config = ref.watch(ledgerConfigProvider);
    final categories = config.valueOrNull?.expenseCategories ?? const <LedgerExpenseCategory>[];
    final category = categories.any((c) => c.key == _category)
        ? _category
        : (categories.isEmpty ? null : categories.first.key);
    return LedgerDialogFrame(
      title: l.acc_l_expense_title,
      actions: [
        AppButton(
          key: const ValueKey('expense-cancel'),
          label: l.acc_l_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('expense-save'),
          label: l.acc_l_expense_create,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: category == null || _busy ? null : () => _submit(category),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.acc_l_expense_summary(inr(widget.line.amountPaise), shortDate(widget.line.date)),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          SizedBox(height: t.spacing.sm),
          if (config.hasError)
            InlineAlert(message: ledgerErrorMessage(l, config.error!))
          else
            AppSelect<String>(
              key: const ValueKey('expense-category'),
              label: l.acc_l_expense_category,
              value: category,
              items: [for (final c in categories) AppSelectItem(c.key, c.name)],
              onChanged: (v) => setState(() => _category = v),
            ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('expense-paid-to'),
            label: l.acc_l_expense_paid_to,
            controller: _paidTo,
            errorText: _paidToError,
            onChanged: (_) => setState(() => _paidToError = null),
          ),
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(key: const ValueKey('expense-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}
