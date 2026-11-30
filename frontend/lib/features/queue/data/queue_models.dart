/// Walk-in queue models (PLAN 2.2 config, 2.4 queue API). Wire values stay
/// as strings, with constants in the `Queue...` holder classes below.
library;

import '../../pos/data/pos_models.dart';

/// Wire values of `QueueStatus`.
abstract final class QueueStatuses {
  static const waiting = 'WAITING';
  static const onHold = 'ON_HOLD';
  static const called = 'CALLED';
  static const seated = 'SEATED';
  static const cancelled = 'CANCELLED';
  static const noShow = 'NO_SHOW';

  /// WAITING, ON_HOLD and CALLED: the party still counts in the queue.
  static const active = {waiting, onHold, called};

  static bool isActive(String status) => active.contains(status);
}

/// `?status=` values of `GET /queue`.
abstract final class QueueFilters {
  static const active = 'active';
  static const called = 'called';
  static const onHold = 'on_hold';
  static const seated = 'seated';
  static const closed = 'closed';

  static const all = [active, called, onHold, seated, closed];
}

/// Party groups (D-2): A is 1 to 2, B is 3 to 4, C is 5 and more.
abstract final class QueueGroups {
  static const a = 'A';
  static const b = 'B';
  static const c = 'C';

  static const all = [a, b, c];

  static String of(int partySize) => partySize <= 2 ? a : (partySize <= 4 ? b : c);
}

/// `QueueMessageStatus` wire values.
abstract final class QueueMessageStatuses {
  static const queued = 'QUEUED';
  static const sent = 'SENT';
  static const delivered = 'DELIVERED';
  static const read = 'READ';
  static const failed = 'FAILED';
}

/// `QueueMessageChannel` and `QueueMessageKind` wire values used by the desk.
abstract final class QueueChannels {
  static const whatsapp = 'WHATSAPP';
  static const sms = 'SMS';
}

abstract final class QueueMessageKinds {
  static const called = 'CALLED';
}

/// Staff realtime events (PLAN 2.6), published to the outlet room.
abstract final class QueueRealtimeEvents {
  static const updated = 'queue.updated';
  static const suggestion = 'queue.suggestion';
  static const reply = 'queue.reply';

  static const all = [updated, suggestion, reply];
}

/// `{id, name}` reference: an area or a table.
class QueueRef {
  const QueueRef({required this.id, required this.name});

  final String id;
  final String name;

  factory QueueRef.fromJson(Map<String, dynamic> j) =>
      QueueRef(id: readString(j, 'id'), name: readString(j, 'name'));
}

/// `{id, number}` of the bar tab linked to an entry.
class QueueTabRef {
  const QueueTabRef({required this.id, required this.number});

  final String id;
  final String number;

  factory QueueTabRef.fromJson(Map<String, dynamic> j) =>
      QueueTabRef(id: readString(j, 'id'), number: readString(j, 'number'));
}

/// `lastMessage` of an entry: the latest outgoing message.
class QueueLastMessage {
  const QueueLastMessage({required this.kind, required this.status, required this.channel});

  final String kind;
  final String status;
  final String channel;

  bool get isSms => channel == QueueChannels.sms;

  factory QueueLastMessage.fromJson(Map<String, dynamic> j) => QueueLastMessage(
        kind: readString(j, 'kind'),
        status: readString(j, 'status'),
        channel: readString(j, 'channel', QueueChannels.whatsapp),
      );
}

const Object _keep = Object();

/// `QueueEntryView` (PLAN 2.4). `area` null means Any. `position` is null once
/// the entry is closed.
class QueueEntry {
  const QueueEntry({
    required this.id,
    required this.token,
    required this.guestName,
    this.phoneMasked = '',
    required this.partySize,
    required this.group,
    this.area,
    this.notes,
    this.whatsappConsent = false,
    this.source = 'HOST',
    required this.status,
    this.position,
    this.etaMinutes,
    this.quotedMinutes = 0,
    this.waitedMinutes = 0,
    this.callCount = 0,
    this.calledAt,
    this.graceUntil,
    this.graceOver = false,
    this.graceExtended = false,
    this.lastReply,
    this.lastMessage,
    this.table,
    this.tab,
    required this.createdAt,
    this.seatedAt,
    this.closedAt,
  });

  final String id;
  final String token;
  final String guestName;
  final String phoneMasked;
  final int partySize;
  final String group;
  final QueueRef? area;
  final String? notes;
  final bool whatsappConsent;
  final String source;
  final String status;
  final int? position;
  final int? etaMinutes;
  final int quotedMinutes;
  final int waitedMinutes;
  final int callCount;
  final DateTime? calledAt;
  final DateTime? graceUntil;
  final bool graceOver;
  final bool graceExtended;
  final String? lastReply;
  final QueueLastMessage? lastMessage;
  final QueueRef? table;
  final QueueTabRef? tab;
  final DateTime createdAt;
  final DateTime? seatedAt;
  final DateTime? closedAt;

  bool get isActive => QueueStatuses.isActive(status);
  bool get isWaiting => status == QueueStatuses.waiting;
  bool get isOnHold => status == QueueStatuses.onHold;
  bool get isCalled => status == QueueStatuses.called;

  QueueEntry copyWith({
    String? guestName,
    int? partySize,
    String? status,
    Object? area = _keep,
    Object? notes = _keep,
    Object? position = _keep,
    Object? etaMinutes = _keep,
    int? waitedMinutes,
    int? callCount,
    Object? calledAt = _keep,
    Object? graceUntil = _keep,
    bool? graceOver,
    bool? graceExtended,
    Object? lastReply = _keep,
    Object? lastMessage = _keep,
    Object? table = _keep,
    Object? tab = _keep,
    Object? seatedAt = _keep,
    Object? closedAt = _keep,
  }) {
    final size = partySize ?? this.partySize;
    return QueueEntry(
      id: id,
      token: token,
      guestName: guestName ?? this.guestName,
      phoneMasked: phoneMasked,
      partySize: size,
      group: partySize == null ? group : QueueGroups.of(size),
      area: identical(area, _keep) ? this.area : area as QueueRef?,
      notes: identical(notes, _keep) ? this.notes : notes as String?,
      whatsappConsent: whatsappConsent,
      source: source,
      status: status ?? this.status,
      position: identical(position, _keep) ? this.position : position as int?,
      etaMinutes: identical(etaMinutes, _keep) ? this.etaMinutes : etaMinutes as int?,
      quotedMinutes: quotedMinutes,
      waitedMinutes: waitedMinutes ?? this.waitedMinutes,
      callCount: callCount ?? this.callCount,
      calledAt: identical(calledAt, _keep) ? this.calledAt : calledAt as DateTime?,
      graceUntil: identical(graceUntil, _keep) ? this.graceUntil : graceUntil as DateTime?,
      graceOver: graceOver ?? this.graceOver,
      graceExtended: graceExtended ?? this.graceExtended,
      lastReply: identical(lastReply, _keep) ? this.lastReply : lastReply as String?,
      lastMessage:
          identical(lastMessage, _keep) ? this.lastMessage : lastMessage as QueueLastMessage?,
      table: identical(table, _keep) ? this.table : table as QueueRef?,
      tab: identical(tab, _keep) ? this.tab : tab as QueueTabRef?,
      createdAt: createdAt,
      seatedAt: identical(seatedAt, _keep) ? this.seatedAt : seatedAt as DateTime?,
      closedAt: identical(closedAt, _keep) ? this.closedAt : closedAt as DateTime?,
    );
  }

  factory QueueEntry.fromJson(Map<String, dynamic> j) {
    final partySize = readInt(j, 'partySize', 1);
    final area = j['area'];
    final table = j['table'];
    final tab = j['tab'];
    final last = j['lastMessage'];
    return QueueEntry(
      id: readString(j, 'id'),
      token: readString(j, 'token'),
      guestName: readString(j, 'guestName'),
      phoneMasked: readString(j, 'phoneMasked'),
      partySize: partySize,
      group: readString(j, 'group', QueueGroups.of(partySize)),
      area: area is Map ? QueueRef.fromJson(asMap(area)) : null,
      notes: readStringOrNull(j, 'notes'),
      whatsappConsent: readBool(j, 'whatsappConsent'),
      source: readString(j, 'source', 'HOST'),
      status: readString(j, 'status', QueueStatuses.waiting),
      position: readIntOrNull(j, 'position'),
      etaMinutes: readIntOrNull(j, 'etaMinutes'),
      quotedMinutes: readInt(j, 'quotedMinutes'),
      waitedMinutes: readInt(j, 'waitedMinutes'),
      callCount: readInt(j, 'callCount'),
      calledAt: readDate(j, 'calledAt'),
      graceUntil: readDate(j, 'graceUntil'),
      graceOver: readBool(j, 'graceOver'),
      graceExtended: readBool(j, 'graceExtended'),
      lastReply: readStringOrNull(j, 'lastReply'),
      lastMessage: last is Map ? QueueLastMessage.fromJson(asMap(last)) : null,
      table: table is Map ? QueueRef.fromJson(asMap(table)) : null,
      tab: tab is Map ? QueueTabRef.fromJson(asMap(tab)) : null,
      createdAt: readDate(j, 'createdAt') ?? DateTime.now(),
      seatedAt: readDate(j, 'seatedAt'),
      closedAt: readDate(j, 'closedAt'),
    );
  }
}

/// One row of `GET /queue/:id/messages`.
class QueueMessage {
  const QueueMessage({
    required this.id,
    required this.direction,
    required this.channel,
    this.kind,
    required this.body,
    required this.status,
    required this.createdAt,
  });

  final String id;

  /// "OUT" (to the guest) or "IN" (from the guest).
  final String direction;
  final String channel;
  final String? kind;
  final String body;
  final String status;
  final DateTime createdAt;

  bool get isIncoming => direction == 'IN';

  factory QueueMessage.fromJson(Map<String, dynamic> j) => QueueMessage(
        id: readString(j, 'id'),
        direction: readString(j, 'direction', 'OUT'),
        channel: readString(j, 'channel', QueueChannels.whatsapp),
        kind: readStringOrNull(j, 'kind'),
        body: readString(j, 'body'),
        status: readString(j, 'status', QueueMessageStatuses.sent),
        createdAt: readDate(j, 'createdAt') ?? DateTime.now(),
      );
}

/// `GET /queue/stats`.
class QueueStats {
  const QueueStats({
    this.waiting = 0,
    this.avgWaitMinutes = 0,
    this.longestWaitMinutes = 0,
    this.seatedToday = 0,
    this.noShows = 0,
  });

  final int waiting;
  final int avgWaitMinutes;
  final int longestWaitMinutes;
  final int seatedToday;
  final int noShows;

  factory QueueStats.fromJson(Map<String, dynamic> j) => QueueStats(
        waiting: readInt(j, 'waiting'),
        avgWaitMinutes: readInt(j, 'avgWaitMinutes'),
        longestWaitMinutes: readInt(j, 'longestWaitMinutes'),
        seatedToday: readInt(j, 'seatedToday'),
        noShows: readInt(j, 'noShows'),
      );
}

/// The free table of a suggestion.
class QueueSuggestedTable {
  const QueueSuggestedTable({
    required this.id,
    required this.name,
    required this.seats,
    this.areaId,
    this.areaName,
  });

  final String id;
  final String name;
  final int seats;
  final String? areaId;
  final String? areaName;

  factory QueueSuggestedTable.fromJson(Map<String, dynamic> j) {
    final area = asMap(j['area']);
    return QueueSuggestedTable(
      id: readString(j, 'id'),
      name: readString(j, 'name'),
      seats: readInt(j, 'seats', 1),
      areaId: readStringOrNull(area, 'id'),
      areaName: readStringOrNull(area, 'name'),
    );
  }
}

/// One row of `GET /queue/suggestions`: a free table and its best party.
class QueueSuggestion {
  const QueueSuggestion({required this.table, required this.entry});

  final QueueSuggestedTable table;
  final QueueEntry entry;

  factory QueueSuggestion.fromJson(Map<String, dynamic> j) => QueueSuggestion(
        table: QueueSuggestedTable.fromJson(asMap(j['table'])),
        entry: QueueEntry.fromJson(asMap(j['entry'])),
      );
}

/// An area the host can pick as the seating preference.
class QueueArea {
  const QueueArea({required this.id, required this.name});

  final String id;
  final String name;
}

/// A table in the seat dialog.
class QueueTable {
  const QueueTable({
    required this.id,
    required this.name,
    required this.seats,
    this.areaId,
    this.areaName,
    this.status = 'FREE',
  });

  final String id;
  final String name;
  final int seats;
  final String? areaId;
  final String? areaName;
  final String status;

  bool get isFree => status == 'FREE';
}

/// `QueueConfigValue` (PLAN 2.2).
class QueueConfig {
  const QueueConfig({
    this.enabled = true,
    this.paused = false,
    this.selfJoin = false,
    this.graceMinutes = 10,
    this.autoNoShowAfterMinutes = 20,
    this.defaultMinutesPerParty = 8,
    this.minFillRatio = 0.5,
    this.whatsappEnabled = true,
    this.smsFallbackEnabled = false,
    this.defaultLocale = 'en',
    this.monitorLanguages = const ['en', 'ta', 'hi'],
    this.monitorPromo = const [],
  });

  final bool enabled;
  final bool paused;
  final bool selfJoin;
  final int graceMinutes;
  final int autoNoShowAfterMinutes;
  final int defaultMinutesPerParty;
  final double minFillRatio;
  final bool whatsappEnabled;
  final bool smsFallbackEnabled;
  final String defaultLocale;
  final List<String> monitorLanguages;
  final List<String> monitorPromo;

  QueueConfig copyWith({
    bool? enabled,
    bool? paused,
    bool? selfJoin,
    int? graceMinutes,
    int? autoNoShowAfterMinutes,
    int? defaultMinutesPerParty,
    double? minFillRatio,
    bool? whatsappEnabled,
    bool? smsFallbackEnabled,
    String? defaultLocale,
    List<String>? monitorLanguages,
    List<String>? monitorPromo,
  }) =>
      QueueConfig(
        enabled: enabled ?? this.enabled,
        paused: paused ?? this.paused,
        selfJoin: selfJoin ?? this.selfJoin,
        graceMinutes: graceMinutes ?? this.graceMinutes,
        autoNoShowAfterMinutes: autoNoShowAfterMinutes ?? this.autoNoShowAfterMinutes,
        defaultMinutesPerParty: defaultMinutesPerParty ?? this.defaultMinutesPerParty,
        minFillRatio: minFillRatio ?? this.minFillRatio,
        whatsappEnabled: whatsappEnabled ?? this.whatsappEnabled,
        smsFallbackEnabled: smsFallbackEnabled ?? this.smsFallbackEnabled,
        defaultLocale: defaultLocale ?? this.defaultLocale,
        monitorLanguages: monitorLanguages ?? this.monitorLanguages,
        monitorPromo: monitorPromo ?? this.monitorPromo,
      );

  factory QueueConfig.fromJson(Map<String, dynamic> j) {
    final whatsapp = asMap(j['whatsapp']);
    final sms = asMap(j['smsFallback']);
    final monitor = asMap(j['monitor']);
    final ratio = j['minFillRatio'];
    const d = QueueConfig();
    return QueueConfig(
      enabled: readBool(j, 'enabled', d.enabled),
      paused: readBool(j, 'paused', d.paused),
      selfJoin: readBool(j, 'selfJoin', d.selfJoin),
      graceMinutes: readInt(j, 'graceMinutes', d.graceMinutes),
      autoNoShowAfterMinutes: readInt(j, 'autoNoShowAfterMinutes', d.autoNoShowAfterMinutes),
      defaultMinutesPerParty: readInt(j, 'defaultMinutesPerParty', d.defaultMinutesPerParty),
      minFillRatio: ratio is num ? ratio.toDouble() : d.minFillRatio,
      whatsappEnabled: readBool(whatsapp, 'enabled', d.whatsappEnabled),
      smsFallbackEnabled: readBool(sms, 'enabled', d.smsFallbackEnabled),
      defaultLocale: readString(j, 'defaultLocale', d.defaultLocale),
      monitorLanguages:
          monitor['languages'] is List ? asStrings(monitor['languages']) : d.monitorLanguages,
      monitorPromo: monitor['promo'] is List ? asStrings(monitor['promo']) : d.monitorPromo,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'paused': paused,
        'selfJoin': selfJoin,
        'graceMinutes': graceMinutes,
        'autoNoShowAfterMinutes': autoNoShowAfterMinutes,
        'defaultMinutesPerParty': defaultMinutesPerParty,
        'minFillRatio': minFillRatio,
        'whatsapp': {'enabled': whatsappEnabled},
        'smsFallback': {'enabled': smsFallbackEnabled},
        'defaultLocale': defaultLocale,
        'monitor': {'languages': monitorLanguages, 'promo': monitorPromo},
      };
}

/// Body of `POST /queue`. A null phone and no consent makes a paper token.
class NewQueueToken {
  const NewQueueToken({
    required this.guestName,
    this.phone,
    required this.partySize,
    this.areaId,
    this.notes,
    this.whatsappConsent = false,
  });

  final String guestName;
  final String? phone;
  final int partySize;
  final String? areaId;
  final String? notes;
  final bool whatsappConsent;

  Map<String, dynamic> toJson() => {
        'guestName': guestName,
        if (phone != null && phone!.isNotEmpty) 'phone': phone,
        'partySize': partySize,
        if (areaId != null) 'areaId': areaId,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        'whatsappConsent': whatsappConsent,
      };
}
