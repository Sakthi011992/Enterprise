import '../../tabs/data/tabs_models.dart';
import 'queue_models.dart';
import 'queue_repository.dart';

/// In-memory queue API with the design board's rows (W-008 to W-013). Used by
/// `--dart-define=QUEUE_MOCK=true` and by widget tests. It records what the
/// desk sent so tests can check it.
class MockQueueRepository implements QueueRepository {
  MockQueueRepository({
    DateTime? now,
    List<QueueEntry>? entries,
    List<QueueTable>? tables,
    List<TabView>? tabs,
    QueueConfig? config,
  }) {
    final at = now ?? DateTime.now();
    _entries = List.of(entries ?? demoEntries(at));
    // Copies: the demo tables are const lists and seat() replaces entries.
    _tables = List.of(tables ?? demoTables());
    _tabs = List.of(tabs ?? demoTabs());
    _config = config ?? const QueueConfig(monitorPromo: [
      'Happy hour at the bar until 8 pm',
      'Start a bar tab. It moves to your table when you’re seated.',
    ]);
    _nextSeq = 14;
  }

  late List<QueueEntry> _entries;
  late List<QueueTable> _tables;
  late List<TabView> _tabs;
  late QueueConfig _config;
  late int _nextSeq;
  final int _seatedBase = 41;
  final int _noShowBase = 3;

  /// What the desk asked for, in order, for example `call:q-w010`.
  final List<String> log = [];
  NewQueueToken? lastCreate;
  Map<String, dynamic>? lastUpdate;
  ({String id, String tableId})? lastSeat;
  ({String id, String tabId})? lastLink;
  String? lastPrintedId;

  /// When set, the next call throws it once (to test error messages).
  Object? failNext;

  static const demoAreas = [
    QueueArea(id: 'a-indoor', name: 'Indoor'),
    QueueArea(id: 'a-rooftop', name: 'Rooftop'),
    QueueArea(id: 'a-bar', name: 'Bar'),
    QueueArea(id: 'a-outdoor', name: 'Outdoor'),
  ];

  static QueueRef? _area(String? id) {
    if (id == null) return null;
    for (final a in demoAreas) {
      if (a.id == id) return QueueRef(id: a.id, name: a.name);
    }
    return null;
  }

  static List<QueueEntry> demoEntries(DateTime now) => [
        QueueEntry(
          id: 'q-w008',
          token: 'W-008',
          guestName: 'Rahul S.',
          phoneMasked: '98•••••41',
          partySize: 4,
          group: 'B',
          area: _area('a-indoor'),
          whatsappConsent: true,
          status: QueueStatuses.called,
          position: 1,
          quotedMinutes: 25,
          waitedMinutes: 34,
          callCount: 1,
          calledAt: now.subtract(const Duration(minutes: 3)),
          graceUntil: now.add(const Duration(minutes: 7)),
          lastMessage: const QueueLastMessage(
            kind: QueueMessageKinds.called,
            status: QueueMessageStatuses.read,
            channel: QueueChannels.whatsapp,
          ),
          createdAt: now.subtract(const Duration(minutes: 34)),
        ),
        QueueEntry(
          id: 'q-w009',
          token: 'W-009',
          guestName: 'Sana K.',
          phoneMasked: '90•••••18',
          partySize: 6,
          group: 'C',
          whatsappConsent: true,
          status: QueueStatuses.waiting,
          position: 1,
          etaMinutes: 20,
          quotedMinutes: 30,
          waitedMinutes: 26,
          tab: const QueueTabRef(id: 'tab-t08', number: 'T-08'),
          lastMessage: const QueueLastMessage(
            kind: 'TOKEN_CREATED',
            status: QueueMessageStatuses.delivered,
            channel: QueueChannels.whatsapp,
          ),
          createdAt: now.subtract(const Duration(minutes: 26)),
        ),
        QueueEntry(
          id: 'q-w010',
          token: 'W-010',
          guestName: 'Priya M.',
          phoneMasked: '98•••••10',
          partySize: 2,
          group: 'A',
          area: _area('a-rooftop'),
          whatsappConsent: true,
          status: QueueStatuses.waiting,
          position: 1,
          etaMinutes: 10,
          quotedMinutes: 15,
          waitedMinutes: 22,
          lastMessage: const QueueLastMessage(
            kind: 'TOKEN_CREATED',
            status: QueueMessageStatuses.read,
            channel: QueueChannels.whatsapp,
          ),
          createdAt: now.subtract(const Duration(minutes: 22)),
        ),
        QueueEntry(
          id: 'q-w011',
          token: 'W-011',
          guestName: 'Vikram',
          phoneMasked: '99•••••27',
          partySize: 3,
          group: 'B',
          area: _area('a-outdoor'),
          whatsappConsent: true,
          status: QueueStatuses.onHold,
          position: 2,
          quotedMinutes: 20,
          waitedMinutes: 12,
          graceExtended: true,
          lastReply: '5 MIN',
          lastMessage: const QueueLastMessage(
            kind: 'GRACE_EXTENDED',
            status: QueueMessageStatuses.delivered,
            channel: QueueChannels.whatsapp,
          ),
          createdAt: now.subtract(const Duration(minutes: 12)),
        ),
        QueueEntry(
          id: 'q-w012',
          token: 'W-012',
          guestName: 'Ananya',
          phoneMasked: '97•••••63',
          partySize: 2,
          group: 'A',
          area: _area('a-bar'),
          whatsappConsent: true,
          status: QueueStatuses.waiting,
          position: 2,
          etaMinutes: 20,
          quotedMinutes: 20,
          waitedMinutes: 6,
          lastMessage: const QueueLastMessage(
            kind: 'TOKEN_CREATED',
            status: QueueMessageStatuses.delivered,
            channel: QueueChannels.whatsapp,
          ),
          createdAt: now.subtract(const Duration(minutes: 6)),
        ),
        QueueEntry(
          id: 'q-w013',
          token: 'W-013',
          guestName: 'Group of 8',
          phoneMasked: '96•••••05',
          partySize: 8,
          group: 'C',
          area: _area('a-indoor'),
          whatsappConsent: true,
          status: QueueStatuses.waiting,
          position: 2,
          etaMinutes: 45,
          quotedMinutes: 45,
          waitedMinutes: 2,
          lastMessage: const QueueLastMessage(
            kind: 'TOKEN_CREATED',
            status: QueueMessageStatuses.sent,
            channel: QueueChannels.sms,
          ),
          createdAt: now.subtract(const Duration(minutes: 2)),
        ),
      ];

  static List<QueueTable> demoTables() => const [
        QueueTable(id: 't-r5', name: 'R5', seats: 2, areaId: 'a-rooftop', areaName: 'Rooftop'),
        QueueTable(id: 't-i3', name: 'I3', seats: 4, areaId: 'a-indoor', areaName: 'Indoor'),
        QueueTable(
            id: 't-r2', name: 'R2', seats: 4, areaId: 'a-rooftop', areaName: 'Rooftop', status: 'OCCUPIED'),
        QueueTable(
            id: 't-b2', name: 'B2', seats: 6, areaId: 'a-bar', areaName: 'Bar', status: 'OCCUPIED'),
      ];

  static List<TabView> demoTabs() => const [
        TabView(
          id: 'tab-t08',
          number: 'T-08',
          guestName: 'Sana K.',
          security: TabSecurities.none,
          tabLimit: '5000.00',
          spent: '1240.00',
          remaining: '3760.00',
          status: TabStatuses.open,
          orderId: 'o-t08',
          itemCount: 3,
        ),
        TabView(
          id: 'tab-t09',
          number: 'T-09',
          guestName: 'Arjun',
          security: TabSecurities.none,
          tabLimit: '3000.00',
          spent: '420.00',
          remaining: '2580.00',
          status: TabStatuses.open,
          orderId: 'o-t09',
          itemCount: 2,
        ),
        TabView(
          id: 'tab-t11',
          number: 'T-11',
          guestName: 'Meera',
          security: TabSecurities.none,
          tabLimit: '3000.00',
          spent: '0.00',
          remaining: '3000.00',
          status: TabStatuses.open,
          orderId: 'o-t11',
        ),
      ];

  void _maybeFail() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  int _index(String id) => _entries.indexWhere((e) => e.id == id);

  QueueEntry _replace(String id, QueueEntry Function(QueueEntry e) change) {
    final i = _index(id);
    final next = change(_entries[i]);
    _entries[i] = next;
    return next;
  }

  QueueEntry _close(String id, String status) => _replace(
        id,
        (e) => e.copyWith(
          status: status,
          position: null,
          etaMinutes: null,
          closedAt: DateTime.now(),
          seatedAt: status == QueueStatuses.seated ? DateTime.now() : e.seatedAt,
        ),
      );

  static bool _matches(String filter, QueueEntry e) => switch (filter) {
        QueueFilters.active => e.isActive,
        QueueFilters.called => e.isCalled,
        QueueFilters.onHold => e.isOnHold,
        QueueFilters.seated => e.status == QueueStatuses.seated,
        QueueFilters.closed =>
          e.status == QueueStatuses.cancelled || e.status == QueueStatuses.noShow,
        _ => true,
      };

  @override
  Future<List<QueueEntry>> entries({String status = QueueFilters.active, String? group}) async {
    _maybeFail();
    final rows = [
      for (final e in _entries)
        if (_matches(status, e) && (group == null || e.group == group)) e,
    ];
    if (status == QueueFilters.active || status == QueueFilters.called || status == QueueFilters.onHold) {
      rows.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } else {
      rows.sort((a, b) => (b.closedAt ?? b.createdAt).compareTo(a.closedAt ?? a.createdAt));
    }
    return rows;
  }

  @override
  Future<QueueStats> stats() async {
    final active = [for (final e in _entries) if (e.isActive) e];
    final seatedNow = _entries.where((e) => e.status == QueueStatuses.seated).length;
    final noShowNow = _entries.where((e) => e.status == QueueStatuses.noShow).length;
    return QueueStats(
      waiting: active.length,
      avgWaitMinutes: 18,
      longestWaitMinutes: active.fold<int>(0, (m, e) => e.waitedMinutes > m ? e.waitedMinutes : m),
      seatedToday: _seatedBase + seatedNow,
      noShows: _noShowBase + noShowNow,
    );
  }

  @override
  Future<QueueEntry> create(NewQueueToken body) async {
    _maybeFail();
    lastCreate = body;
    log.add('create');
    final seq = _nextSeq++;
    final group = QueueGroups.of(body.partySize);
    final ahead = _entries.where((e) => e.isActive && e.group == group).length;
    final entry = QueueEntry(
      id: 'q-new$seq',
      token: 'W-${seq.toString().padLeft(3, '0')}',
      guestName: body.guestName,
      phoneMasked: body.phone == null ? '' : '••••••••',
      partySize: body.partySize,
      group: group,
      area: _area(body.areaId),
      notes: body.notes,
      whatsappConsent: body.whatsappConsent,
      status: QueueStatuses.waiting,
      position: ahead + 1,
      etaMinutes: (ahead + 1) * 10,
      quotedMinutes: (ahead + 1) * 10,
      createdAt: DateTime.now(),
    );
    _entries.add(entry);
    return entry;
  }

  @override
  Future<QueueEntry> update(String id, Map<String, dynamic> changes) async {
    _maybeFail();
    lastUpdate = changes;
    log.add('update:$id');
    return _replace(id, (e) {
      var next = e.copyWith(
        guestName: changes['guestName'] as String?,
        partySize: changes['partySize'] as int?,
      );
      if (changes.containsKey('areaId')) {
        next = next.copyWith(area: _area(changes['areaId'] as String?));
      }
      if (changes.containsKey('notes')) {
        next = next.copyWith(notes: changes['notes'] as String?);
      }
      return next;
    });
  }

  @override
  Future<QueueEntry> call(String id) async {
    _maybeFail();
    log.add('call:$id');
    final now = DateTime.now();
    return _replace(
      id,
      (e) => e.copyWith(
        status: QueueStatuses.called,
        callCount: e.callCount + 1,
        calledAt: now,
        graceUntil: now.add(const Duration(minutes: 10)),
        graceOver: false,
        lastMessage: const QueueLastMessage(
          kind: QueueMessageKinds.called,
          status: QueueMessageStatuses.sent,
          channel: QueueChannels.whatsapp,
        ),
      ),
    );
  }

  @override
  Future<QueueEntry> hold(String id) async {
    _maybeFail();
    log.add('hold:$id');
    return _replace(id, (e) => e.copyWith(status: QueueStatuses.onHold, etaMinutes: null));
  }

  @override
  Future<QueueEntry> resume(String id) async {
    _maybeFail();
    log.add('resume:$id');
    return _replace(id, (e) => e.copyWith(status: QueueStatuses.waiting));
  }

  @override
  Future<QueueEntry> seat(String id, {required String tableId}) async {
    _maybeFail();
    lastSeat = (id: id, tableId: tableId);
    log.add('seat:$id:$tableId');
    final ti = _tables.indexWhere((t) => t.id == tableId);
    final table = _tables[ti];
    _tables[ti] = QueueTable(
      id: table.id,
      name: table.name,
      seats: table.seats,
      areaId: table.areaId,
      areaName: table.areaName,
      status: 'OCCUPIED',
    );
    _close(id, QueueStatuses.seated);
    return _replace(id, (e) => e.copyWith(table: QueueRef(id: table.id, name: table.name)));
  }

  @override
  Future<QueueEntry> noShow(String id) async {
    _maybeFail();
    log.add('no-show:$id');
    return _close(id, QueueStatuses.noShow);
  }

  @override
  Future<QueueEntry> cancel(String id, {String? reason}) async {
    _maybeFail();
    log.add('cancel:$id');
    return _close(id, QueueStatuses.cancelled);
  }

  @override
  Future<QueueEntry> linkTab(String id, {required String tabId}) async {
    _maybeFail();
    lastLink = (id: id, tabId: tabId);
    log.add('link-tab:$id:$tabId');
    final tab = _tabs.firstWhere((t) => t.id == tabId);
    return _replace(id, (e) => e.copyWith(tab: QueueTabRef(id: tab.id, number: tab.number)));
  }

  @override
  Future<String> print(String id) async {
    _maybeFail();
    lastPrintedId = id;
    log.add('print:$id');
    return 'job-1';
  }

  @override
  Future<List<QueueMessage>> messages(String id) async {
    final e = _entries[_index(id)];
    final at = e.createdAt;
    return [
      QueueMessage(
        id: 'm1-$id',
        direction: 'OUT',
        channel: QueueChannels.whatsapp,
        kind: 'TOKEN_CREATED',
        body: 'Hi ${e.guestName}, your token is ${e.token}. You are number ${e.position ?? 1} in line.',
        status: QueueMessageStatuses.delivered,
        createdAt: at,
      ),
      if (e.lastReply != null)
        QueueMessage(
          id: 'm2-$id',
          direction: 'IN',
          channel: QueueChannels.whatsapp,
          body: e.lastReply!,
          status: QueueMessageStatuses.read,
          createdAt: at.add(const Duration(minutes: 5)),
        ),
    ];
  }

  @override
  Future<List<QueueSuggestion>> suggestions() async {
    final waiting = [for (final e in _entries) if (e.isWaiting) e];
    final out = <QueueSuggestion>[];
    for (final t in _tables) {
      if (!t.isFree) continue;
      final minParty = (t.seats * _config.minFillRatio).ceil();
      final fits = [
        for (final e in waiting)
          if (e.partySize <= t.seats &&
              e.partySize >= minParty &&
              (e.area == null || e.area!.id == t.areaId))
            e,
      ]..sort((a, b) {
          final aExact = a.area == null ? 1 : 0;
          final bExact = b.area == null ? 1 : 0;
          if (aExact != bExact) return aExact - bExact;
          final byAge = a.createdAt.compareTo(b.createdAt);
          return byAge != 0 ? byAge : b.partySize - a.partySize;
        });
      if (fits.isEmpty) continue;
      out.add(QueueSuggestion(
        table: QueueSuggestedTable(
          id: t.id,
          name: t.name,
          seats: t.seats,
          areaId: t.areaId,
          areaName: t.areaName,
        ),
        entry: fits.first,
      ));
    }
    return out;
  }

  @override
  Future<QueueConfig> config() async => _config;

  @override
  Future<QueueConfig> saveConfig(QueueConfig config) async {
    _maybeFail();
    log.add('save-config');
    return _config = config;
  }

  @override
  Future<QueueConfig> setPaused(bool paused) async {
    _maybeFail();
    log.add('pause:$paused');
    return _config = _config.copyWith(paused: paused);
  }

  @override
  Future<List<QueueArea>> areas() async => demoAreas;

  @override
  Future<List<QueueTable>> tables() async => List.of(_tables);

  @override
  Future<List<TabView>> linkableTabs() async => List.of(_tabs);
}
