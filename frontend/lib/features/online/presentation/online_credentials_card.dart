import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import 'online_l10n.dart';

/// UrbanPiper credentials (PLAN 2.4): username, API key (write-only: it is never shown again),
/// business id, and the webhook URL to paste into the UrbanPiper dashboard, with a rotate button.
class OnlineCredentialsCard extends ConsumerStatefulWidget {
  const OnlineCredentialsCard({super.key, required this.canEdit});

  final bool canEdit;

  @override
  ConsumerState<OnlineCredentialsCard> createState() => _OnlineCredentialsCardState();
}

class _OnlineCredentialsCardState extends ConsumerState<OnlineCredentialsCard> {
  static const _provider = ChannelProviders.urbanpiper;
  final _username = TextEditingController();
  final _apiKey = TextEditingController();
  final _bizId = TextEditingController();
  bool _filled = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _apiKey.dispose();
    _bizId.dispose();
    super.dispose();
  }

  void _fill(OnlineCredentials c) {
    if (_filled) return;
    _filled = true;
    _username.text = c.username ?? '';
    _bizId.text = c.bizId ?? '';
  }

  Future<void> _save() async {
    final l = context.onlL10n;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(onlineRepositoryProvider).saveCredentials(
            _provider,
            username: _username.text.trim(),
            apiKey: _apiKey.text.trim().isEmpty ? null : _apiKey.text.trim(),
            bizId: _bizId.text.trim(),
          );
      _apiKey.clear();
      ref.invalidate(onlineCredentialsProvider(_provider));
      if (mounted) showAppToast(context, l.onl_cred_saved);
    } catch (e) {
      if (mounted) setState(() => _error = onlErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copy(String url) async {
    final l = context.onlL10n;
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      // No clipboard on this device: the URL stays on screen to copy by hand.
    }
    if (mounted) showAppToast(context, l.onl_copied);
  }

  Future<void> _rotate() async {
    final l = context.onlL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.onl_cred_rotate_title,
      message: l.onl_cred_rotate_message,
      confirmLabel: l.onl_cred_rotate,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(onlineRepositoryProvider).rotateWebhook(_provider);
      ref.invalidate(onlineCredentialsProvider(_provider));
      if (mounted) showAppToast(context, l.onl_cred_rotated);
    } catch (e) {
      if (mounted) setState(() => _error = onlErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final creds = ref.watch(onlineCredentialsProvider(_provider));
    return AppCard(
      key: const ValueKey('onl-cred-card'),
      title: l.onl_cred_title,
      child: creds.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 3)),
        error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => ref.invalidate(onlineCredentialsProvider(_provider))),
        data: (c) {
          _fill(c);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.onl_cred_hint, style: TextStyle(color: t.color.content.secondary)),
              SizedBox(height: t.spacing.md),
              if (_error != null) ...[
                InlineAlert(key: const ValueKey('onl-cred-error'), message: _error!),
                SizedBox(height: t.spacing.sm),
              ],
              Wrap(
                spacing: t.spacing.md,
                runSpacing: t.spacing.md,
                children: [
                  SizedBox(width: 240, child: AppTextField(key: const ValueKey('onl-cred-username'), label: l.onl_cred_username, controller: _username)),
                  SizedBox(
                    width: 240,
                    child: AppTextField(
                      key: const ValueKey('onl-cred-api-key'),
                      label: l.onl_cred_api_key,
                      controller: _apiKey,
                      obscure: true,
                      hint: c.hasApiKey ? l.onl_cred_api_key_saved : null,
                      helperText: l.onl_cred_api_key_hint,
                    ),
                  ),
                  SizedBox(width: 240, child: AppTextField(key: const ValueKey('onl-cred-biz-id'), label: l.onl_cred_biz_id, controller: _bizId)),
                ],
              ),
              SizedBox(height: t.spacing.md),
              Text(l.onl_cred_webhook, style: Theme.of(context).textTheme.labelLarge),
              SizedBox(height: t.spacing.xs),
              SelectableText(c.webhookUrl, key: const ValueKey('onl-cred-webhook')),
              SizedBox(height: t.spacing.sm),
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: [
                  AppButton(
                    key: const ValueKey('onl-cred-copy'),
                    label: l.onl_copy,
                    icon: Icons.copy_outlined,
                    size: AppControlSize.sm,
                    onPressed: () => _copy(c.webhookUrl),
                  ),
                  AppButton(
                    key: const ValueKey('onl-cred-rotate'),
                    label: l.onl_cred_rotate,
                    size: AppControlSize.sm,
                    onPressed: widget.canEdit ? _rotate : null,
                  ),
                  AppButton(
                    key: const ValueKey('onl-cred-save'),
                    label: l.onl_save,
                    variant: AppButtonVariant.primary,
                    size: AppControlSize.sm,
                    loading: _saving,
                    onPressed: widget.canEdit ? _save : null,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
