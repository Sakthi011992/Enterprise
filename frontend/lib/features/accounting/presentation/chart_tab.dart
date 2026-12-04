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

/// Width below which an account row uses two lines.
const double _kNarrowRow = 600;

/// Chart of accounts tab: accounts by type as a tree with balances, add a
/// sub-account, edit name, Tally name and active. System accounts keep their
/// type and can't be deleted (there is no delete here at all).
class ChartOfAccountsTab extends ConsumerStatefulWidget {
  const ChartOfAccountsTab({super.key});

  @override
  ConsumerState<ChartOfAccountsTab> createState() => _ChartOfAccountsTabState();
}

class _ChartOfAccountsTabState extends ConsumerState<ChartOfAccountsTab> {
  final Set<String> _collapsed = {};

  Future<void> _add(LedgerAccount parent, List<LedgerAccount> all) async {
    final l = context.accLedgerL10n;
    final saved = await showDialog<LedgerAccount>(
      context: context,
      builder: (_) => AccountDialog(accounts: all, parent: parent),
    );
    if (saved == null || !mounted) return;
    ref.invalidate(ledgerAccountsProvider);
    showAppToast(context, l.acc_l_coa_added(saved.name));
  }

  Future<void> _edit(LedgerAccount account, List<LedgerAccount> all) async {
    final l = context.accLedgerL10n;
    final saved = await showDialog<LedgerAccount>(
      context: context,
      builder: (_) => AccountDialog(accounts: all, edit: account),
    );
    if (saved == null || !mounted) return;
    ref.invalidate(ledgerAccountsProvider);
    showAppToast(context, l.acc_l_coa_saved(saved.name));
  }

  /// The account rows of one type in tree order with their depth.
  List<(LedgerAccount, int)> _rows(List<LedgerAccount> all, String type) {
    final ofType = all.where((a) => a.type == type).toList();
    final ids = ofType.map((a) => a.id).toSet();
    final children = <String, List<LedgerAccount>>{};
    final roots = <LedgerAccount>[];
    for (final a in ofType) {
      if (a.parentId != null && ids.contains(a.parentId)) {
        children.putIfAbsent(a.parentId!, () => []).add(a);
      } else {
        roots.add(a);
      }
    }
    final out = <(LedgerAccount, int)>[];
    void walk(LedgerAccount a, int depth) {
      out.add((a, depth));
      if (_collapsed.contains(a.id)) return;
      for (final c in children[a.id] ?? const <LedgerAccount>[]) {
        walk(c, depth + 1);
      }
    }

    for (final r in roots) {
      walk(r, 0);
    }
    return out;
  }

  bool _hasChildren(List<LedgerAccount> all, LedgerAccount a) => all.any((c) => c.parentId == a.id);

  @override
  Widget build(BuildContext context) {
    final l = context.accLedgerL10n;
    final accounts = ref.watch(ledgerAccountsProvider);
    return LedgerAsync<List<LedgerAccount>>(
      value: accounts,
      onRetry: () => ref.invalidate(ledgerAccountsProvider),
      builder: (all) => _content(context, l, all),
    );
  }

  Widget _content(BuildContext context, AppLocalizations l, List<LedgerAccount> all) {
    final t = context.tokens;
    final canEdit = can(ref, Perm.accountingLedger, AccessLevel.edit);
    if (all.isEmpty) return EmptyState(title: l.acc_l_coa_empty);
    return LedgerScroll(
      children: [
        for (final type in AccountTypes.all) ...[
          if (all.any((a) => a.type == type)) ...[
            LedgerSectionTitle(accountTypeLabel(l, type)),
            LedgerSurface(
              key: ValueKey('coa-section-$type'),
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, row) in _rows(all, type).indexed) ...[
                    if (i > 0) const LedgerDivider(),
                    _AccountRow(
                      account: row.$1,
                      depth: row.$2,
                      expandable: _hasChildren(all, row.$1),
                      collapsed: _collapsed.contains(row.$1.id),
                      canEdit: canEdit,
                      onToggle: () => setState(() {
                        if (!_collapsed.remove(row.$1.id)) _collapsed.add(row.$1.id);
                      }),
                      onEdit: () => _edit(row.$1, all),
                      onAdd: () => _add(row.$1, all),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
          ],
        ],
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.depth,
    required this.expandable,
    required this.collapsed,
    required this.canEdit,
    required this.onToggle,
    required this.onEdit,
    required this.onAdd,
  });

  final LedgerAccount account;
  final int depth;
  final bool expandable;
  final bool collapsed;
  final bool canEdit;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.accLedgerL10n;
    final text = Theme.of(context).textTheme;
    final a = account;
    final muted = text.bodySmall?.copyWith(color: t.color.content.secondary);

    final toggle = SizedBox(
      width: 32,
      child: expandable
          ? IconButton(
              key: ValueKey('coa-toggle-${a.code}'),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              tooltip: collapsed ? l.acc_l_coa_expand : l.acc_l_coa_collapse,
              icon: Icon(collapsed ? Icons.chevron_right : Icons.expand_more),
              onPressed: onToggle,
            )
          : null,
    );

    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${a.code} · ${a.name}',
          style: text.bodyMedium?.copyWith(fontWeight: a.isGroup ? FontWeight.w700 : FontWeight.w400),
        ),
        if (a.tallyName != null && a.tallyName != a.name)
          Text(l.acc_l_coa_tally_line(a.tallyName!), style: muted),
      ],
    );

    final badges = Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      children: [
        if (a.isSystem) StatusBadge(label: l.acc_l_coa_system),
        if (!a.active) StatusBadge(label: l.acc_l_coa_inactive, tone: StatusTone.warning),
      ],
    );

    final balance = Text(
      inrText(a.balance),
      key: ValueKey('coa-balance-${a.code}'),
      textAlign: TextAlign.end,
      style: text.bodyMedium?.copyWith(
        fontWeight: a.isGroup ? FontWeight.w700 : FontWeight.w400,
        color: a.balancePaise < 0 ? t.color.content.danger : t.color.content.primary,
      ),
    );

    final actions = canEdit
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('coa-add-${a.code}'),
                tooltip: l.acc_l_coa_add_sub,
                icon: const Icon(Icons.add),
                onPressed: onAdd,
              ),
              IconButton(
                key: ValueKey('coa-edit-${a.code}'),
                tooltip: l.acc_l_coa_edit,
                icon: const Icon(Icons.edit_outlined),
                onPressed: onEdit,
              ),
            ],
          )
        : const SizedBox.shrink();

    return Opacity(
      opacity: a.active ? 1 : 0.65,
      child: Padding(
        key: ValueKey('coa-row-${a.code}'),
        padding: EdgeInsets.only(
          left: t.spacing.sm + depth * 20.0,
          right: t.spacing.xs,
          top: t.spacing.xs,
          bottom: t.spacing.xs,
        ),
        child: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth < _kNarrowRow) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                toggle,
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: t.spacing.xs + 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        name,
                        SizedBox(height: t.spacing.xs),
                        Wrap(
                          spacing: t.spacing.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [balance, badges],
                        ),
                      ],
                    ),
                  ),
                ),
                actions,
              ],
            );
          }
          return Row(
            children: [
              toggle,
              Expanded(child: name),
              badges,
              SizedBox(width: t.spacing.md),
              SizedBox(width: 130, child: balance),
              actions,
            ],
          );
        }),
      ),
    );
  }
}

/// Next free code under [parent]: ten above its largest numeric child, or the
/// parent code plus one when it has none.
String suggestAccountCode(LedgerAccount parent, List<LedgerAccount> all) {
  final taken = all.map((a) => a.code).toSet();
  final childCodes = [
    for (final a in all)
      if (a.parentId == parent.id) int.tryParse(a.code),
  ].whereType<int>().toList();
  final base = int.tryParse(parent.code);
  if (base == null) return '';
  var next = childCodes.isEmpty ? base + 1 : childCodes.reduce((a, b) => a > b ? a : b) + 10;
  while (taken.contains('$next')) {
    next++;
  }
  return '$next';
}

/// Add a sub-account (pass [parent]) or edit an account (pass [edit]).
/// Resolves to the saved account.
class AccountDialog extends ConsumerStatefulWidget {
  const AccountDialog({super.key, required this.accounts, this.parent, this.edit})
      : assert(parent != null || edit != null);

  final List<LedgerAccount> accounts;
  final LedgerAccount? parent;
  final LedgerAccount? edit;

  @override
  ConsumerState<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends ConsumerState<AccountDialog> {
  late final TextEditingController _code = TextEditingController(
    text: widget.parent == null ? '' : suggestAccountCode(widget.parent!, widget.accounts),
  );
  late final TextEditingController _name = TextEditingController(text: widget.edit?.name ?? '');
  late final TextEditingController _tally = TextEditingController(text: widget.edit?.tallyName ?? '');
  late bool _active = widget.edit?.active ?? true;
  late String _type = widget.edit?.type ?? widget.parent!.type;
  bool _busy = false;
  String? _error;
  String? _codeError;
  String? _nameError;

  bool get _isEdit => widget.edit != null;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _tally.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.accLedgerL10n;
    final code = _code.text.trim();
    final name = _name.text.trim();
    String? codeError;
    String? nameError;
    if (!_isEdit) {
      if (code.isEmpty || code.contains(' ')) {
        codeError = l.acc_l_coa_code_required;
      } else if (widget.accounts.any((a) => a.code.toLowerCase() == code.toLowerCase())) {
        codeError = l.acc_l_err_code_exists;
      }
    }
    if (name.isEmpty) nameError = l.acc_l_coa_name_required;
    if (codeError != null || nameError != null) {
      setState(() {
        _codeError = codeError;
        _nameError = nameError;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _codeError = null;
      _nameError = null;
    });
    final repo = ref.read(ledgerRepositoryProvider);
    try {
      final LedgerAccount saved;
      final edit = widget.edit;
      if (edit == null) {
        saved = await repo.createAccount(AccountDraft(
          code: code,
          name: name,
          type: _type,
          parentId: widget.parent!.id,
          tallyName: _tally.text.trim().isEmpty ? null : _tally.text.trim(),
        ));
      } else {
        final changes = <String, dynamic>{
          if (name != edit.name) 'name': name,
          if (_tally.text.trim() != (edit.tallyName ?? ''))
            'tallyName': _tally.text.trim().isEmpty ? null : _tally.text.trim(),
          if (_active != edit.active) 'active': _active,
          if (!edit.isSystem && _type != edit.type) 'type': _type,
        };
        if (changes.isEmpty) {
          if (mounted) Navigator.of(context).pop();
          return;
        }
        saved = await repo.updateAccount(edit.id, changes);
      }
      if (mounted) Navigator.of(context).pop(saved);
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
    final edit = widget.edit;
    // An account with a balance can't be switched off (the server refuses too).
    final cannotDeactivate = edit != null && edit.active && edit.balancePaise != 0;
    return LedgerDialogFrame(
      title: _isEdit
          ? l.acc_l_coa_edit_title(edit!.code)
          : l.acc_l_coa_add_title(widget.parent!.name),
      actions: [
        AppButton(
          key: const ValueKey('coa-cancel'),
          label: l.acc_l_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('coa-save'),
          label: l.acc_l_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_isEdit) ...[
            AppTextField(
              key: const ValueKey('coa-code'),
              label: l.acc_l_coa_code,
              controller: _code,
              errorText: _codeError,
              onChanged: (_) => setState(() => _codeError = null),
            ),
            SizedBox(height: t.spacing.sm),
          ],
          AppTextField(
            key: const ValueKey('coa-name'),
            label: l.acc_l_coa_name,
            controller: _name,
            errorText: _nameError,
            onChanged: (_) => setState(() => _nameError = null),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('coa-tally'),
            label: l.acc_l_coa_tally_name,
            helperText: l.acc_l_coa_tally_hint,
            controller: _tally,
          ),
          SizedBox(height: t.spacing.sm),
          if (_isEdit && !edit!.isSystem)
            AppSelect<String>(
              key: const ValueKey('coa-type'),
              label: l.acc_l_coa_type,
              value: _type,
              items: [for (final ty in AccountTypes.all) AppSelectItem(ty, accountTypeLabel(l, ty))],
              onChanged: (v) => setState(() => _type = v ?? _type),
            )
          else ...[
            Text(
              l.acc_l_coa_type_line(accountTypeLabel(l, _type)),
              key: const ValueKey('coa-type-fixed'),
              style: text.bodyMedium,
            ),
            if (_isEdit)
              Text(
                l.acc_l_coa_system_note,
                key: const ValueKey('coa-system-note'),
                style: text.bodySmall?.copyWith(color: t.color.content.secondary),
              ),
          ],
          if (_isEdit) ...[
            SizedBox(height: t.spacing.sm),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.acc_l_coa_active, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      if (cannotDeactivate)
                        Text(
                          l.acc_l_coa_has_balance_note,
                          key: const ValueKey('coa-balance-note'),
                          style: text.bodySmall,
                        ),
                    ],
                  ),
                ),
                Switch(
                  key: const ValueKey('coa-active'),
                  value: _active,
                  onChanged: cannotDeactivate ? null : (v) => setState(() => _active = v),
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(key: const ValueKey('coa-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}
