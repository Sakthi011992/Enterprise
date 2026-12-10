import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';

const _logInk = Color(0xFF09090B);
const _logText = Color(0xFFD4D4D8);
const _logMuted = Color(0xFF71717A);
const _logError = Color(0xFFFCA5A5);
const _logWarn = Color(0xFFFDE68A);

/// Live log tail of one tenant: polls every 5 s ([platformLogPollProvider]) for masked errors and warnings,
/// with a severity filter and a text filter. The poll timer is cancelled on dispose. A 403 `CONSENT_REQUIRED`
/// shows why there is nothing to see instead of an empty box.
class LiveLogTail extends ConsumerStatefulWidget {
  const LiveLogTail({super.key, required this.tenantId});

  final String tenantId;

  @override
  ConsumerState<LiveLogTail> createState() => _LiveLogTailState();
}

class _LiveLogTailState extends ConsumerState<LiveLogTail> {
  Timer? _timer;
  List<LogLine> _lines = const [];
  String _severity = 'WARN';
  final _filter = TextEditingController();
  String? _error;
  bool _loaded = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(ref.read(platformLogPollProvider), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final lines = await ref.read(platformSupportRepositoryProvider).logs(widget.tenantId, severity: _severity);
      if (!mounted) return;
      setState(() {
        _lines = lines.length > 200 ? lines.sublist(lines.length - 200) : lines;
        _error = null;
        _loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pltErrorMessage(context.pltL10n, e);
        _loaded = true;
      });
    } finally {
      _loading = false;
    }
  }

  Color _color(String severity) {
    switch (severity) {
      case 'ERROR':
        return _logError;
      case 'WARN':
        return _logWarn;
    }
    return _logText;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final needle = _filter.text.trim().toLowerCase();
    final shown = [for (final line in _lines) if (needle.isEmpty || line.message.toLowerCase().contains(needle)) line];
    Widget box;
    if (_error != null) {
      box = InlineAlert(key: const ValueKey('plt-logs-error'), message: _error!, tone: StatusTone.warning);
    } else if (!_loaded) {
      box = const PltLoading();
    } else {
      box = Container(
        key: const ValueKey('plt-logs'),
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 120),
        padding: EdgeInsets.all(t.spacing.md - 2),
        decoration: BoxDecoration(color: _logInk, borderRadius: BorderRadius.circular(12)),
        child: shown.isEmpty
            ? Text(l.plt_logs_empty, style: const TextStyle(color: _logMuted, fontSize: 12))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in shown)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Text.rich(
                        TextSpan(
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.6, color: _logText),
                          children: [
                            TextSpan(text: '${pltClock(line.at)} ', style: const TextStyle(color: _logMuted)),
                            TextSpan(text: '${line.severity.padRight(5)} ', style: TextStyle(color: _color(line.severity))),
                            TextSpan(text: line.message),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            const SizedBox(width: 0),
            SizedBox(
              width: 200,
              child: AppSelect<String>(
                key: const ValueKey('plt-log-level'),
                label: l.plt_log_level,
                value: _severity,
                items: [
                  AppSelectItem('WARN', l.plt_log_warn_error),
                  AppSelectItem('ERROR', l.plt_log_errors),
                  AppSelectItem('INFO', l.plt_log_all),
                ],
                onChanged: (v) {
                  setState(() => _severity = v ?? _severity);
                  _load();
                },
              ),
            ),
            SizedBox(
              width: 220,
              child: AppTextField(
                key: const ValueKey('plt-log-filter'),
                label: l.plt_log_filter,
                hint: l.plt_log_filter_hint,
                controller: _filter,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        box,
        SizedBox(height: t.spacing.sm),
        PltMuted(l.plt_logs_note),
      ],
    );
  }
}
