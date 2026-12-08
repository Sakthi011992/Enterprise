import '../../inventory/data/json_read.dart';

/// Nav id of "AI Assistant" (nav_registry.dart). Route `/ai`, permission `ai.use`.
const aiNavId = 'ai';

/// Change set kinds (PLAN 2.1 `ChangeSetKind`) the mapping flow supports.
abstract final class AiKinds {
  static const menu = 'MENU';
  static const staff = 'STAFF';
  static const inventoryItems = 'INVENTORY_ITEMS';
  static const vendors = 'VENDORS';
  static const priceRule = 'PRICE_RULE';
  static const translations = 'TRANSLATIONS';

  /// Kinds that come from a file with columns.
  static const fileKinds = [menu, staff, inventoryItems, vendors];
}

/// Change set statuses.
abstract final class AiStatus {
  static const draft = 'DRAFT';
  static const applied = 'APPLIED';
  static const partiallyApplied = 'PARTIALLY_APPLIED';
  static const undone = 'UNDONE';
  static const discarded = 'DISCARDED';
}

/// Mapping confidence from the server.
abstract final class AiConfidence {
  static const high = 'HIGH';
  static const check = 'CHECK';
  static const low = 'LOW';
}

/// Row states of a change set item.
abstract final class AiItemState {
  static const ready = 'READY';
  static const needsInput = 'NEEDS_INPUT';
  static const applied = 'APPLIED';
  static const skipped = 'SKIPPED';
  static const failed = 'FAILED';
  static const undone = 'UNDONE';
}

/// The preview tabs.
enum AiPreviewTab { created, update, needsInput, all }

/// Monthly AI credits (`used` of `limit`; `limit` null = unlimited).
class AiCredits {
  const AiCredits({required this.used, this.limit});

  final int used;
  final int? limit;

  int? get remaining => limit == null ? null : (limit! - used).clamp(0, 1 << 30);
  bool get exhausted => remaining != null && remaining! <= 0;

  /// Reads `{used, limit}` or `{remaining, limit}`.
  factory AiCredits.fromJson(Map<String, dynamic> j) {
    final limit = j['limit'] == null ? null : jsonInt(j, 'limit');
    if (j.containsKey('used')) return AiCredits(used: jsonInt(j, 'used'), limit: limit);
    final remaining = j['remaining'] == null ? null : jsonInt(j, 'remaining');
    if (limit != null && remaining != null) return AiCredits(used: limit - remaining, limit: limit);
    return AiCredits(used: 0, limit: limit);
  }
}

/// One parsed sheet of an uploaded file (first rows only).
class AiSheet {
  const AiSheet({required this.name, required this.headers, this.rowCount = 0});

  final String name;
  final List<String> headers;
  final int rowCount;

  factory AiSheet.fromJson(Map<String, dynamic> j) => AiSheet(
        name: jsonStr(j, 'name'),
        headers: jsonStrings(j['headers']),
        rowCount: jsonInt(j, 'rowCount'),
      );
}

/// `POST /ai/files` answer.
class AiFileRef {
  const AiFileRef({required this.id, required this.name, required this.kind, this.sheets = const []});

  final String id;
  final String name;

  /// `xlsx`, `csv`, `pdf` or `image`.
  final String kind;
  final List<AiSheet> sheets;

  bool get hasSheets => sheets.isNotEmpty;

  factory AiFileRef.fromJson(Map<String, dynamic> j) => AiFileRef(
        id: jsonStr(j, 'id'),
        name: jsonStr(j, 'name'),
        kind: jsonStr(j, 'kind'),
        sheets: [for (final s in jsonMaps(j['sheets'])) AiSheet.fromJson(s)],
      );
}

/// A message of the thread.
class AiMessage {
  const AiMessage({
    required this.id,
    required this.role,
    required this.text,
    this.attachments = const [],
    this.changeSetId,
  });

  final String id;

  /// `USER` or `ASSISTANT`.
  final String role;
  final String text;

  /// File names.
  final List<String> attachments;
  final String? changeSetId;

  bool get isUser => role.toUpperCase() == 'USER';

  factory AiMessage.fromJson(Map<String, dynamic> j) => AiMessage(
        id: jsonStr(j, 'id'),
        role: jsonStr(j, 'role', 'ASSISTANT'),
        text: jsonStr(j, 'content', jsonStr(j, 'text')),
        attachments: [for (final a in jsonMaps(j['attachments'])) jsonStr(a, 'name')],
        changeSetId: jsonStrOrNull(j, 'changeSetId'),
      );
}

/// `{ new, update, needsInput }`.
class AiChangeCounts {
  const AiChangeCounts({this.created = 0, this.update = 0, this.needsInput = 0});

  final int created;
  final int update;
  final int needsInput;

  int get total => created + update + needsInput;
  int get applicable => created + update;

  factory AiChangeCounts.fromJson(Map<String, dynamic> j) => AiChangeCounts(
        created: jsonInt(j, 'new'),
        update: jsonInt(j, 'update'),
        needsInput: jsonInt(j, 'needsInput'),
      );
}

/// A change set in the history or in a send-message answer.
class AiChangeSetSummary {
  const AiChangeSetSummary({
    required this.id,
    required this.kind,
    required this.title,
    required this.status,
    this.counts = const AiChangeCounts(),
    this.createdAt,
    this.appliedAt,
  });

  final String id;
  final String kind;
  final String title;
  final String status;
  final AiChangeCounts counts;
  final DateTime? createdAt;
  final DateTime? appliedAt;

  bool get canUndo => status == AiStatus.applied || status == AiStatus.partiallyApplied;

  AiChangeSetSummary withStatus(String s) => AiChangeSetSummary(
        id: id,
        kind: kind,
        title: title,
        status: s,
        counts: counts,
        createdAt: createdAt,
        appliedAt: appliedAt,
      );

  factory AiChangeSetSummary.fromJson(Map<String, dynamic> j) => AiChangeSetSummary(
        id: jsonStr(j, 'id'),
        kind: jsonStr(j, 'kind'),
        title: jsonStr(j, 'title'),
        status: jsonStr(j, 'status', AiStatus.draft),
        counts: AiChangeCounts.fromJson(jsonMap(j['summary'])),
        createdAt: jsonDate(j, 'createdAt'),
        appliedAt: jsonDate(j, 'appliedAt'),
      );
}

/// `POST /ai/sessions/:id/messages` answer.
class AiSendResult {
  const AiSendResult({required this.messages, this.changeSets = const []});

  final List<AiMessage> messages;
  final List<AiChangeSetSummary> changeSets;

  factory AiSendResult.fromJson(Map<String, dynamic> j) => AiSendResult(
        messages: [for (final m in jsonMaps(j['messages'])) AiMessage.fromJson(m)],
        changeSets: [for (final c in jsonMaps(j['changeSets'])) AiChangeSetSummary.fromJson(c)],
      );
}

/// One column of the mapping suggestion.
class AiMappingColumn {
  const AiMappingColumn({required this.header, this.target, required this.confidence, this.sample = ''});

  final String header;

  /// A target key (`item_name`, `variant_price:bottle`, `ignore`...); null = not mapped.
  final String? target;
  final String confidence;
  final String sample;

  AiMappingColumn withTarget(String? t) =>
      AiMappingColumn(header: header, target: t, confidence: confidence, sample: sample);

  factory AiMappingColumn.fromJson(Map<String, dynamic> j) => AiMappingColumn(
        header: jsonStr(j, 'header'),
        target: jsonStrOrNull(j, 'target'),
        confidence: jsonStr(j, 'confidence', AiConfidence.check),
        sample: jsonStr(j, 'sample'),
      );
}

class AiMappingSuggestion {
  const AiMappingSuggestion({required this.columns, this.profileId});

  final List<AiMappingColumn> columns;
  final String? profileId;

  factory AiMappingSuggestion.fromJson(Map<String, dynamic> j) => AiMappingSuggestion(
        columns: [for (final c in jsonMaps(j['columns'])) AiMappingColumn.fromJson(c)],
        profileId: jsonStrOrNull(j, 'profileId'),
      );
}

/// One row of a change set preview.
class AiChangeItem {
  const AiChangeItem({
    required this.id,
    this.row,
    required this.entity,
    required this.action,
    required this.state,
    this.issues = const [],
    this.data = const {},
  });

  final String id;
  final int? row;
  final String entity;

  /// `CREATE`, `UPDATE` or `SKIP`.
  final String action;
  final String state;
  final List<String> issues;
  final Map<String, dynamic> data;

  bool get needsInput => state == AiItemState.needsInput;
  bool get isUpdate => action == 'UPDATE';

  String get name => jsonStr(data, 'name', jsonStr(data, 'username', jsonStr(data, 'title')));
  String get category => jsonStr(data, 'category');
  String get taxClass => jsonStr(data, 'taxClass', jsonStr(data, 'tax_class'));

  /// Base price text (menu items without variants).
  String get price => jsonStr(data, 'price');

  /// Variant price by label (`30 ml`, `bottle`...); `variants` is a list of `{label, price}` or a map.
  String variantPrice(String label) {
    final v = data['variants'];
    if (v is Map) return v[label]?.toString() ?? '';
    if (v is List) {
      for (final e in v) {
        if (e is Map && e['label']?.toString().toLowerCase() == label.toLowerCase()) return e['price']?.toString() ?? '';
      }
    }
    return '';
  }

  AiChangeItem copyWith({Map<String, dynamic>? data, String? action, String? state, List<String>? issues}) =>
      AiChangeItem(
        id: id,
        row: row,
        entity: entity,
        action: action ?? this.action,
        state: state ?? this.state,
        issues: issues ?? this.issues,
        data: data ?? this.data,
      );

  factory AiChangeItem.fromJson(Map<String, dynamic> j) => AiChangeItem(
        id: jsonStr(j, 'id'),
        row: j['row'] is num ? (j['row'] as num).toInt() : null,
        entity: jsonStr(j, 'entity'),
        action: jsonStr(j, 'action', 'CREATE'),
        state: jsonStr(j, 'state', AiItemState.ready),
        issues: jsonStrings(j['issues']),
        data: jsonMap(j['data']),
      );
}

/// `GET /ai/change-sets/:id`.
class AiChangeSetPage {
  const AiChangeSetPage({
    required this.summary,
    required this.items,
    this.status = AiStatus.draft,
    this.kind = AiKinds.menu,
    this.title = '',
    this.total,
  });

  final AiChangeCounts summary;
  final List<AiChangeItem> items;
  final String status;
  final String kind;
  final String title;
  final int? total;

  factory AiChangeSetPage.fromJson(Map<String, dynamic> j) {
    final set = jsonMap(j['changeSet']);
    return AiChangeSetPage(
      summary: AiChangeCounts.fromJson(jsonMap(j['summary'])),
      items: [for (final i in jsonMaps(j['items'])) AiChangeItem.fromJson(i)],
      status: jsonStr(j, 'status', jsonStr(set, 'status', AiStatus.draft)),
      kind: jsonStr(j, 'kind', jsonStr(set, 'kind', AiKinds.menu)),
      title: jsonStr(j, 'title', jsonStr(set, 'title')),
      total: j['total'] is num ? (j['total'] as num).toInt() : null,
    );
  }
}

/// An invite link created for an imported staff member.
class AiInviteLink {
  const AiInviteLink({required this.name, required this.url});

  final String name;
  final String url;

  factory AiInviteLink.fromJson(Map<String, dynamic> j) => AiInviteLink(
        name: jsonStr(j, 'name', jsonStr(j, 'username')),
        url: jsonStr(j, 'url', jsonStr(j, 'link')),
      );
}

/// `POST /ai/change-sets/:id/apply` answer.
class AiApplyResult {
  const AiApplyResult({
    required this.status,
    required this.applied,
    this.skipped = 0,
    this.failed = 0,
    this.inviteLinks = const [],
  });

  final String status;
  final int applied;
  final int skipped;
  final int failed;
  final List<AiInviteLink> inviteLinks;

  factory AiApplyResult.fromJson(Map<String, dynamic> j) {
    final s = jsonMap(j['summary']);
    final links = jsonMaps(j['inviteLinks']);
    return AiApplyResult(
      status: jsonStr(j, 'status', AiStatus.applied),
      applied: jsonInt(s, 'applied', jsonInt(j, 'applied')),
      skipped: jsonInt(s, 'skipped', jsonInt(j, 'skipped')),
      failed: jsonInt(s, 'failed', jsonInt(j, 'failed')),
      inviteLinks: [for (final l in links) AiInviteLink.fromJson(l)],
    );
  }
}

/// A step of the setup checklist.
class AiChecklistStep {
  const AiChecklistStep({required this.key, required this.label, required this.done});

  final String key;
  final String label;
  final bool done;

  factory AiChecklistStep.fromJson(Map<String, dynamic> j) => AiChecklistStep(
        key: jsonStr(j, 'key', jsonStr(j, 'id')),
        label: jsonStr(j, 'label', jsonStr(j, 'title')),
        done: jsonBool(j, 'done'),
      );
}

/// `GET /ai/insights/daily`.
class AiDailyInsight {
  const AiDailyInsight({required this.date, required this.text, this.byAi = false});

  final String date;
  final String text;
  final bool byAi;

  factory AiDailyInsight.fromJson(Map<String, dynamic> j) =>
      AiDailyInsight(date: jsonStr(j, 'date'), text: jsonStr(j, 'text'), byAi: jsonBool(j, 'byAi'));
}

class AiForecastDay {
  const AiForecastDay({required this.date, required this.net, required this.covers});

  final String date;
  final num net;
  final int covers;
}

class AiForecastItem {
  const AiForecastItem({required this.productId, required this.name, required this.qty});

  final String productId;
  final String name;
  final num qty;
}

/// `GET /ai/insights/forecast`.
class AiForecast {
  const AiForecast({required this.days, required this.topItems});

  final List<AiForecastDay> days;
  final List<AiForecastItem> topItems;

  factory AiForecast.fromJson(Map<String, dynamic> j) => AiForecast(
        days: [
          for (final d in jsonMaps(j['days']))
            AiForecastDay(date: jsonStr(d, 'date'), net: decimalValue(d['net']), covers: jsonInt(d, 'covers')),
        ],
        topItems: [
          for (final i in jsonMaps(j['topItems']))
            AiForecastItem(productId: jsonStr(i, 'productId'), name: jsonStr(i, 'name'), qty: decimalValue(i['qty'])),
        ],
      );
}

/// Query of the insight providers.
typedef AiInsightQuery = ({String outletId, String date});

/// A file the person picked.
class AiPickedFile {
  const AiPickedFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}
