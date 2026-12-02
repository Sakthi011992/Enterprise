import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/ledger_models.dart';
import '../data/ledger_providers.dart';
import '../domain/ledger_rules.dart';
import 'journal_dialogs.dart';
import 'ledger_l10n.dart';
import 'ledger_widgets.dart';

/// Ledger tab of `/accounting`: pick an account, a date range and optionally a
/// party, read the lines with their running balance, open a journal, post a
/// manual journal or reverse one (PLAN 2.5).
class LedgerTab extends ConsumerStatefulWidget {
  const LedgerTab({super.key});

  @override
  ConsumerState<LedgerTab> createState() => _LedgerTabState();
}

class _LedgerTabState extends ConsumerState<LedgerTab> {
  late final TextEditingController _from;
  late final TextEditingController _to;
  final _party = TextEditingController();

  String? _accountId;
  late String _appliedFrom;
  late String _appliedTo;
  String? _appliedParty;
  int _page = 1;
  String? _rangeError;

  @override
  void initState() {
    super.initState();
    final now = ref.read(ledgerClockProvider)();
    final range = presetRange(PlPreset.fyToDate, now)!;
    _from = TextEditingController(text: range.from);
    _to = TextEditingController(text: range.to);
    _appliedFrom = range.from;
    _appliedTo = range.to;
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _party.dispose();
    super.dispose();
  }

  void _apply() {
    final problem = dateRangeProblem(_from.text.trim(), _to.text.trim());
    final l = context.accLedgerL10n;
    setState(() {
      if (problem != null) {
        _rangeError = problem == 'order' ? l.acc_l_range_order : l.acc_l_date_invalid;
        return;
      }
      _rangeError = null;
      _appliedFrom = _from.text.trim();
      _appliedTo = _to.text.trim();
      final party = _party.text.trim();
      _appliedParty = party.isEmpty ? null : party;
      _page = 1;
    });
  }

  Future<void> _newJournal() async {
    final l = context.accLedgerL10n;
    final posted = await showManualJournalDialog(context);
    if (posted == null || !mounted) return;
    refreshLedgerData(ref);
    showAppToast(context, l.acc_l_mj_posted(posted.number));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accLedgerL10n;
    final accounts = ref.watch(ledgerAccountsProvider);
    return LedgerAsync<List<LedgerAccount>>(
      value: accounts,
      onRetry: () => ref.invalidate(ledgerAccountsProvider),
      builder: (list) => _content(context, l, list),
    );
  }

  Widget _content(BuildContext context, AppLocalizations l, List<LedgerAccount> list) {
    final t = context.tokens;
    final canEdit = can(ref, Perm.accountingLedger, AccessLevel.edit);
    final items = accountItems(list);
    if (items.isEmpty) return EmptyState(title: l.acc_l_ledger_no_accounts);
    final ids = items.map((i) => i.value).toSet();
    if (_accountId == null || !ids.contains(_accountId)) {
      final cash = list.where((a) => a.systemKey == 'CASH');
      _accountId = cash.isNotEmpty ? cash.first.id : items.first.value;
    }
    final query = (
      accountId: _accountId!,
      from: _appliedFrom,
      to: _appliedTo,
      partyId: _appliedParty,
      page: _page,
    );
    final page = ref.watch(ledgerPageProvider(query));

    return LedgerScroll(
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            SizedBox(
              width: 280,
              child: AppSelect<String>(
                key: const ValueKey('ledger-account'),
                label: l.acc_l_ledger_account,
                value: _accountId,
                items: items,
                onChanged: (v) => setState(() {
                  _accountId = v;
                  _page = 1;
                }),
              ),
            ),
            SizedBox(
              width: 190,
              child: LedgerDateField(
                key: const ValueKey('ledger-from'),
                label: l.acc_l_from,
                controller: _from,
                errorText: _rangeError,
              ),
            ),
            SizedBox(
              width: 190,
              child: LedgerDateField(
                key: const ValueKey('ledger-to'),
                label: l.acc_l_to,
                controller: _to,
              ),
            ),
            SizedBox(
              width: 200,
              child: AppTextField(
                key: const ValueKey('ledger-party'),
                label: l.acc_l_ledger_party,
                controller: _party,
                onSubmitted: (_) => _apply(),
              ),
            ),
            AppButton(
              key: const ValueKey('ledger-apply'),
              label: l.acc_l_apply,
              onPressed: _apply,
            ),
            if (canEdit)
              AppButton(
                key: const ValueKey('ledger-new-journal'),
                label: l.acc_l_ledger_new_journal,
                icon: Icons.add,
                variant: AppButtonVariant.primary,
                onPressed: _newJournal,
              ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        LedgerAsync<LedgerPage>(
          value: page,
          onRetry: () => ref.invalidate(ledgerPageProvider(query)),
          builder: (data) => _LedgerBody(
            page: data,
            onPage: (p) => setState(() => _page = p),
          ),
        ),
      ],
    );
  }
}

class _LedgerBody extends StatelessWidget {
  const _LedgerBody({required this.page, required this.onPage});

  final LedgerPage page;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= kLedgerWideTable;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l.acc_l_ledger_opening, style: text.bodyMedium)),
              Text(
                inrText(page.openingBalance),
                key: const ValueKey('ledger-opening'),
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          if (page.lines.isEmpty)
            EmptyState(title: l.acc_l_ledger_empty)
          else if (wide)
            _WideTable(lines: page.lines)
          else
            Column(children: [for (final line in page.lines) _LineCard(line: line)]),
          if (page.closingBalance != null) ...[
            SizedBox(height: t.spacing.sm),
            Row(
              children: [
                Expanded(child: Text(l.acc_l_ledger_closing, style: text.bodyMedium)),
                Text(
                  inrText(page.closingBalance),
                  key: const ValueKey('ledger-closing'),
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
          SizedBox(height: t.spacing.md),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              Text(l.acc_l_page_of(page.page, page.pageCount), key: const ValueKey('ledger-page')),
              Wrap(
                spacing: t.spacing.sm,
                children: [
                  AppButton(
                    key: const ValueKey('ledger-prev'),
                    label: l.acc_l_prev,
                    onPressed: page.hasPrevious ? () => onPage(page.page - 1) : null,
                  ),
                  AppButton(
                    key: const ValueKey('ledger-next'),
                    label: l.acc_l_next,
                    onPressed: page.hasNext ? () => onPage(page.page + 1) : null,
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    });
  }
}

String _partyLabel(LedgerLine line) => line.partyName ?? line.partyId ?? '';

class _WideTable extends StatelessWidget {
  const _WideTable({required this.lines});

  final List<LedgerLine> lines;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    Widget head(String s, {double? width, bool end = false}) {
      final w = Text(s, textAlign: end ? TextAlign.end : TextAlign.start, style: text.labelMedium);
      return width == null ? Expanded(child: w) : SizedBox(width: width, child: w);
    }

    return LedgerSurface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            child: Row(
              children: [
                head(l.acc_l_col_date, width: 100),
                head(l.acc_l_col_journal, width: 110),
                head(l.acc_l_col_narration),
                head(l.acc_l_col_party, width: 140),
                head(l.acc_l_col_debit, width: 120, end: true),
                head(l.acc_l_col_credit, width: 120, end: true),
                head(l.acc_l_col_balance, width: 130, end: true),
              ],
            ),
          ),
          for (final line in lines) ...[
            const LedgerDivider(),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: ValueKey('ledger-row-${line.id}'),
                onTap: () => showJournalSheet(context, line.journalId),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                  child: Row(
                    children: [
                      SizedBox(width: 100, child: Text(shortDate(line.date), style: text.bodyMedium)),
                      SizedBox(width: 110, child: Text(line.number, style: text.bodyMedium)),
                      Expanded(
                        child: Text(
                          line.memo == null ? line.narration : '${line.narration} · ${line.memo}',
                          style: text.bodyMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(
                        width: 140,
                        child: Text(_partyLabel(line), style: text.bodyMedium, overflow: TextOverflow.ellipsis),
                      ),
                      SizedBox(
                        width: 120,
                        child: MoneyText(line.debitPaise, plain: true, align: TextAlign.end),
                      ),
                      SizedBox(
                        width: 120,
                        child: MoneyText(line.creditPaise, plain: true, align: TextAlign.end),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text(
                          inrText(line.balance),
                          key: ValueKey('ledger-bal-${line.id}'),
                          textAlign: TextAlign.end,
                          style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({required this.line});

  final LedgerLine line;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('ledger-row-${line.id}'),
          borderRadius: BorderRadius.circular(t.radius.lg),
          onTap: () => showJournalSheet(context, line.journalId),
          child: LedgerSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(shortDate(line.date), style: text.bodySmall)),
                    Text(line.number, style: text.bodySmall),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(line.narration, style: text.bodyMedium),
                if (line.memo != null) Text(line.memo!, style: text.bodySmall),
                if (_partyLabel(line).isNotEmpty) Text(_partyLabel(line), style: text.bodySmall),
                SizedBox(height: t.spacing.sm),
                Wrap(
                  spacing: t.spacing.md,
                  runSpacing: t.spacing.xs,
                  children: [
                    if (line.debitPaise > 0) Text(l.acc_l_card_debit(inr(line.debitPaise))),
                    if (line.creditPaise > 0) Text(l.acc_l_card_credit(inr(line.creditPaise))),
                    Text(
                      l.acc_l_card_balance(inrText(line.balance)),
                      key: ValueKey('ledger-bal-${line.id}'),
                      style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
