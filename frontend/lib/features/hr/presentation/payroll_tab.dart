import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';

/// The Payroll export tab: period, format and outlet, a summary, blockers (missing clock-outs)
/// with a Fix attendance link, and the download. Only hours, overtime and tips leave the app.
class PayrollExportTab extends ConsumerStatefulWidget {
  const PayrollExportTab({super.key});

  @override
  ConsumerState<PayrollExportTab> createState() => _PayrollExportTabState();
}

class _PayrollExportTabState extends ConsumerState<PayrollExportTab> {
  late final TextEditingController _from;
  late final TextEditingController _to;
  late HrPayrollQuery _query;
  String _format = HrExportFormat.xlsx;
  String? _rangeError;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final (first, last) = monthBounds(ref.read(hrClockProvider)());
    _from = TextEditingController(text: first);
    _to = TextEditingController(text: last);
    final outlet = ref.read(sessionProvider).session?.outlet.id ?? '';
    _query = (first, last, outlet);
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _changed({String? outlet}) {
    final l = context.hrL10n;
    final from = _from.text.trim();
    final to = _to.text.trim();
    final problem = hrRangeProblem(from, to);
    setState(() {
      _error = null;
      if (problem != null) {
        _rangeError = problem == 'order' ? l.hr_err_range_order : l.hr_err_date_invalid;
        return;
      }
      _rangeError = null;
      _query = (from, to, outlet ?? _query.$3);
    });
  }

  Future<void> _export() async {
    final l = context.hrL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await ref.read(hrRepositoryProvider).payrollExport(
            from: _query.$1,
            to: _query.$2,
            format: _format,
            outletIds: _query.$3.isEmpty ? const [] : [_query.$3],
          );
      await ref.read(hrExportSaverProvider)(file);
      if (mounted) showAppToast(context, l.hr_pay_saved(file.filename));
    } catch (e) {
      if (mounted) {
        _error = hrErrorMessage(l, e);
        // The blockers may have changed since the preview.
        ref.invalidate(hrPayrollProvider);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final canExport = can(ref, Perm.hrPayroll, AccessLevel.edit);
    final session = ref.watch(sessionProvider.select((s) => s.session));
    final outlets = <String, String>{};
    if (session != null) {
      outlets[session.outlet.id] = session.outlet.name;
      for (final o in session.outlets) {
        outlets.putIfAbsent(o.id, () => o.name);
      }
    }
    if (_query.$3.isNotEmpty) outlets.putIfAbsent(_query.$3, () => _query.$3);
    final preview = ref.watch(hrPayrollProvider(_query));
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        HrSection(
          title: l.hr_pay_title(periodLabel(_query.$1, _query.$2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: [
                  HrSized(
                    width: 170,
                    child: HrDateField(
                      key: const ValueKey('hr-pay-from'),
                      label: l.hr_from,
                      controller: _from,
                      errorText: _rangeError,
                      onChanged: (_) => _changed(),
                    ),
                  ),
                  HrSized(
                    width: 170,
                    child: HrDateField(
                      key: const ValueKey('hr-pay-to'),
                      label: l.hr_to,
                      controller: _to,
                      onChanged: (_) => _changed(),
                    ),
                  ),
                  HrSized(
                    width: 220,
                    child: AppSelect<String>(
                      key: const ValueKey('hr-pay-format'),
                      label: l.hr_pay_format,
                      value: _format,
                      items: [for (final f in HrExportFormat.all) AppSelectItem<String>(f, hrFormatLabel(l, f))],
                      onChanged: (v) => setState(() => _format = v ?? _format),
                    ),
                  ),
                  if (outlets.isNotEmpty)
                    HrSized(
                      width: 220,
                      child: AppSelect<String>(
                        key: const ValueKey('hr-pay-outlet'),
                        label: l.hr_pay_outlets,
                        value: _query.$3.isEmpty ? null : _query.$3,
                        items: [for (final e in outlets.entries) AppSelectItem<String>(e.key, e.value)],
                        onChanged: (v) => _changed(outlet: v ?? ''),
                      ),
                    ),
                ],
              ),
              SizedBox(height: t.spacing.md),
              preview.when(
                loading: () => const HrLoading(),
                error: (e, _) => ErrorState(
                  message: hrErrorMessage(l, e),
                  onRetry: () => ref.invalidate(hrPayrollProvider),
                ),
                data: (p) => _Summary(
                  preview: p,
                  canExport: canExport,
                  busy: _busy,
                  error: _error,
                  onExport: _export,
                ),
              ),
              SizedBox(height: t.spacing.sm),
              Text(l.hr_pay_boundary, style: TextStyle(fontSize: 13, color: t.color.content.secondary)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary({
    required this.preview,
    required this.canExport,
    required this.busy,
    required this.error,
    required this.onExport,
  });

  final HrPayrollPreview preview;
  final bool canExport;
  final bool busy;
  final String? error;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final t = context.tokens;
    final blockers = preview.blockers;
    final names = <String>{for (final b in blockers) b.staffId}.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: t.spacing.md,
          runSpacing: t.spacing.sm,
          children: [
            HrSized(width: 220, child: HrStatTile(label: l.hr_pay_staff, value: '${preview.staffCount}', valueKey: const ValueKey('hr-pay-staff'))),
            HrSized(
              width: 220,
              child: HrStatTile(
                label: l.hr_pay_hours,
                value: '${groupIndian(preview.hours.round().toString())} · ${groupIndian(preview.overtime.round().toString())}',
                valueKey: const ValueKey('hr-pay-hours'),
              ),
            ),
            HrSized(
              width: 220,
              child: HrStatTile(
                label: l.hr_pay_tips,
                value: hrWire(preview.tipsAndService),
                valueKey: const ValueKey('hr-pay-tips'),
              ),
            ),
          ],
        ),
        if (blockers.isNotEmpty) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(
            key: const ValueKey('hr-pay-blockers'),
            message: l.hr_pay_blocked(
              names,
              [for (final b in blockers) '${b.name} ${hrShortDate(b.date)}'].join(', '),
            ),
          ),
        ],
        HrErrorLine(error),
        SizedBox(height: t.spacing.md),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            if (blockers.isNotEmpty)
              AppButton(
                key: const ValueKey('hr-pay-fix'),
                label: l.hr_pay_fix,
                onPressed: () => ref.read(hrTabRequestProvider.notifier).state = HrTab.attendance,
              ),
            if (canExport)
              AppButton(
                key: const ValueKey('hr-pay-export'),
                label: l.hr_pay_export,
                variant: AppButtonVariant.primary,
                icon: Icons.download_outlined,
                loading: busy,
                onPressed: (blockers.isNotEmpty || busy) ? null : onExport,
              ),
          ],
        ),
      ],
    );
  }
}
