import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../guest/presentation/guest_theme.dart';
import '../../data/monitor_repository.dart';
import 'monitor_controller.dart';

/// Native names for the language strip in the header.
const _languageNames = {'en': 'English', 'ta': 'தமிழ்', 'hi': 'हिन्दी'};

/// The design canvas of the QueueMonitor board. The whole layout is drawn at
/// this size and scaled to the screen, so any TV resolution looks the same.
const _canvas = Size(1920, 1080);

/// Locale for a language code from the monitor view. Unknown codes fall back
/// to English.
Locale monitorLocale(String code) {
  final lang = code.split(RegExp('[-_]')).first.toLowerCase();
  return AppLocalizations.supportedLocales.any((l) => l.languageCode == lang)
      ? Locale(lang)
      : const Locale('en');
}

/// The strings for the language on screen right now. The monitor resolves them
/// itself (synchronously) instead of switching the app locale, so a rotation
/// never shows a blank frame while Material's locale data loads.
class _MonitorL10n extends InheritedWidget {
  const _MonitorL10n({required this.l10n, required super.child});

  final AppLocalizations l10n;

  static AppLocalizations of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MonitorL10n>()!.l10n;

  @override
  bool updateShouldNotify(_MonitorL10n oldWidget) => oldWidget.l10n.localeName != l10n.localeName;
}

/// Waiting-area TV at `/queue/monitor`: landscape, dark, no staff login. It
/// polls every 3 s with the TV's device key and rotates language every 15 s.
class QueueMonitorScreen extends ConsumerStatefulWidget {
  const QueueMonitorScreen({super.key});

  @override
  ConsumerState<QueueMonitorScreen> createState() => _QueueMonitorScreenState();
}

class _QueueMonitorScreenState extends ConsumerState<QueueMonitorScreen> {
  Timer? _rotate;
  Timer? _clock;
  int _langIndex = 0;

  @override
  void initState() {
    super.initState();
    final rotate = ref.read(monitorRotateIntervalProvider);
    if (rotate != null) {
      _rotate = Timer.periodic(rotate, (_) => setState(() => _langIndex++));
    }
    final clock = ref.read(monitorClockIntervalProvider);
    if (clock != null) {
      _clock = Timer.periodic(clock, (_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _rotate?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(monitorControllerProvider);
    final languages = state.view?.languages ?? const ['en'];
    final code = languages[_langIndex % languages.length];
    return GuestThemeScope(
      child: Builder(builder: (context) {
        final t = context.tokens;
        return Scaffold(
          backgroundColor: t.color.background.inverse,
          body: SafeArea(
            child: Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox.fromSize(
                  size: _canvas,
                  child: _MonitorL10n(
                    l10n: lookupAppLocalizations(monitorLocale(code)),
                    child: _MonitorBody(
                      state: state,
                      languages: languages,
                      activeCode: code,
                      onRetry: () => ref.read(monitorControllerProvider.notifier).refresh(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Colours for the dark TV, all derived from the outlet's theme tokens.
class _TvColors {
  _TvColors(BuildContext context)
      : bg = context.tokens.color.background.inverse,
        fg = context.tokens.color.content.onInverse,
        highlight = context.tokens.color.background.accent,
        onHighlight = context.tokens.color.content.onAccent,
        amber = context.ext.statusAmber {
    muted = fg.withValues(alpha: 0.68);
    card = Color.lerp(bg, fg, 0.09)!;
  }

  final Color bg;
  final Color fg;
  final Color highlight;
  final Color onHighlight;
  final Color amber;
  late final Color muted;
  late final Color card;
}

TextStyle _tv(BuildContext context, double size, FontWeight weight, Color color,
    {double letterSpacing = 0, double height = 1.1}) {
  return AppFonts.apply(
    context.tokens.typography.bodyFamily,
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    ),
  );
}

class _MonitorBody extends StatelessWidget {
  const _MonitorBody({
    required this.state,
    required this.languages,
    required this.activeCode,
    required this.onRetry,
  });

  final MonitorState state;
  final List<String> languages;
  final String activeCode;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    final view = state.view;
    return Container(
      color: c.bg,
      padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 48),
      child: Column(
        children: [
          _Header(view: view, state: state, languages: languages, activeCode: activeCode),
          const SizedBox(height: 36),
          Expanded(
            child: view == null
                ? _Placeholder(state: state, onRetry: onRetry)
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 14, child: _LeftColumn(view: view)),
                      const SizedBox(width: 36),
                      Expanded(flex: 10, child: _RightColumn(view: view)),
                    ],
                  ),
          ),
          const SizedBox(height: 36),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(l10n.queueMonitorFooterPrivacy,
                    style: _tv(context, 20, FontWeight.w400, c.muted)),
              ),
              const SizedBox(width: 24),
              Text(l10n.queueMonitorFooterDrink(view?.minAge ?? 25), style: _tv(context, 20, FontWeight.w400, c.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

String _initials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty && RegExp(r'\w').hasMatch(w[0])).toList();
  if (words.isEmpty) return '';
  if (words.length == 1) return words.first.substring(0, words.first.length >= 2 ? 2 : 1).toUpperCase();
  return (words[0][0] + words[1][0]).toUpperCase();
}

class _Header extends StatelessWidget {
  const _Header({
    required this.view,
    required this.state,
    required this.languages,
    required this.activeCode,
  });

  final MonitorView? view;
  final MonitorState state;
  final List<String> languages;
  final String activeCode;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    final outlet = view?.outletName ?? '';
    final clockText = DateFormat('h:mm a', 'en').format(DateTime.now()).toLowerCase();
    final activeLang = activeCode.split(RegExp('[-_]')).first.toLowerCase();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: c.amber,
                  borderRadius: BorderRadius.circular(context.tokens.radius.lg),
                ),
                alignment: Alignment.center,
                child: Text(_initials(outlet), style: _tv(context, 24, FontWeight.w800, c.bg)),
              ),
              const SizedBox(width: 20),
              Flexible(
                child: Text(
                  outlet.isEmpty ? '' : l10n.queueMonitorTitle(outlet),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _tv(context, 34, FontWeight.w700, c.fg),
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.offline && view != null) ...[
              Container(
                key: const Key('queue-monitor-reconnecting'),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(context.tokens.radius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sync_problem, size: 24, color: c.amber),
                    const SizedBox(width: 10),
                    Text(l10n.queueMonitorReconnecting, style: _tv(context, 22, FontWeight.w600, c.amber)),
                  ],
                ),
              ),
              const SizedBox(width: 28),
            ],
            if (languages.length > 1) ...[
              for (var i = 0; i < languages.length; i++) ...[
                if (i > 0) Text(' · ', style: _tv(context, 24, FontWeight.w400, c.muted)),
                Text(
                  _languageNames[languages[i].split(RegExp('[-_]')).first.toLowerCase()] ?? languages[i],
                  style: _tv(
                    context,
                    24,
                    languages[i].toLowerCase().startsWith(activeLang) ? FontWeight.w700 : FontWeight.w400,
                    languages[i].toLowerCase().startsWith(activeLang) ? c.fg : c.muted,
                  ),
                ),
              ],
              const SizedBox(width: 28),
            ],
            Text(clockText, key: const Key('queue-monitor-clock'), style: _tv(context, 40, FontWeight.w700, c.fg)),
          ],
        ),
      ],
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.state, required this.onRetry});

  final MonitorState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            state.unpaired ? l10n.queueMonitorUnpaired : l10n.queueMonitorConnecting,
            key: const Key('queue-monitor-placeholder'),
            textAlign: TextAlign.center,
            style: _tv(context, 44, FontWeight.w600, c.fg),
          ),
          if (state.offline && !state.unpaired) ...[
            const SizedBox(height: 20),
            Text(l10n.queueMonitorReconnecting, style: _tv(context, 28, FontWeight.w500, c.amber)),
          ],
          if (state.unpaired) ...[
            const SizedBox(height: 32),
            _TvButton(
              label: l10n.queueMonitorSetKey,
              onPressed: () => context.go('/pin'),
            ),
          ],
        ],
      ),
    );
  }
}

class _TvButton extends StatelessWidget {
  const _TvButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: c.highlight,
        foregroundColor: c.onHighlight,
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 20),
      ),
      child: Text(label, style: _tv(context, 26, FontWeight.w700, c.onHighlight)),
    );
  }
}

class _LeftColumn extends StatelessWidget {
  const _LeftColumn({required this.view});

  final MonitorView view;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _NowCalling(entries: view.nowCalling),
        const SizedBox(height: 28),
        _SectionLabel(l10n.queueMonitorWaiting),
        const SizedBox(height: 28),
        Expanded(
          child: view.waiting.isEmpty && view.upNext.isEmpty
              ? Align(
                  alignment: Alignment.topLeft,
                  child: Text(l10n.queueMonitorNobodyWaiting, style: _tv(context, 30, FontWeight.w500, c.muted)),
                )
              : LayoutBuilder(builder: (context, box) {
                  final width = (box.maxWidth - 3 * 18) / 4;
                  return ClipRect(
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: Wrap(
                        spacing: 18,
                        runSpacing: 18,
                        children: [
                          for (final e in view.waiting.take(12))
                            SizedBox(width: width, child: _WaitingCard(entry: e)),
                        ],
                      ),
                    ),
                  );
                }),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    return Text(
      text.toUpperCase(),
      style: _tv(context, 22, FontWeight.w700, color ?? c.muted, letterSpacing: 2),
    );
  }
}

class _NowCalling extends ConsumerStatefulWidget {
  const _NowCalling({required this.entries});

  final List<MonitorEntry> entries;

  @override
  ConsumerState<_NowCalling> createState() => _NowCallingState();
}

class _NowCallingState extends ConsumerState<_NowCalling> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool? _running;

  void _sync(bool shouldRun) {
    if (_running == shouldRun) return;
    _running = shouldRun;
    if (shouldRun) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    final calling = widget.entries.take(3).toList();
    final active = calling.isNotEmpty;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync(active && ref.watch(monitorPulseProvider) && !reduceMotion);
    final big = calling.length <= 1;
    final ink = active ? c.onHighlight : c.fg;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_pulse.value);
        return Container(
          key: const Key('queue-monitor-now-calling'),
          padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 48),
          decoration: BoxDecoration(
            color: active ? c.highlight : c.card,
            borderRadius: BorderRadius.circular(28),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: c.highlight.withValues(alpha: 0.25 + 0.25 * v),
                      spreadRadius: 8 + 12 * v,
                    ),
                  ]
                : null,
          ),
          child: child,
        );
      },
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.queueMonitorNowCalling.toUpperCase(),
              style: _tv(context, 28, FontWeight.w800, ink, letterSpacing: 3),
            ),
            const SizedBox(height: 12),
            if (!active)
              Text(l10n.queueMonitorNobodyCalled, style: _tv(context, 44, FontWeight.w600, c.muted))
            else ...[
              for (final e in calling)
                Padding(
                  padding: EdgeInsets.only(bottom: big ? 0 : 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(e.token, style: _tv(context, big ? 180 : 96, FontWeight.w800, ink, height: 1)),
                        SizedBox(width: big ? 40 : 28),
                        Text(e.name, style: _tv(context, big ? 84 : 48, FontWeight.w700, ink)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text(l10n.queueMonitorCallMessage, style: _tv(context, 34, FontWeight.w600, ink, height: 1.25)),
            ],
          ],
        ),
      ),
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.entry});

  final MonitorEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    final who = entry.partySize == null ? entry.name : '${entry.name} · ${entry.partySize}';
    final note = entry.onHold
        ? l10n.queueMonitorOnHold
        : (entry.etaMinutes == null ? '' : l10n.queueMonitorEta(entry.etaMinutes!));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(context.tokens.radius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(entry.token, style: _tv(context, 40, FontWeight.w800, c.fg)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(who, style: _tv(context, 24, FontWeight.w400, c.fg)),
          ),
          const SizedBox(height: 4),
          Text(note.isEmpty ? ' ' : note, style: _tv(context, 20, FontWeight.w400, c.muted)),
        ],
      ),
    );
  }
}

class _RightColumn extends StatelessWidget {
  const _RightColumn({required this.view});

  final MonitorView view;

  @override
  Widget build(BuildContext context) {
    final l10n = _MonitorL10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionLabel(l10n.queueMonitorUpNext),
        const SizedBox(height: 20),
        for (final e in view.upNext.take(3)) ...[
          _UpNextCard(entry: e),
          const SizedBox(height: 20),
        ],
        Expanded(child: _PromoPanel(view: view)),
      ],
    );
  }
}

class _UpNextCard extends StatelessWidget {
  const _UpNextCard({required this.entry});

  final MonitorEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final who = entry.partySize == null ? entry.name : '${entry.name} · ${entry.partySize}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(entry.token, style: _tv(context, 56, FontWeight.w800, c.amber)),
          const SizedBox(width: 24),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(who, style: _tv(context, 34, FontWeight.w400, c.fg)),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromoPanel extends StatelessWidget {
  const _PromoPanel({required this.view});

  final MonitorView view;

  @override
  Widget build(BuildContext context) {
    final c = _TvColors(context);
    final l10n = _MonitorL10n.of(context);
    final headline = view.promo.isNotEmpty ? view.promo[0] : null;
    final caption = view.promo.length > 1 ? view.promo[1] : null;
    final url = view.selfJoinUrl;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionLabel(l10n.queueMonitorWhileYouWait, color: c.amber),
                if (headline != null) ...[
                  const SizedBox(height: 10),
                  Text(headline, style: _tv(context, 38, FontWeight.w700, c.fg, height: 1.2)),
                ],
                if (caption != null) ...[
                  const SizedBox(height: 10),
                  Text(caption, style: _tv(context, 22, FontWeight.w400, c.muted, height: 1.3)),
                ],
              ],
            ),
          ),
          if (url != null) ...[
            const SizedBox(width: 28),
            SizedBox(
              width: 200,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    key: const Key('queue-monitor-qr'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.fg, borderRadius: BorderRadius.circular(16)),
                    child: QrImageView(
                      data: url,
                      size: 176,
                      padding: EdgeInsets.zero,
                      backgroundColor: c.fg,
                      eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: c.bg),
                      dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: c.bg),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.queueMonitorScanToJoin,
                    textAlign: TextAlign.center,
                    style: _tv(context, 20, FontWeight.w600, c.muted, height: 1.25),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
