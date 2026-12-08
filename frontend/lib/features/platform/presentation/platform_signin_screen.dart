import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/theme_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/platform_providers.dart';
import 'platform_l10n.dart';
import 'platform_widgets.dart';

/// The console's dark chrome colour (`PlatformSignin.dc.html`).
const kPltInk = Color(0xFF18181B);
const kPltInkRaised = Color(0xFF3F3F46);
const kPltInkText = Color(0xFFFAFAFA);
const kPltInkMuted = Color(0xFFA1A1AA);

/// `/platform/signin`: email and password, then the 6-digit authenticator code. A first sign-in shows the QR
/// and the secret to enrol an authenticator app. "Trust this browser" skips the code for 12 hours.
class PlatformSigninScreen extends ConsumerStatefulWidget {
  const PlatformSigninScreen({super.key});

  @override
  ConsumerState<PlatformSigninScreen> createState() => _PlatformSigninScreenState();
}

class _PlatformSigninScreenState extends ConsumerState<PlatformSigninScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  String? _challenge;
  String? _enrolSecret;
  String? _otpauthUrl;
  bool _trust = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final l = context.pltL10n;
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _error = l.plt_err_credentials_missing);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(platformSessionProvider.notifier).login(email, _password.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        // A trusted browser is already signed in (step DONE): the router takes over.
        if (result.auth == null) {
          _challenge = result.challenge;
          _enrolSecret = result.enrolSecret;
          _otpauthUrl = result.otpauthUrl;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pltErrorMessage(l, e);
      });
    }
  }

  Future<void> _verify() async {
    final l = context.pltL10n;
    final challenge = _challenge;
    if (challenge == null) return;
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = l.plt_err_code_format);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(platformSessionProvider.notifier).verify(challenge, code, trustBrowser: _trust);
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pltErrorMessage(l, e);
      });
    }
  }

  void _back() {
    setState(() {
      _challenge = null;
      _enrolSecret = null;
      _otpauthUrl = null;
      _error = null;
      _code.clear();
      _password.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final step2 = _challenge != null;
    return Scaffold(
      backgroundColor: kPltInk,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(t.spacing.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.plt_signin_kicker,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, letterSpacing: 0.6, fontWeight: FontWeight.w600, color: kPltInkMuted),
                  ),
                  SizedBox(height: t.spacing.xs),
                  Text(
                    l.plt_signin_title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: kPltInkText),
                  ),
                  SizedBox(height: t.spacing.xs),
                  Text(
                    l.plt_signin_subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, color: kPltInkMuted),
                  ),
                  SizedBox(height: t.spacing.lg),
                  Container(
                    padding: EdgeInsets.all(t.spacing.lg),
                    decoration: BoxDecoration(
                      color: t.color.background.raised,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: step2 ? _stepTwo(l, t) : _stepOne(l, t),
                  ),
                  SizedBox(height: t.spacing.md),
                  Text(
                    l.plt_signin_footer,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: kPltInkMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepOne(AppLocalizations l, ThemeTokens t) {
    return Column(
      key: const ValueKey('plt-step-1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PltMuted(l.plt_step_of(1, 2)),
        SizedBox(height: t.spacing.xs),
        Text(l.plt_signin_heading, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const ValueKey('plt-email'),
          label: l.plt_email,
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
        ),
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const ValueKey('plt-password'),
          label: l.plt_password,
          controller: _password,
          obscure: true,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => _continue(),
        ),
        if (_error != null) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(key: const ValueKey('plt-signin-error'), message: _error!),
        ],
        SizedBox(height: t.spacing.md),
        AppButton(
          key: const ValueKey('plt-continue'),
          label: l.plt_continue,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _continue,
        ),
        SizedBox(height: t.spacing.sm),
        PltMuted(l.plt_signin_sso),
      ],
    );
  }

  Widget _stepTwo(AppLocalizations l, ThemeTokens t) {
    final secret = _enrolSecret;
    final url = _otpauthUrl;
    return Column(
      key: const ValueKey('plt-step-2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PltMuted(l.plt_step_of(2, 2)),
        SizedBox(height: t.spacing.xs),
        Text(
          secret != null ? (l.plt_enrol_heading) : (l.plt_code_heading),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: t.spacing.xs),
        PltMuted(secret != null ? (l.plt_enrol_hint) : (l.plt_code_hint)),
        if (secret != null && url != null) ...[
          SizedBox(height: t.spacing.md),
          Center(
            child: Container(
              padding: EdgeInsets.all(t.spacing.sm),
              color: Colors.white,
              child: QrImageView(key: const ValueKey('plt-qr'), data: url, size: 180, backgroundColor: Colors.white),
            ),
          ),
          SizedBox(height: t.spacing.sm),
          PltMuted(l.plt_enrol_secret_label),
          SelectableText(
            secret,
            key: const ValueKey('plt-enrol-secret'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ],
        SizedBox(height: t.spacing.md),
        AppTextField(
          key: const ValueKey('plt-code'),
          label: l.plt_code_label,
          controller: _code,
          hint: '000000',
          keyboardType: TextInputType.number,
          autofocus: true,
          onSubmitted: (_) => _verify(),
        ),
        if (_error != null) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(key: const ValueKey('plt-code-error'), message: _error!),
        ],
        SizedBox(height: t.spacing.sm),
        Row(
          children: [
            Checkbox(
              key: const ValueKey('plt-trust'),
              value: _trust,
              onChanged: (v) => setState(() => _trust = v ?? false),
            ),
            Expanded(child: Text(l.plt_trust_browser)),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        AppButton(
          key: const ValueKey('plt-verify'),
          label: l.plt_verify,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _verify,
        ),
        SizedBox(height: t.spacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const ValueKey('plt-back'),
            onPressed: _busy ? null : _back,
            child: Text(l.plt_use_other_account),
          ),
        ),
        PltMuted(l.plt_lost_device),
      ],
    );
  }
}
