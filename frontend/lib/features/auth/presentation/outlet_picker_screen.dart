import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/screen_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../ho/presentation/mo_l10n.dart';
import 'auth_scaffold.dart';

/// Shown after a password login when the user belongs to several outlets.
class OutletPickerScreen extends ConsumerWidget {
  const OutletPickerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final state = ref.watch(sessionProvider);
    final choice = state.pendingOutletChoice;

    if (choice == null) {
      return AuthScaffold(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmptyState(title: 'No outlet to choose', message: 'Sign in again to continue.'),
            SizedBox(height: t.spacing.md),
            AppButton(
              label: 'Back to sign in',
              variant: AppButtonVariant.primary,
              onPressed: () => context.go('/login'),
            ),
          ],
        ),
      );
    }

    return _Picker(choice: choice);
  }
}

class _Picker extends ConsumerStatefulWidget {
  const _Picker({required this.choice});

  final OutletChoice choice;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = ref.watch(sessionProvider);
    final lastId = ref.watch(sessionStoreProvider).lastOutletId;
    final all = widget.choice.outlets;
    // Last used first, then the default, then the rest as the server sent them.
    final sorted = [...all]..sort((a, b) {
        int rank(OutletAccess o) => o.id == lastId ? 0 : (o.isDefault ? 1 : 2);
        return rank(a).compareTo(rank(b));
      });
    final q = _query.trim().toLowerCase();
    final outlets = q.isEmpty
        ? sorted
        : sorted.where((o) => o.name.toLowerCase().contains(q) || o.code.toLowerCase().contains(q)).toList();
    return AuthScaffold(
      title: 'Pick an outlet',
      subtitle: 'You work at more than one outlet. Pick where you are today.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.error != null) ...[
            InlineAlert(message: state.error!, tone: StatusTone.danger),
            SizedBox(height: t.spacing.md),
          ],
          if (state.loading) ...[
            const LinearProgressIndicator(),
            SizedBox(height: t.spacing.md),
          ],
          if (all.length > SignInTokens.pickerSearchFrom) ...[
            AppTextField(
              key: const ValueKey('picker-search'),
              label: 'Search outlets',
              prefix: const Icon(Icons.search),
              onChanged: (v) => setState(() => _query = v),
            ),
            SizedBox(height: t.spacing.md),
          ],
          if (all.isEmpty)
            EmptyState(title: 'No outlets', message: 'Ask your admin to link you to an outlet.')
          else if (outlets.isEmpty)
            EmptyState(title: 'No outlet called "${_query.trim()}"', message: 'Try another name.')
          else
            for (final outlet in outlets) ...[
              _OutletCard(
                outlet: outlet,
                lastUsed: outlet.id == lastId,
                enabled: !state.loading,
                onTap: () => ref.read(sessionProvider.notifier).selectOutlet(outlet.id),
              ),
              SizedBox(height: t.spacing.sm),
            ],
          // phase 9 M-E: "All outlets (head office)" for anyone who holds ho.view at any outlet.
          if (all.any((o) => o.canHeadOffice) && q.isEmpty) ...[
            _HeadOfficeCard(
              enabled: !state.loading,
              onTap: () {
                final entry = all.firstWhere(
                  (o) => o.canHeadOffice && o.isDefault,
                  orElse: () => all.firstWhere((o) => o.canHeadOffice),
                );
                ref.read(sessionProvider.notifier).selectHeadOffice(entry.id);
              },
            ),
            SizedBox(height: t.spacing.sm),
          ],
          SizedBox(height: t.spacing.sm),
          AppButton(
            label: 'Back to sign in',
            variant: AppButtonVariant.ghost,
            onPressed: () {
              ref.read(sessionProvider.notifier).cancelOutletChoice();
              context.go('/login');
            },
          ),
        ],
      ),
    );
  }
}

/// Round icon tile at the start of a picker row.
class _RowIcon extends StatelessWidget {
  const _RowIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: SignInTokens.logoTile,
      height: SignInTokens.logoTile,
      decoration: BoxDecoration(color: context.ext.accentSubtle, shape: BoxShape.circle),
      child: Icon(icon, size: t.typography.title.size, color: context.ext.onAccentSubtle),
    );
  }
}

/// "All outlets (head office)": opens the consolidated dashboard (phase 9 M-E).
class _HeadOfficeCard extends StatelessWidget {
  const _HeadOfficeCard({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    return AppCard(
      key: const ValueKey('mo-picker-ho'),
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radius.md),
        onTap: enabled ? onTap : null,
        child: Row(
          children: [
            const _RowIcon(Icons.domain_outlined),
            SizedBox(width: t.spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.mo_picker_ho_title, style: Theme.of(context).textTheme.titleSmall),
                  Text(l.mo_picker_ho_subtitle, style: TextStyle(color: t.color.content.secondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: t.color.content.secondary),
          ],
        ),
      ),
    );
  }
}

class _OutletCard extends StatelessWidget {
  const _OutletCard({required this.outlet, required this.enabled, required this.onTap, this.lastUsed = false});

  final OutletAccess outlet;
  final bool enabled;
  final bool lastUsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final where = [outlet.code, if (outlet.isFranchise) 'Franchise', outlet.persona.name].join(' · ');
    final String? note = lastUsed
        ? 'Last used'
        : outlet.isCentralKitchen
            ? 'Kitchen only'
            : null;
    return AppCard(
      key: ValueKey('picker-outlet-${outlet.id}'),
      child: Container(
        decoration: lastUsed
            ? BoxDecoration(
                border: Border.all(color: t.color.background.accent, width: t.borderWidth.thick),
                borderRadius: BorderRadius.circular(t.radius.md),
              )
            : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(t.radius.md),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: EdgeInsets.all(lastUsed ? t.spacing.xs : 0),
            child: Row(
              children: [
                _RowIcon(outlet.isCentralKitchen ? Icons.soup_kitchen_outlined : Icons.storefront_outlined),
                SizedBox(width: t.spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(outlet.name, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(where, style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size)),
                      // phase 9 M-E: live line ("Open · 22 tables occupied") when the server sends it.
                      if (outlet.live != null)
                        Text(
                          moLiveLine(context.moL10n, outlet.live!.dayStatus, outlet.live!.occupiedTables),
                          key: ValueKey('mo-picker-live-${outlet.id}'),
                          style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                        ),
                    ],
                  ),
                ),
                if (note != null)
                  Text(note,
                      key: ValueKey('picker-note-${outlet.id}'),
                      style: TextStyle(
                        fontSize: t.typography.caption.size,
                        fontWeight: FontWeight.w700,
                        color: lastUsed ? context.ext.onAccentSubtle : t.color.content.secondary,
                      )),
                SizedBox(width: t.spacing.xs),
                Icon(Icons.chevron_right, color: t.color.content.secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
