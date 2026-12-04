import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/ledger_models.dart';
import '../data/ledger_providers.dart';
import '../domain/ledger_rules.dart';
import 'ledger_l10n.dart';
import 'ledger_widgets.dart';

enum _PlView { pl, trial }

/// Profit & loss tab: period presets (this month, last month, FY to date,
/// custom), income, cost of goods, gross profit with margin %, expenses by
/// category, net profit and a comparison column; plus the trial balance with
/// its debits-equal-credits check (PLAN 2.5).
class ProfitLossTab extends ConsumerStatefulWidget {
  const ProfitLossTab({super.key});

  @override
  ConsumerState<ProfitLossTab> createState() => _ProfitLossTabState();
}

class _ProfitLossTabState extends ConsumerState<ProfitLossTab> {
  _PlView _view = _PlView.pl;
  PlPreset _preset = PlPreset.thisMonth;
  late final TextEditingController _from;
  late final TextEditingController _to;
  late final TextEditingController _asOf;
  late String _customFrom;
  late String _customTo;
  late String _asOfApplied;
  String? _rangeError;
  String? _asOfError;

  @override
  void initState() {
    super.initState();
    final now = ref.read(ledgerClockProvider)();
    final month = presetRange(PlPreset.thisMonth, now)!;
    _customFrom = month.from;
    _customTo = month.to;
    _from = TextEditingController(text: month.from);
    _to = TextEditingController(text: month.to);
    _asOfApplied = isoDate(DateTime(now.year, now.month, now.day));
    _asOf = TextEditingController(text: _asOfApplied);
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _asOf.dispose();
    super.dispose();
  }

  ({String from, String to}) _range(int fyMonth) {
    if (_preset == PlPreset.custom) return (from: _customFrom, to: _customTo);
    return presetRange(_preset, ref.read(ledgerClockProvider)(), fyStartMonth: fyMonth)!;
  }

  void _applyCustom() {
    final l = context.accLedgerL10n;
    final problem = dateRangeProblem(_from.text.trim(), _to.text.trim());
    setState(() {
      if (problem != null) {
        _rangeError = problem == 'order' ? l.acc_l_range_order : l.acc_l_date_invalid;
        return;
      }
      _rangeError = null;
      _customFrom = _from.text.trim();
      _customTo = _to.text.trim();
    });
  }

  void _applyAsOf() {
    final l = context.accLedgerL10n;
    setState(() {
      if (parseIsoDate(_asOf.text.trim()) == null) {
        _asOfError = l.acc_l_date_invalid;
        return;
      }
      _asOfError = null;
      _asOfApplied = _asOf.text.trim();
    });
  }

  String _presetLabel(AppLocalizations l, PlPreset p) => switch (p) {
        PlPreset.thisMonth => l.acc_l_pl_this_month,
        PlPreset.lastMonth => l.acc_l_pl_last_month,
        PlPreset.fyToDate => l.acc_l_pl_fy_to_date,
        PlPreset.custom => l.acc_l_pl_custom,
      };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final fyMonth = ref.watch(ledgerConfigProvider).valueOrNull?.financialYearStartMonth ?? 4;
    return LedgerScroll(
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            ChoiceChip(
              key: const ValueKey('pl-view-pl'),
              label: Text(l.acc_l_pl_view_pl),
              selected: _view == _PlView.pl,
              onSelected: (_) => setState(() => _view = _PlView.pl),
            ),
            ChoiceChip(
              key: const ValueKey('pl-view-trial'),
              label: Text(l.acc_l_pl_view_trial),
              selected: _view == _PlView.trial,
              onSelected: (_) => setState(() => _view = _PlView.trial),
            ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        if (_view == _PlView.pl) ..._plChildren(context, l, fyMonth) else ..._trialChildren(context, l),
      ],
    );
  }

  List<Widget> _plChildren(BuildContext context, AppLocalizations l, int fyMonth) {
    final t = context.tokens;
    final range = _range(fyMonth);
    final report = ref.watch(ledgerPlProvider((range.from, range.to)));
    return [
      Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        children: [
          for (final p in PlPreset.values)
            ChoiceChip(
              key: ValueKey('pl-preset-${p.name}'),
              label: Text(_presetLabel(l, p)),
              selected: _preset == p,
              onSelected: (_) => setState(() => _preset = p),
            ),
        ],
      ),
      if (_preset == PlPreset.custom) ...[
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            SizedBox(
              width: 190,
              child: LedgerDateField(
                key: const ValueKey('pl-from'),
                label: l.acc_l_from,
                controller: _from,
                errorText: _rangeError,
              ),
            ),
            SizedBox(
              width: 190,
              child: LedgerDateField(key: const ValueKey('pl-to'), label: l.acc_l_to, controller: _to),
            ),
            AppButton(key: const ValueKey('pl-apply'), label: l.acc_l_apply, onPressed: _applyCustom),
          ],
        ),
      ],
      SizedBox(height: t.spacing.md),
      LedgerAsync<PlReport>(
        value: report,
        onRetry: () => ref.invalidate(ledgerPlProvider((range.from, range.to))),
        builder: (r) => _PlTable(report: r),
      ),
    ];
  }

  List<Widget> _trialChildren(BuildContext context, AppLocalizations l) {
    final t = context.tokens;
    final tb = ref.watch(ledgerTrialBalanceProvider(_asOfApplied));
    return [
      Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          SizedBox(
            width: 190,
            child: LedgerDateField(
              key: const ValueKey('tb-asof'),
              label: l.acc_l_pl_as_of,
              controller: _asOf,
              errorText: _asOfError,
            ),
          ),
          AppButton(key: const ValueKey('tb-apply'), label: l.acc_l_apply, onPressed: _applyAsOf),
        ],
      ),
      SizedBox(height: t.spacing.md),
      LedgerAsync<TrialBalance>(
        value: tb,
        onRetry: () => ref.invalidate(ledgerTrialBalanceProvider(_asOfApplied)),
        builder: (data) => _TrialTable(data: data),
      ),
    ];
  }
}

/// One P&L line across the two periods.
class _MergedRow {
  const _MergedRow(this.code, this.name, this.current, this.previous);

  final String code;
  final String name;
  final int current;
  final int previous;
}

List<_MergedRow> _merge(List<PlRow> current, List<PlRow>? previous) {
  final out = <_MergedRow>[];
  final prev = {for (final r in previous ?? const <PlRow>[]) r.code: r};
  final seen = <String>{};
  for (final r in current) {
    seen.add(r.code);
    out.add(_MergedRow(r.code, r.name, r.paise, prev[r.code]?.paise ?? 0));
  }
  for (final r in previous ?? const <PlRow>[]) {
    if (!seen.contains(r.code)) out.add(_MergedRow(r.code, r.name, 0, r.paise));
  }
  out.sort((a, b) => a.code.compareTo(b.code));
  return out;
}

class _PlTable extends StatelessWidget {
  const _PlTable({required this.report});

  final PlReport report;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    // Narrower amount columns on a phone so the labels keep some room.
    final col = MediaQuery.of(context).size.width < 520 ? 100.0 : 118.0;
    final r = report;
    final c = r.comparison;
    final hasPrev = c != null;

    Widget cell(int? paise, {Key? key, bool bold = false}) => SizedBox(
          width: col,
          child: paise == null
              ? null
              : Text(
                  inr(paise),
                  key: key,
                  textAlign: TextAlign.end,
                  style: text.bodyMedium?.copyWith(
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                    color: paise < 0 ? t.color.content.danger : t.color.content.primary,
                  ),
                ),
        );

    Widget line(String label, int current, int? previous, {Key? key, Key? amountKey, bool bold = false, bool indent = false}) {
      return Padding(
        key: key,
        padding: EdgeInsets.symmetric(vertical: t.spacing.xs + 2, horizontal: t.spacing.md),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: indent ? t.spacing.md : 0),
                child: Text(
                  label,
                  style: text.bodyMedium?.copyWith(fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
            ),
            cell(current, key: amountKey, bold: bold),
            if (hasPrev) cell(previous ?? 0, bold: bold),
          ],
        ),
      );
    }

    Widget section(String title) => Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.md, t.spacing.xs),
          child: Text(title, style: text.labelLarge?.copyWith(color: t.color.content.secondary)),
        );

    List<Widget> rows(List<PlRow> current, List<PlRow>? previous) => [
          for (final m in _merge(current, previous))
            line(m.name, m.current, hasPrev ? m.previous : null,
                key: ValueKey('pl-row-${m.code}'), indent: true),
        ];

    int prevOf(String Function(PlReport) f) => parsePaise(c == null ? null : f(c)) ?? 0;

    final marginCurrent = r.margin;
    final marginPrev = c?.margin;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.acc_l_pl_period(shortDate(r.from), shortDate(r.to)),
          key: const ValueKey('pl-period'),
          style: text.bodyMedium,
        ),
        if (c != null)
          Text(
            l.acc_l_pl_compare(shortDate(c.from), shortDate(c.to)),
            key: const ValueKey('pl-compare-period'),
            style: text.bodySmall?.copyWith(color: t.color.content.secondary),
          ),
        SizedBox(height: t.spacing.sm),
        LedgerSurface(
          padding: EdgeInsets.only(bottom: t.spacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                child: Row(
                  children: [
                    const Expanded(child: SizedBox.shrink()),
                    SizedBox(
                      width: col,
                      child: Text(l.acc_l_pl_this_period, textAlign: TextAlign.end, style: text.labelMedium),
                    ),
                    if (hasPrev)
                      SizedBox(
                        width: col,
                        child: Text(l.acc_l_pl_previous, textAlign: TextAlign.end, style: text.labelMedium),
                      ),
                  ],
                ),
              ),
              const LedgerDivider(),
              section(l.acc_l_pl_income),
              ...rows(r.income, c?.income),
              line(l.acc_l_pl_total_income, r.totalIncomePaise, c == null ? null : prevOf((x) => x.totalIncome),
                  key: const ValueKey('pl-total-income-row'),
                  amountKey: const ValueKey('pl-total-income'),
                  bold: true),
              section(l.acc_l_pl_cogs),
              ...rows(r.cogs, c?.cogs),
              line(l.acc_l_pl_total_cogs, parsePaise(r.totalCogs) ?? 0, c == null ? null : prevOf((x) => x.totalCogs),
                  amountKey: const ValueKey('pl-total-cogs'), bold: true),
              const LedgerDivider(),
              line(l.acc_l_pl_gross_profit, r.grossProfitPaise, c == null ? null : prevOf((x) => x.grossProfit),
                  key: const ValueKey('pl-gross-profit-row'),
                  amountKey: const ValueKey('pl-gross-profit'),
                  bold: true),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.acc_l_pl_margin(marginCurrent),
                        key: const ValueKey('pl-margin'),
                        style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                      ),
                    ),
                    if (marginPrev != null)
                      Text(
                        l.acc_l_pl_margin_previous(marginPrev),
                        key: const ValueKey('pl-margin-previous'),
                        style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                      ),
                  ],
                ),
              ),
              section(l.acc_l_pl_expenses),
              ...rows(r.expenses, c?.expenses),
              line(l.acc_l_pl_total_expenses, parsePaise(r.totalExpenses) ?? 0,
                  c == null ? null : prevOf((x) => x.totalExpenses),
                  amountKey: const ValueKey('pl-total-expenses'), bold: true),
              const LedgerDivider(),
              line(l.acc_l_pl_net_profit, r.netProfitPaise, c == null ? null : prevOf((x) => x.netProfit),
                  key: const ValueKey('pl-net-profit-row'),
                  amountKey: const ValueKey('pl-net-profit'),
                  bold: true),
            ],
          ),
        ),
      ],
    );
  }
}

class _TrialTable extends StatelessWidget {
  const _TrialTable({required this.data});

  final TrialBalance data;

  static const double _col = 110;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    Widget amount(String money, {Key? key, bool bold = false}) {
      final p = parsePaise(money) ?? 0;
      return SizedBox(
        width: _col,
        child: Text(
          p == 0 && !bold ? '' : inrPlain(p),
          key: key,
          textAlign: TextAlign.end,
          style: text.bodyMedium?.copyWith(fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l.acc_l_tb_as_of(shortDate(data.asOf)), style: text.bodyMedium),
            if (data.balanced)
              StatusBadge(
                key: const ValueKey('tb-balanced'),
                label: l.acc_l_tb_balanced,
                tone: StatusTone.success,
              )
            else
              StatusBadge(
                key: const ValueKey('tb-unbalanced'),
                label: l.acc_l_tb_out_by(inr(data.differencePaise.abs())),
                tone: StatusTone.danger,
              ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        LedgerSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                child: Row(
                  children: [
                    Expanded(child: Text(l.acc_l_col_account, style: text.labelMedium)),
                    SizedBox(
                      width: _col,
                      child: Text(l.acc_l_col_debit, textAlign: TextAlign.end, style: text.labelMedium),
                    ),
                    SizedBox(
                      width: _col,
                      child: Text(l.acc_l_col_credit, textAlign: TextAlign.end, style: text.labelMedium),
                    ),
                  ],
                ),
              ),
              for (final row in data.rows) ...[
                const LedgerDivider(),
                Padding(
                  key: ValueKey('tb-row-${row.code}'),
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs + 2),
                  child: Row(
                    children: [
                      Expanded(child: Text('${row.code} · ${row.name}', style: text.bodyMedium)),
                      amount(row.debit),
                      amount(row.credit),
                    ],
                  ),
                ),
              ],
              const LedgerDivider(),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(l.acc_l_total, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    amount(data.totalDebit, key: const ValueKey('tb-total-debit'), bold: true),
                    amount(data.totalCredit, key: const ValueKey('tb-total-credit'), bold: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
