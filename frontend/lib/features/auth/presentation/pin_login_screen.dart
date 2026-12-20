import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass.dart';
import '../../../core/ui/ui.dart';
import '../data/auth_repository.dart';
import 'auth_scaffold.dart';

/// Staff list for this tablet's outlet. Re-fetched when the screen opens.
final pinStaffProvider = FutureProvider.autoDispose<PinStaffList>((ref) {
  return ref.watch(authRepositoryProvider).pinStaff();
});

/// Staff PIN sign-in on a registered shared tablet.
class PinLoginScreen extends ConsumerStatefulWidget {
  const PinLoginScreen({super.key});

  @override
  ConsumerState<PinLoginScreen> createState() => _PinLoginScreenState();
}

class _PinLoginScreenState extends ConsumerState<PinLoginScreen> {
  final _deviceKey = TextEditingController();
  PinStaffMember? _selected;
  Timer? _ticker;
  String? _setupError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(sessionProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _deviceKey.dispose();
    super.dispose();
  }

  DateTime? _lockedUntil(SessionState state) {
    if (state.errorCode != 'PIN_LOCKED') return null;
    final raw = state.errorDetails?['lockedUntil'];
    return raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
  }

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final until = _lockedUntil(ref.read(sessionProvider));
      final remaining = until == null ? Duration.zero : until.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        _ticker?.cancel();
        _ticker = null;
        ref.read(sessionProvider.notifier).clearError();
      }
      setState(() {});
    });
  }

  String _mmss(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String? _pinError(SessionState state) {
    switch (state.errorCode) {
      case 'PIN_INVALID':
        final left = state.errorDetails?['attemptsLeft'];
        if (left is num) {
          final n = left.toInt();
          return n == 1 ? 'Wrong PIN. 1 attempt left.' : 'Wrong PIN. $n attempts left.';
        }
        return 'Wrong PIN.';
      case SessionErrorCode.network:
        return "Couldn't reach the server.";
      case 'PIN_LOCKED':
        return null; // shown as a banner with the countdown
      default:
        return state.error;
    }
  }

  Future<void> _saveDeviceKey() async {
    final value = _deviceKey.text.trim();
    if (value.isEmpty) {
      setState(() => _setupError = 'Paste the device key from the admin Devices screen.');
      return;
    }
    await ref.read(sessionStoreProvider).setDeviceKey(value);
    if (!mounted) return;
    setState(() => _setupError = null);
    ref.invalidate(pinStaffProvider);
  }

  Future<void> _resetDeviceKey() async {
    await ref.read(sessionStoreProvider).setDeviceKey(null);
    if (!mounted) return;
    ref.invalidate(pinStaffProvider);
    setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    ref.listen<SessionState>(sessionProvider, (prev, next) {
      if (next.errorCode == 'PIN_LOCKED') _startTicker();
    });
    final hasKey = ref.watch(sessionStoreProvider).deviceKey != null;

    if (!hasKey) return _buildSetup(context);

    final state = ref.watch(sessionProvider);
    final staff = ref.watch(pinStaffProvider);
    final list = staff.valueOrNull;

    // Loading, errors and an empty staff list keep the simple sign-in frame.
    if (list == null || list.staff.isEmpty) {
      return AuthScaffold(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            staff.when(
              loading: () => const DelayedSkeleton(child: SkeletonList(rows: 3)),
              error: (e, _) => _buildStaffError(context, e),
              data: (_) => const EmptyState(
                title: 'No staff can sign in here',
                message: 'Give a staff member a PIN from Users in the admin app.',
              ),
            ),
            SizedBox(height: t.spacing.lg),
            AppButton(
              label: 'Sign in with password',
              variant: AppButtonVariant.ghost,
              onPressed: () => context.go('/login'),
            ),
          ],
        ),
      );
    }
    return _buildPicker(context, list, state);
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length.clamp(0, 2)).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _avatar(BuildContext context, String name, double size) {
    final t = context.tokens;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: context.ext.accentSubtle, shape: BoxShape.circle),
      child: Text(
        _initials(name),
        style: TextStyle(
          color: t.color.border.accent,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
  }

  /// "Pick your face": a grid on tablets, a row of names on a phone.
  Widget _buildPicker(BuildContext context, PinStaffList list, SessionState state) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= SignInTokens.splitBreakpoint;
    final selected = _selected ?? (list.staff.length == 1 ? list.staff.first : null);

    BoxDecoration panel() => BoxDecoration(
          color: context.pos.card,
          borderRadius: BorderRadius.circular(t.radius.lg),
          border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
        );

    final pad = selected == null
        ? Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.touch_app_outlined, size: PinTokens.avatar * 0.6, color: t.color.content.muted),
              SizedBox(height: t.spacing.sm),
              Text('Tap your name', style: text.titleMedium),
            ],
          )
        : _pinPad(context, selected, state);

    if (wide) {
      return Scaffold(
        backgroundColor: t.color.background.canvas,
        body: GlassBackdrop(
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(t.spacing.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.all(t.spacing.lg),
                      decoration: panel(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Who is signing in?', style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                          SizedBox(height: t.spacing.xs),
                          Text('${list.outletName} · tap your name', style: TextStyle(color: t.color.content.secondary)),
                          SizedBox(height: t.spacing.md),
                          Expanded(
                            child: GridView.extent(
                              maxCrossAxisExtent: PinTokens.faceTileWidth,
                              mainAxisSpacing: t.spacing.sm,
                              crossAxisSpacing: t.spacing.sm,
                              childAspectRatio: 1,
                              children: [for (final m in list.staff) _faceTile(context, m, m.userId == selected?.userId)],
                            ),
                          ),
                          AppButton(
                            label: 'Sign in with password',
                            variant: AppButtonVariant.ghost,
                            onPressed: () => context.go('/login'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: t.spacing.md),
                  Container(
                    width: PinTokens.padPanelWidth,
                    padding: EdgeInsets.all(t.spacing.lg),
                    decoration: panel(),
                    child: Center(child: SingleChildScrollView(child: pad)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: t.color.background.canvas,
      body: GlassBackdrop(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: PinTokens.nameChipRow,
                child: ListView.separated(
                  key: const ValueKey('pin-names'),
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                  itemCount: list.staff.length,
                  separatorBuilder: (_, __) => SizedBox(width: t.spacing.sm),
                  itemBuilder: (context, i) {
                    final m = list.staff[i];
                    final on = m.userId == selected?.userId;
                    return ChoiceChip(
                      key: ValueKey('pin-staff-${m.userId}'),
                      label: Text(m.displayName),
                      selected: on,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _selected = m),
                    );
                  },
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(t.spacing.md),
                    child: Column(
                      children: [
                        pad,
                        SizedBox(height: t.spacing.md),
                        Text(
                          selected == null ? 'Pick your name above' : 'Not you? Pick your name above',
                          style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                        ),
                        AppButton(
                          label: 'Sign in with password',
                          variant: AppButtonVariant.ghost,
                          onPressed: () => context.go('/login'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _faceTile(BuildContext context, PinStaffMember m, bool selected) {
    final t = context.tokens;
    return Material(
      color: selected ? context.ext.accentSubtle : context.pos.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radius.lg),
        side: BorderSide(
          color: selected ? t.color.border.accent : context.pos.cardBorder,
          width: selected ? t.borderWidth.thick : t.borderWidth.hairline,
        ),
      ),
      child: InkWell(
        key: ValueKey('pin-staff-${m.userId}'),
        borderRadius: BorderRadius.circular(t.radius.lg),
        onTap: () => setState(() => _selected = m),
        child: Padding(
          padding: EdgeInsets.all(t.spacing.sm),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _avatar(context, m.displayName, PinTokens.faceAvatar),
              SizedBox(height: t.spacing.sm),
              Text(m.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(m.personaName,
                  style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pinPad(BuildContext context, PinStaffMember selected, SessionState state) {
    final t = context.tokens;
    final until = _lockedUntil(state);
    final remaining = until == null ? Duration.zero : until.difference(DateTime.now());
    final locked = remaining > Duration.zero;
    if (locked) _startTicker();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _avatar(context, selected.displayName, PinTokens.avatar),
        SizedBox(height: t.spacing.xs),
        Text(selected.displayName,
            key: const ValueKey('pin-selected-name'), style: Theme.of(context).textTheme.titleMedium),
        SizedBox(height: t.spacing.sm),
        if (locked) ...[
          AppBanner(
            message: 'Locked after too many wrong PINs. Try again in ${_mmss(remaining)}.',
            tone: StatusTone.warning,
          ),
          SizedBox(height: t.spacing.md),
        ],
        PinPad(
          key: ValueKey('pin-pad-${selected.userId}'),
          length: 4,
          keySize: PinTokens.key,
          enabled: !locked && !state.loading,
          errorText: _pinError(state),
          onCompleted: (pin) => ref.read(sessionProvider.notifier).loginWithPin(selected.userId, pin),
        ),
      ],
    );
  }

  Widget _buildSetup(BuildContext context) {
    final t = context.tokens;
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "This tablet isn't set up yet",
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            'Register this tablet under Devices in the admin app, then paste the key it shows.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.color.content.secondary),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            label: 'Device key',
            controller: _deviceKey,
            hint: 'Paste the key',
            helperText: 'Shown once when the device is registered.',
            errorText: _setupError,
            onSubmitted: (_) => _saveDeviceKey(),
          ),
          SizedBox(height: t.spacing.md),
          AppButton(
            label: 'Save device key',
            variant: AppButtonVariant.primary,
            onPressed: _saveDeviceKey,
          ),
          SizedBox(height: t.spacing.sm),
          AppButton(
            label: 'Sign in with password',
            variant: AppButtonVariant.ghost,
            onPressed: () => context.go('/login'),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffError(BuildContext context, Object error) {
    final t = context.tokens;
    final err = ApiError.from(error);
    if (err.code == SessionErrorCode.deviceInvalid || err.status == 401) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InlineAlert(
            message: "This tablet's key is no longer valid. Set it up again.",
            tone: StatusTone.danger,
          ),
          SizedBox(height: t.spacing.md),
          AppButton(
            label: 'Set up tablet again',
            variant: AppButtonVariant.primary,
            onPressed: _resetDeviceKey,
          ),
        ],
      );
    }
    return ErrorState(
      message: 'The staff list did not load. Try again.',
      onRetry: () => ref.invalidate(pinStaffProvider),
    );
  }

}
