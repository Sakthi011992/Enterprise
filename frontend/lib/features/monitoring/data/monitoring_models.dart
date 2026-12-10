import '../../inventory/data/json_read.dart';

/// Consent levels the admin can pick (`PUT /diagnostics/consent`).
const consentLevels = ['OFF', 'ERRORS_ONLY', 'STANDARD', 'FULL_DIAGNOSTIC'];

/// `GET /diagnostics/consent`.
class ConsentState {
  const ConsentState({required this.level, this.fullUntil, this.liveSessionsAllowed = true});

  final String level;
  final DateTime? fullUntil;
  final bool liveSessionsAllowed;

  factory ConsentState.fromJson(Map<String, dynamic> j) => ConsentState(
        level: jsonStr(j, 'level', 'ERRORS_ONLY'),
        fullUntil: DateTime.tryParse(jsonStr(j, 'fullUntil')),
        liveSessionsAllowed: jsonBool(j, 'liveSessionsAllowed', true),
      );
}

/// One tile of the health board: `pos_sync`, `printers`, `payments`, `whatsapp`, `screens`, `offline_queue`, `online_channels`.
class HealthTile {
  const HealthTile({required this.key, required this.status, this.text = ''});

  final String key;

  /// `OK`, `WARN` or `DOWN`.
  final String status;
  final String text;

  factory HealthTile.fromJson(Map<String, dynamic> j) =>
      HealthTile(key: jsonStr(j, 'key'), status: jsonStr(j, 'status', 'OK'), text: jsonStr(j, 'text'));
}

/// `GET /diagnostics/health`.
class HealthView {
  const HealthView({this.overall = 'OK', this.tiles = const [], this.appVersion});

  final String overall;
  final List<HealthTile> tiles;
  final String? appVersion;

  factory HealthView.fromJson(Map<String, dynamic> j) => HealthView(
        overall: jsonStr(j, 'overall', 'OK'),
        tiles: [for (final m in jsonMaps(j['tiles'])) HealthTile.fromJson(m)],
        appVersion: jsonStrOrNull(j, 'appVersion'),
      );
}

/// One grouped issue of `GET /diagnostics/issues`.
class IssueRow {
  const IssueRow({
    required this.id,
    required this.issue,
    this.time,
    this.device = '',
    this.count = 1,
    this.status = 'OPEN',
    this.actions = const [],
  });

  final String id;
  final String issue;
  final DateTime? time;
  final String device;
  final int count;

  /// `OPEN`, `AUTO_FIXED`, `SENT_TO_SUPPORT` or `RESOLVED`.
  final String status;

  /// `RESTART_DEVICE` and `RETRY`.
  final List<String> actions;

  factory IssueRow.fromJson(Map<String, dynamic> j) => IssueRow(
        id: jsonStr(j, 'id'),
        issue: jsonStr(j, 'issue'),
        time: DateTime.tryParse(jsonStr(j, 'time')),
        device: jsonStr(j, 'device'),
        count: jsonInt(j, 'count', 1),
        status: jsonStr(j, 'status', 'OPEN'),
        actions: jsonStrings(j['actions']),
      );
}

/// The latest run of one automatic check.
class CheckRow {
  const CheckRow({required this.check, required this.ok, this.durationMs = 0, this.detail, this.at});

  final String check;
  final bool ok;
  final int durationMs;
  final String? detail;
  final DateTime? at;

  factory CheckRow.fromJson(Map<String, dynamic> j) => CheckRow(
        check: jsonStr(j, 'check'),
        ok: jsonBool(j, 'ok', true),
        durationMs: jsonInt(j, 'durationMs'),
        detail: jsonStrOrNull(j, 'detail'),
        at: DateTime.tryParse(jsonStr(j, 'createdAt')),
      );
}

/// One line of the support access log.
class AccessLogEntry {
  const AccessLogEntry({required this.text, this.at});

  final String text;
  final DateTime? at;

  factory AccessLogEntry.fromJson(Map<String, dynamic> j) {
    final text = jsonStr(j, 'text', jsonStr(j, 'summary', jsonStr(j, 'message')));
    final fallback = [jsonStr(j, 'kind'), jsonStr(j, 'action')].where((s) => s.isNotEmpty).join(' · ');
    return AccessLogEntry(
      text: text.isEmpty ? fallback : text,
      at: DateTime.tryParse(jsonStr(j, 'at', jsonStr(j, 'createdAt'))),
    );
  }
}

class TicketNote {
  const TicketNote({required this.id, required this.body, this.authorKind = 'TENANT', this.at});

  final String id;
  final String body;

  /// `TENANT`, `PLATFORM` or `SYSTEM`.
  final String authorKind;
  final DateTime? at;

  factory TicketNote.fromJson(Map<String, dynamic> j) => TicketNote(
        id: jsonStr(j, 'id'),
        body: jsonStr(j, 'body'),
        authorKind: jsonStr(j, 'authorKind', 'TENANT'),
        at: DateTime.tryParse(jsonStr(j, 'createdAt')),
      );
}

/// A support ticket of this tenant.
class TicketRow {
  const TicketRow({
    required this.id,
    required this.subject,
    this.number = 0,
    this.status = 'OPEN',
    this.priority = 'P3',
    this.description,
    this.notes = const [],
    this.resolution,
    this.customerMessage,
    this.at,
  });

  final String id;
  final int number;
  final String subject;
  final String status;
  final String priority;
  final String? description;
  final List<TicketNote> notes;
  final String? resolution;
  final String? customerMessage;
  final DateTime? at;

  factory TicketRow.fromJson(Map<String, dynamic> j) => TicketRow(
        id: jsonStr(j, 'id'),
        number: jsonInt(j, 'number'),
        subject: jsonStr(j, 'subject'),
        status: jsonStr(j, 'status', 'OPEN'),
        priority: jsonStr(j, 'priority', 'P3'),
        description: jsonStrOrNull(j, 'description'),
        notes: [for (final m in jsonMaps(j['notes'])) TicketNote.fromJson(m)],
        resolution: jsonStrOrNull(j, 'resolution'),
        customerMessage: jsonStrOrNull(j, 'customerMessage'),
        at: DateTime.tryParse(jsonStr(j, 'createdAt')),
      );
}

/// Statuses of a support session.
abstract final class SessionStatuses {
  static const requested = 'REQUESTED';
  static const approved = 'APPROVED';
  static const declined = 'DECLINED';
  static const active = 'ACTIVE';
  static const ended = 'ENDED';
  static const expired = 'EXPIRED';
}

/// A live support session: support asks, the tenant admin approves, a countdown runs.
class SupportSessionRow {
  const SupportSessionRow({
    required this.id,
    required this.status,
    this.reason = '',
    this.scope = const [],
    this.minutes = 30,
    this.deviceName,
    this.requestedBy,
    this.ticketNumber,
    this.endsAt,
  });

  final String id;
  final String status;
  final String reason;

  /// `LOGS`, `ACTIONS`, `VIEW_AS`.
  final List<String> scope;
  final int minutes;
  final String? deviceName;
  final String? requestedBy;
  final int? ticketNumber;
  final DateTime? endsAt;

  bool get isRequested => status == SessionStatuses.requested;

  /// Running now (approved sessions count: the server flips APPROVED to ACTIVE when support joins).
  bool isRunning(DateTime now) =>
      (status == SessionStatuses.active || status == SessionStatuses.approved) && endsAt != null && endsAt!.isAfter(now);

  factory SupportSessionRow.fromJson(Map<String, dynamic> j) {
    final device = j['device'];
    final requester = j['requestedBy'];
    return SupportSessionRow(
      id: jsonStr(j, 'id'),
      status: jsonStr(j, 'status', SessionStatuses.requested),
      reason: jsonStr(j, 'reason'),
      scope: jsonStrings(j['scope']),
      minutes: jsonInt(j, 'minutes', 30),
      deviceName: device is Map ? jsonStrOrNull(Map<String, dynamic>.from(device), 'name') : jsonStrOrNull(j, 'deviceName'),
      requestedBy: requester is Map ? jsonStrOrNull(Map<String, dynamic>.from(requester), 'name') : jsonStrOrNull(j, 'requestedByName'),
      ticketNumber: j['ticketNumber'] is num ? (j['ticketNumber'] as num).toInt() : null,
      endsAt: DateTime.tryParse(jsonStr(j, 'endsAt')),
    );
  }
}
