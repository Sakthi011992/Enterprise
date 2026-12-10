import '../../../core/auth/api_error.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';

/// In-memory support console for `PLATFORM_MOCK=true` and the tests (`SupportConsole.dc.html` and
/// `SupportSession.dc.html`).
class MockPlatformSupportRepository implements PlatformSupportRepository {
  MockPlatformSupportRepository({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    final now = _clock();
    _sessions['s-4821'] = _MockSession(
      id: 's-4821',
      tenantId: 'ten-1',
      tenantName: 'Your Venue',
      ticketId: 'tk-4821',
      status: SessionStatuses.active,
      scope: const ['LOGS', 'ACTIONS'],
      endsAt: now.add(const Duration(minutes: 23, seconds: 41)),
      approvedBy: 'Priya (Your Venue owner)',
      deviceName: 'POS terminal 1',
      timeline: [
        TimelineEntry(at: now.subtract(const Duration(minutes: 6)), text: 'Found: printing.retry_v2 retries before the printer acknowledges, so KOTs print twice'),
      ],
    );
  }

  final DateTime Function() _clock;
  int _seq = 0;
  int _logSeq = 0;

  /// Calls made, for tests: `action:s-4821:CLEAR_PRINT_QUEUE:-`, `end:s-4821`, `close:tk-4821`, `request:ten-2`.
  final List<String> log = [];

  final Map<String, _MockSession> _sessions = {};
  final Set<String> _closedTickets = {};

  static const _tenants = <SupportTenantItem>[
    SupportTenantItem(id: 'ten-2', name: 'Hop House', health: TenantHealth.incident, healthText: 'Payments failing', priority: 'P1', ticketNumber: 4830, outlets: 2),
    SupportTenantItem(id: 'ten-1', name: 'Your Venue', health: TenantHealth.issues, healthText: 'KOT prints twice', priority: 'P3', ticketNumber: 4821, outlets: 1),
    SupportTenantItem(id: 'ten-3', name: 'Urban Tap', health: TenantHealth.incident, healthText: 'Payments failing', priority: 'P1', ticketNumber: 4831, outlets: 1),
    SupportTenantItem(id: 'ten-5', name: 'Coastline Bars', health: TenantHealth.ok, healthText: 'Healthy', outlets: 7),
  ];

  static const _tickets = <SupportTicketItem>[
    SupportTicketItem(id: 'tk-4830', number: 4830, tenantId: 'ten-2', tenantName: 'Hop House', subject: 'Payments failing at the bar', priority: 'P1', status: 'OPEN'),
    SupportTicketItem(id: 'tk-4831', number: 4831, tenantId: 'ten-3', tenantName: 'Urban Tap', subject: 'Card payments time out', priority: 'P1', status: 'OPEN'),
    SupportTicketItem(id: 'tk-4821', number: 4821, tenantId: 'ten-1', tenantName: 'Your Venue', subject: 'POS 1 prints KOTs twice', priority: 'P3', status: 'IN_PROGRESS'),
  ];

  @override
  Future<SupportOverview> overview() async {
    final open = [for (final t in _tickets) if (!_closedTickets.contains(t.id)) t];
    final tenants = [
      for (final t in _tenants)
        if (t.ticketNumber == null || open.any((x) => x.number == t.ticketNumber)) t,
    ];
    return SupportOverview(
      tenants: tenants,
      p1Incidents: [for (final t in tenants) if (t.priority == 'P1') t].length,
      openTickets: open.length,
    );
  }

  @override
  Future<SupportTenantPanel> tenantPanel(String tenantId) async {
    switch (tenantId) {
      case 'ten-2':
        return const SupportTenantPanel(
          id: 'ten-2', name: 'Hop House', city: 'Pune', outlets: 2, planName: 'Pro', appVersion: '3.8.2',
          accessLevel: 'STANDARD', errorRatePct: 18, failedPayments: 7, devicesOnline: 14, devicesTotal: 14, syncBacklog: 0,
        );
      case 'ten-1':
        return const SupportTenantPanel(
          id: 'ten-1', name: 'Your Venue', city: 'Bengaluru', outlets: 1, planName: 'Growth', appVersion: '3.8.2',
          accessLevel: 'STANDARD', errorRatePct: 2, failedPayments: 0, devicesOnline: 5, devicesTotal: 6, syncBacklog: 3,
        );
      case 'ten-3':
        return const SupportTenantPanel(
          id: 'ten-3', name: 'Urban Tap', city: 'Mumbai', outlets: 1, planName: 'Growth', appVersion: '3.8.1',
          accessLevel: 'ERRORS_ONLY', errorRatePct: 12, failedPayments: 6, devicesOnline: 4, devicesTotal: 4, syncBacklog: 0,
        );
      default:
        return const SupportTenantPanel(
          id: 'ten-5', name: 'Coastline Bars', city: 'Goa', outlets: 7, planName: 'Enterprise', appVersion: '3.8.2',
          accessLevel: 'FULL_DIAGNOSTIC', errorRatePct: 0.2, failedPayments: 0, devicesOnline: 41, devicesTotal: 42, syncBacklog: 0,
        );
    }
  }

  @override
  Future<List<LogLine>> logs(String tenantId, {String? severity, String? deviceId, DateTime? after}) async {
    if (tenantId == 'ten-3') {
      // Urban Tap only shares errors: the live tail needs Standard or a live session.
      throw const ApiError(status: 403, code: 'CONSENT_REQUIRED', message: 'This tenant has not allowed log access.');
    }
    final now = _clock();
    final base = <LogLine>[
      LogLine(id: 'l1', at: now.subtract(const Duration(seconds: 70)), severity: 'ERROR', message: 'payments.razorpay checkout failed · code GATEWAY_TIMEOUT · order A-2211 · trace 7f3a21'),
      LogLine(id: 'l2', at: now.subtract(const Duration(seconds: 67)), severity: 'WARN', message: 'payments retry 1/3 · latency 4.2 s'),
      LogLine(id: 'l3', at: now.subtract(const Duration(seconds: 63)), severity: 'ERROR', message: 'payments.razorpay checkout failed · code GATEWAY_TIMEOUT · order A-2212'),
      LogLine(id: 'l4', at: now.subtract(const Duration(seconds: 61)), severity: 'INFO', message: 'pos.order paid by UPI after card failure · guest ••••7720 · amount ₹•••'),
      LogLine(id: 'l5', at: now.subtract(const Duration(seconds: 52)), severity: 'WARN', message: 'gateway status page: degraded (external)'),
      LogLine(id: 'l6', at: now.subtract(const Duration(seconds: 41)), severity: 'INFO', message: 'feature flag payments.fallback_upi_prompt = on'),
    ];
    // Every poll the "tail" gets one more line, so a screen that keeps polling shows it growing.
    _logSeq++;
    final extra = <LogLine>[
      for (var i = 0; i < _logSeq; i++)
        LogLine(id: 'x$i', at: now.subtract(Duration(seconds: 30 - i)), severity: i.isEven ? 'WARN' : 'ERROR', message: 'payments retry ${i + 2}/3 · latency ${4 + i}.1 s'),
    ];
    final all = [...base, ...extra];
    return [
      for (final l in all)
        if (severity == null || severity.isEmpty || severity == 'DEBUG' || _passes(l.severity, severity)) l,
    ];
  }

  /// `severity` is the lowest level wanted: WARN gives WARN and ERROR, ERROR only errors, INFO everything above debug.
  bool _passes(String line, String wanted) {
    const rank = {'DEBUG': 0, 'INFO': 1, 'WARN': 2, 'ERROR': 3};
    return (rank[line] ?? 1) >= (rank[wanted] ?? 0);
  }

  @override
  Future<List<SupportTicketItem>> tickets() async => [for (final t in _tickets) if (!_closedTickets.contains(t.id)) t];

  @override
  Future<String> requestSession(SessionRequest request) async {
    final id = 's-new-${++_seq}';
    String tenantName = request.tenantId;
    for (final t in _tenants) {
      if (t.id == request.tenantId) tenantName = t.name;
    }
    _sessions[id] = _MockSession(
      id: id,
      tenantId: request.tenantId,
      tenantName: tenantName,
      ticketId: request.ticketId,
      status: SessionStatuses.requested,
      scope: request.scope,
      endsAt: null,
      minutes: request.minutes,
      timeline: [],
    );
    log.add('request:${request.tenantId}');
    return id;
  }

  @override
  Future<SupportSessionDetail> session(String id) async {
    final s = _sessions[id];
    if (s == null) throw const ApiError(status: 404, code: 'SESSION_NOT_FOUND', message: 'Session not found.');
    // The tenant admin "approves" on the second look.
    if (s.status == SessionStatuses.requested) {
      s.looks++;
      if (s.looks >= 2) {
        s.status = SessionStatuses.active;
        s.endsAt = _clock().add(Duration(minutes: s.minutes));
        s.approvedBy = 'the tenant owner';
      }
    }
    final ticketId = s.ticketId;
    final isDemo = ticketId == 'tk-4821';
    return SupportSessionDetail(
      id: s.id,
      tenantId: s.tenantId,
      tenantName: s.tenantName,
      status: s.status,
      scope: s.scope,
      endsAt: s.endsAt,
      approvedBy: s.approvedBy,
      deviceName: s.deviceName,
      ticketId: ticketId,
      ticketNumber: isDemo ? 4821 : null,
      ticketSubject: isDemo ? 'POS 1 prints KOTs twice' : null,
      flagHint: isDemo ? 'printing.retry_v2' : null,
      timeline: List<TimelineEntry>.of(s.timeline),
    );
  }

  @override
  Future<void> runAction(String sessionId, String action, {String? target}) async {
    final s = _sessions[sessionId];
    if (s == null) throw const ApiError(status: 404, code: 'SESSION_NOT_FOUND', message: 'Session not found.');
    if (s.status != SessionStatuses.active) {
      throw const ApiError(status: 409, code: 'SESSION_NOT_ACTIVE', message: 'The session is not active.');
    }
    s.timeline.add(TimelineEntry(at: _clock(), text: target == null ? action : '$action · $target'));
    log.add('action:$sessionId:$action:${target ?? '-'}');
  }

  @override
  Future<void> endSession(String sessionId) async {
    final s = _sessions[sessionId];
    if (s == null) return;
    s.status = SessionStatuses.ended;
    log.add('end:$sessionId');
  }

  @override
  Future<void> addNote(String ticketId, String body) async {
    for (final s in _sessions.values) {
      if (s.ticketId == ticketId) s.timeline.add(TimelineEntry(at: _clock(), text: body));
    }
    log.add('note:$ticketId');
  }

  @override
  Future<void> closeTicket(String ticketId, {required String resolution, required String customerMessage}) async {
    _closedTickets.add(ticketId);
    log.add('close:$ticketId:$resolution');
  }
}

class _MockSession {
  _MockSession({
    required this.id,
    required this.tenantId,
    required this.tenantName,
    this.ticketId,
    required this.status,
    required this.scope,
    required this.endsAt,
    this.approvedBy,
    this.deviceName,
    this.minutes = 30,
    required this.timeline,
  });

  final String id;
  final String tenantId;
  final String tenantName;
  final String? ticketId;
  String status;
  final List<String> scope;
  DateTime? endsAt;
  String? approvedBy;
  final String? deviceName;
  final int minutes;
  final List<TimelineEntry> timeline;
  int looks = 0;
}
