import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/auth/session_controller.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass.dart';
import '../../../core/theme/screen_tokens.dart';
import '../../../core/theme/token_ext.dart';
import '../../online/presentation/online_channel_card.dart' show publicOrderUrl;
import '../../pos/presentation/pos_format.dart';

final _featuredProvider = FutureProvider<List<Map>>((ref) async {
  final res = await ref.watch(dioProvider).get('/kiosk/featured', queryParameters: {'storeId': 'default'});
  return (res.data as List).cast<Map>();
});

/// A screen on the wall that cycles through tonight's specials. It is a
/// display only: guests scan the QR to see the full menu. Staff leave it by
/// pressing and holding the logo, so a guest tapping the screen can't exit.
class KioskDisplayScreen extends ConsumerStatefulWidget {
  const KioskDisplayScreen({super.key});
  @override
  ConsumerState<KioskDisplayScreen> createState() => _KioskDisplayScreenState();
}

class _KioskDisplayScreenState extends ConsumerState<KioskDisplayScreen> {
  final _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      final featured = ref.read(_featuredProvider).valueOrNull;
      if (featured == null || featured.length < 2 || !_controller.hasClients) return;
      final next = (_page + 1) % featured.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    await ref.read(sessionProvider.notifier).logout();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final featured = ref.watch(_featuredProvider);
    final t = context.tokens;
    final onInk = t.color.content.primary;
    final outlet = ref.watch(sessionProvider.select((s) => s.session?.outlet));
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final items = featured.valueOrNull ?? const <Map>[];
    final pad = wide ? t.spacing.xl : t.spacing.lg;

    return Scaffold(
      backgroundColor: t.color.background.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: items.isEmpty
                  // Loading, an error and no specials all show the same
                  // friendly welcome, never a spinner or an error message.
                  ? _WelcomeSlide(key: const Key('kiosk-welcome'), outletName: outlet?.name, wide: wide)
                  : PageView.builder(
                      key: const Key('kiosk-pages'),
                      controller: _controller,
                      itemCount: items.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (_, i) => _FeaturedSlide(item: items[i], wide: wide),
                    ),
            ),
            // Logo: press and hold to exit.
            Positioned(
              top: pad,
              left: pad,
              child: GestureDetector(
                key: const Key('kiosk-logo'),
                onLongPress: _logout,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.local_bar_rounded, color: onInk, size: t.typography.title.size * 1.4),
                    SizedBox(width: t.spacing.sm),
                    Text(outlet?.name ?? '',
                        style: TextStyle(
                            color: onInk, fontSize: t.typography.title.size, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
            if (wide)
              Positioned(
                top: pad,
                right: pad,
                child: Text('Staff: press and hold the logo to exit',
                    style: TextStyle(
                        color: t.color.content.muted, fontSize: t.typography.caption.size)),
              ),
            if (items.length > 1)
              Positioned(
                left: pad,
                bottom: pad,
                child: Row(
                  key: const Key('kiosk-dots'),
                  children: [
                    for (var i = 0; i < items.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: EdgeInsets.only(right: t.spacing.xs),
                        width: i == _page ? t.spacing.lg : t.spacing.sm,
                        height: t.spacing.sm,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(t.radius.pill),
                          color: i == _page ? t.color.background.accent : t.color.content.muted.withValues(alpha: 0.4),
                        ),
                      ),
                  ],
                ),
              ),
            if (outlet != null)
              Positioned(
                right: pad,
                bottom: pad,
                child: _MenuQr(url: publicOrderUrl(outlet.code), wide: wide),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuQr extends StatelessWidget {
  const _MenuQr({required this.url, required this.wide});
  final String url;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Dark modules on a light square in both modes, so every scanner reads it.
    final light = dark ? t.color.background.inverse : t.color.content.onInverse;
    final ink = dark ? t.color.content.onInverse : t.color.background.inverse;
    final size = wide ? GuestTokens.kioskQr : GuestTokens.kioskQr * 0.7;
    return Column(
      key: const Key('kiosk-qr'),
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.all(t.spacing.sm),
          decoration: BoxDecoration(color: light, borderRadius: BorderRadius.circular(t.radius.md)),
          child: QrImageView(
            data: url,
            size: size,
            padding: EdgeInsets.zero,
            backgroundColor: light,
            eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: ink),
            dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: ink),
          ),
        ),
        SizedBox(height: t.spacing.sm),
        Text('Scan to see the full menu',
            style: TextStyle(
                color: t.color.content.primary, fontSize: t.typography.label.size, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Shown while specials load, if they can't load, or when none are set.
class _WelcomeSlide extends StatelessWidget {
  const _WelcomeSlide({super.key, required this.outletName, required this.wide});
  final String? outletName;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final onInk = t.color.content.primary;
    return Container(
      padding: EdgeInsets.all(wide ? t.spacing.xl * 2 : t.spacing.lg),
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(outletName == null ? 'Welcome' : 'Welcome to $outletName',
              style: TextStyle(
                color: onInk,
                fontSize: wide ? GuestTokens.kioskHeadline : GuestTokens.kioskHeadlinePhone,
                fontWeight: FontWeight.w800,
                height: 1.05,
              )),
          SizedBox(height: t.spacing.md),
          Text('Ask our team about tonight\'s specials.',
              style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.title.size)),
        ],
      ),
    );
  }
}

class _FeaturedSlide extends StatelessWidget {
  const _FeaturedSlide({required this.item, required this.wide});
  final Map item;
  final bool wide;

  String? _until(BuildContext context) {
    final raw = item['endsAt'];
    if (raw is! String) return null;
    final ends = DateTime.tryParse(raw)?.toLocal();
    if (ends == null) return null;
    final now = DateTime.now();
    if (ends.year != now.year || ends.month != now.month || ends.day != now.day) return null;
    return 'till ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(ends))}';
  }

  @override
  Widget build(BuildContext context) {
    final product = item['product'] as Map? ?? {};
    final imageUrl = product['imageUrl'] as String?;
    final name = product['name']?.toString() ?? '';
    final label = item['label']?.toString();
    final price = num.tryParse('${product['price'] ?? ''}');
    final description = product['description']?.toString();
    final until = _until(context);
    final t = context.tokens;
    final onInk = t.color.content.primary;
    final fade = t.solid(t.color.background.surface);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (imageUrl != null && imageUrl.isNotEmpty)
          Image.network(
            imageUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            // Only once the photo has loaded: fade it out behind the text so
            // the headline stays readable.
            frameBuilder: (context, child, frame, _) => frame == null
                ? const SizedBox.shrink()
                : Stack(fit: StackFit.expand, children: [
                    child,
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [fade.withValues(alpha: 0.92), fade.withValues(alpha: 0.2)],
                        ),
                      ),
                    ),
                  ]),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            wide ? t.spacing.xl * 2 : t.spacing.lg,
            t.spacing.xl * 2,
            wide ? GuestTokens.kioskQr + t.spacing.xl * 2 : t.spacing.lg,
            wide ? t.spacing.xl * 2 : GuestTokens.kioskQr + t.spacing.xl * 2,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
                decoration: BoxDecoration(
                    color: context.ext.warningSubtle, borderRadius: BorderRadius.circular(t.radius.pill)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.star_outline_rounded,
                      size: t.typography.label.size * 1.2, color: context.ext.onWarningSubtle),
                  SizedBox(width: t.spacing.xs),
                  Text(
                    (label == null || label.isEmpty || label == name) ? "Tonight's special" : label,
                    style: TextStyle(
                        color: context.ext.onWarningSubtle,
                        fontSize: t.typography.label.size,
                        fontWeight: FontWeight.w700),
                  ),
                ]),
              ),
              SizedBox(height: t.spacing.md),
              Text(
                name,
                key: const Key('kiosk-headline'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: onInk,
                  fontSize: wide ? GuestTokens.kioskHeadline : GuestTokens.kioskHeadlinePhone,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                ),
              ),
              if (description != null && description.isNotEmpty) ...[
                SizedBox(height: t.spacing.sm),
                Text(description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.title.size)),
              ],
              if (price != null) ...[
                SizedBox(height: t.spacing.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(formatRupees(price),
                        key: const Key('kiosk-price'),
                        style: TextStyle(
                            color: onInk,
                            fontSize: t.typography.display.size,
                            fontWeight: FontWeight.w800)),
                    if (until != null) ...[
                      SizedBox(width: t.spacing.md),
                      Text(until,
                          style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.title.size)),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
