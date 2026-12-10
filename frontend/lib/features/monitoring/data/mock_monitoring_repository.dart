import 'monitoring_models.dart';
import 'monitoring_repository.dart';

/// In-memory Monitoring data (the Phase 11 exit-test figures: Standard consent, one offline screen, one failed check).
class MockMonitoringRepository implements MonitoringRepository {
  MockMonitoringRepository({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static final MockMonitoringRepository shared = MockMonitoringRepository();

  final DateTime Function() _clock;

  ConsentState consentState = const ConsentState(level: 'STANDARD');
  HealthView healthView = const HealthView(
    overall: 'WARN',
    appVersion: '3.8.2',
    tiles: [
      HealthTile(key: 'pos_sync', status: 'OK', text: 'OK'),
      HealthTile(key: 'printers', status: 'WARN', text: '1 paper low'),
      HealthTile(key: 'payments', status: 'OK', text: 'OK'),
      HealthTile(key: 'whatsapp', status: 'OK', text: 'OK'),
      HealthTile(key: 'screens', status: 'WARN', text: '1 offline'),
      HealthTile(key: 'offline_queue', status: 'OK', text: '0 pending'),
    ],
  );
  List<IssueRow> issueRows = [
    const IssueRow(id: 'i1', issue: 'Lost connection to server', device: 'Rooftop TV 2', status: 'OPEN', actions: ['RESTART_DEVICE']),
    const IssueRow(id: 'i2', issue: 'KOT print failed, retried OK', device: 'Bar printer', count: 3, status: 'AUTO_FIXED'),
  ];
  List<CheckRow> checkRows = const [
    CheckRow(check: 'db', ok: true, durationMs: 12),
    CheckRow(check: 'workers', ok: true, durationMs: 4),
    CheckRow(check: 'device_heartbeat:rooftop', ok: false, detail: 'Rooftop TV 2'),
  ];
  List<AccessLogEntry> log = [const AccessLogEntry(text: 'Level changed to Standard by Admin')];
  List<TicketRow> ticketRows = [];
  List<SupportSessionRow> sessionRows = [];

  /// Calls received, as text, for tests: `consent:OFF`, `endAll`, `ticket:Subject`, `decide:id:true:30`, ...
  final List<String> calls = [];

  @override
  Future<ConsentState> consent() async => consentState;

  @override
  Future<ConsentState> setConsent(String level) async {
    calls.add('consent:$level');
    consentState = ConsentState(
      level: level,
      fullUntil: level == 'FULL_DIAGNOSTIC' ? _clock().add(const Duration(hours: 24)) : null,
    );
    log = [AccessLogEntry(text: 'Level changed to $level by Admin', at: _clock()), ...log];
    return consentState;
  }

  @override
  Future<void> endAllAccess() async {
    calls.add('endAll');
    consentState = const ConsentState(level: 'ERRORS_ONLY');
    sessionRows = [
      for (final s in sessionRows) s.isRequested || s.status == SessionStatuses.active ? _ended(s) : s,
    ];
  }

  SupportSessionRow _ended(SupportSessionRow s) =>
      SupportSessionRow(id: s.id, status: SessionStatuses.ended, reason: s.reason, scope: s.scope, minutes: s.minutes);

  @override
  Future<HealthView> health({String? outletId}) async => healthView;

  @override
  Future<List<IssueRow>> issues({String? outletId}) async => issueRows;

  @override
  Future<void> issueAction(String id, String action) async {
    calls.add('issue:$id:$action');
  }

  @override
  Future<List<CheckRow>> checks() async => checkRows;

  @override
  Future<List<AccessLogEntry>> accessLog() async => log;

  @override
  Future<List<TicketRow>> tickets() async => ticketRows;

  @override
  Future<TicketRow> ticket(String id) async => ticketRows.firstWhere((t) => t.id == id);

  @override
  Future<TicketRow> createTicket({required String subject, String? description, String? outletId}) async {
    calls.add('ticket:$subject');
    final row = TicketRow(
      id: 't${ticketRows.length + 1}',
      number: 4821 + ticketRows.length,
      subject: subject,
      description: description,
      at: _clock(),
    );
    ticketRows = [row, ...ticketRows];
    return row;
  }

  @override
  Future<void> addTicketNote(String id, String body) async {
    calls.add('note:$id:$body');
    ticketRows = [
      for (final t in ticketRows)
        if (t.id == id)
          TicketRow(
            id: t.id,
            number: t.number,
            subject: t.subject,
            status: t.status,
            priority: t.priority,
            description: t.description,
            notes: [...t.notes, TicketNote(id: 'n${t.notes.length + 1}', body: body, at: _clock())],
            at: t.at,
          )
        else
          t,
    ];
  }

  @override
  Future<List<SupportSessionRow>> sessions({String? status}) async => [
        for (final s in sessionRows)
          if (status == null || s.status == status) s,
      ];

  @override
  Future<void> decideSession(String id, {required bool approve, int? minutes}) async {
    calls.add('decide:$id:$approve:${minutes ?? '-'}');
    sessionRows = [
      for (final s in sessionRows)
        if (s.id == id)
          SupportSessionRow(
            id: s.id,
            status: approve ? SessionStatuses.active : SessionStatuses.declined,
            reason: s.reason,
            scope: s.scope,
            minutes: minutes ?? s.minutes,
            deviceName: s.deviceName,
            requestedBy: s.requestedBy,
            ticketNumber: s.ticketNumber,
            endsAt: approve ? _clock().add(Duration(minutes: minutes ?? s.minutes)) : null,
          )
        else
          s,
    ];
  }

  @override
  Future<void> endSession(String id) async {
    calls.add('end:$id');
    sessionRows = [for (final s in sessionRows) s.id == id ? _ended(s) : s];
  }
}
