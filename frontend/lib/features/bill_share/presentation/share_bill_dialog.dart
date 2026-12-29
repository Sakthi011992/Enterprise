// "WhatsApp bill" dialog (Dec 2026): sends a paid bill to the guest from the
// venue's WhatsApp number, or from the WhatsApp on this device when the server
// has no WhatsApp account yet.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../crm/presentation/crm_widgets.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../data/bill_share_repository.dart';

/// Opens a link outside the app. Tests replace it.
final billLinkOpenerProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

Future<void> showShareBillDialog(BuildContext context, {required String orderId}) => showDialog<void>(
      context: context,
      builder: (_) => ShareBillDialog(orderId: orderId),
    );

/// Shown after payment. The till may already have left the pay screen when the
/// cashier taps the toast, so the dialog hangs on the root navigator.
VoidCallback shareBillAction(BuildContext context, String orderId) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return () {
    if (navigator.mounted) showShareBillDialog(navigator.context, orderId: orderId);
  };
}

class ShareBillDialog extends ConsumerStatefulWidget {
  const ShareBillDialog({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<ShareBillDialog> createState() => _ShareBillDialogState();
}

class _ShareBillDialogState extends ConsumerState<ShareBillDialog> {
  final _phone = TextEditingController();
  BillLink? _link;
  String? _loadError;
  String? _error;
  bool _asked = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loadError != null) setState(() => _loadError = null);
    try {
      final link = await ref.read(billShareRepositoryProvider).link(widget.orderId);
      if (mounted) setState(() => _link = link);
    } catch (e) {
      if (mounted) setState(() => _loadError = ApiError.from(e).message);
    }
  }

  /// Empty is fine when the order has a customer with a number on file.
  bool get _phoneReady {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (_phone.text.trim().isEmpty) return _link?.customerPhoneMasked != null;
    return digits.length >= 10 && digits.length <= 15;
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final typed = _phone.text.trim();
      final sent = await ref.read(billShareRepositoryProvider).send(widget.orderId, phone: typed.isEmpty ? null : typed);
      if (!mounted) return;
      showAppToast(context, AppLocalizations.of(context).bill_sent(sent.phoneMasked));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = ApiError.from(e).message;
      });
    }
  }

  Future<void> _openWhatsApp() async {
    final l = AppLocalizations.of(context);
    var opened = false;
    try {
      opened = await ref.read(billLinkOpenerProvider)(whatsappShareUri(_phone.text, _link!.text));
    } catch (_) {
      // No browser or WhatsApp to hand the link to: say so below.
    }
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = l.bill_open_failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final link = _link;
    final close = AppButton(
      label: l.bill_close,
      variant: AppButtonVariant.ghost,
      onPressed: _sending ? null : () => Navigator.of(context).pop(),
    );

    if (link == null) {
      return PosDialogFrame(
        title: l.bill_title,
        width: 440,
        actions: [close],
        child: _loadError == null
            ? const Center(child: CircularProgressIndicator())
            : ErrorState(message: _loadError!, onRetry: _load),
      );
    }

    final last = link.lastMessage;
    final openButton = AppButton(
      key: const ValueKey('bill-open-whatsapp'),
      label: l.bill_open_whatsapp,
      icon: Icons.open_in_new,
      variant: link.live ? AppButtonVariant.secondary : AppButtonVariant.primary,
      onPressed: _sending ? null : _openWhatsApp,
    );
    return PosDialogFrame(
      title: l.bill_title,
      width: 440,
      actions: [
        close,
        openButton,
        if (link.live)
          AppButton(
            key: const ValueKey('bill-send'),
            label: l.bill_send,
            icon: Icons.send_outlined,
            variant: AppButtonVariant.primary,
            loading: _sending,
            onPressed: _asked && _phoneReady && !_sending ? _send : null,
          ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!link.live) ...[
            InlineAlert(key: const ValueKey('bill-not-live'), message: l.bill_not_live, tone: StatusTone.info),
            SizedBox(height: t.spacing.md),
          ],
          AppTextField(
            key: const ValueKey('bill-phone'),
            label: l.bill_phone,
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofocus: link.customerPhoneMasked == null,
            // The number on file is only usable by the server, so it is not
            // offered while staff have to share from their own WhatsApp.
            helperText: link.live && link.customerPhoneMasked != null
                ? l.bill_phone_on_file(link.customerPhoneMasked!)
                : null,
            onChanged: (_) => setState(() => _error = null),
          ),
          if (link.live) ...[
            SizedBox(height: t.spacing.sm),
            CrmCheckRow(
              key: const ValueKey('bill-consent'),
              label: l.bill_consent,
              value: _asked,
              onChanged: _sending ? null : (v) => setState(() => _asked = v),
            ),
          ],
          if (last != null) ...[
            SizedBox(height: t.spacing.sm),
            Text(
              l.bill_last(last.phoneMasked, _statusLabel(l, last.status)),
              key: const ValueKey('bill-last'),
              style: TextStyle(color: t.color.content.secondary),
            ),
          ],
          if (_error != null) ...[
            SizedBox(height: t.spacing.sm),
            InlineAlert(message: _error!),
          ],
        ],
      ),
    );
  }

  static String _statusLabel(AppLocalizations l, String status) => switch (status) {
        'SENT' => l.bill_status_sent,
        'DELIVERED' => l.bill_status_delivered,
        'READ' => l.bill_status_read,
        'FAILED' => l.bill_status_failed,
        _ => l.bill_status_queued,
      };
}
