import '../../../core/auth/api_error.dart';
import 'ai_models.dart';
import 'ai_repository.dart';

/// The 14 categories the mock tenant already has.
const mockKnownCategories = <String>[
  'Whisky', 'Rum', 'Vodka', 'Gin', 'Brandy', 'Beer', 'Wine', 'Cocktails', 'Mocktails', 'Starters', 'Mains',
  'Biryani', 'Desserts', 'Soft drinks',
];

/// In-memory AI Assistant for `AI_MOCK=true` and the widget tests. It reproduces the Phase 11 exit-test menu
/// import: 186 rows, New 172 / Update 10 / Needs input 4, 182 applied after "Skip rows with issues".
class MockAiRepository implements AiRepository {
  MockAiRepository({
    int creditsUsed = 90,
    int? creditsLimit = 500,
    this.sendError,
    this.insightsError,
  })  : _used = creditsUsed,
        _limit = creditsLimit;

  /// One instance for the whole app run (`AI_MOCK=true`).
  static final MockAiRepository shared = MockAiRepository();

  int _used;
  final int? _limit;

  /// Thrown by [sendMessage] when set (for example a 402).
  final ApiError? sendError;

  /// Thrown by the insight calls when set.
  final Object? insightsError;

  /// Every call, for example `apply:cs-1:skip=true`.
  final List<String> calls = [];

  int _seq = 0;
  final Map<String, _MockSet> _sets = {};
  final List<String> _setOrder = [];
  final Map<String, AiFileRef> _files = {};
  final Set<String> _done = {'taxes', 'floor', 'printers', 'payments'};

  String _id(String p) => '$p-${++_seq}';

  @override
  Future<AiCredits?> credits() async {
    calls.add('credits');
    return AiCredits(used: _used, limit: _limit);
  }

  @override
  Future<List<AiChecklistStep>> checklist() async {
    calls.add('checklist');
    const keys = ['menu', 'taxes', 'staff', 'floor', 'printers', 'payments', 'theme'];
    const labels = {
      'menu': 'Menu', 'taxes': 'Taxes', 'staff': 'Staff', 'floor': 'Floor plan', 'printers': 'Printers',
      'payments': 'Payment methods', 'theme': 'Theme & branding',
    };
    return [for (final k in keys) AiChecklistStep(key: k, label: labels[k]!, done: _done.contains(k))];
  }

  @override
  Future<String> createSession() async {
    calls.add('createSession');
    return _id('session');
  }

  @override
  Future<AiSendResult> sendMessage(String sessionId, String text, {List<String> fileIds = const []}) async {
    calls.add('send:$text');
    final err = sendError;
    if (err != null) throw err;
    if (_limit != null && _used >= _limit) {
      throw const ApiError(status: 402, code: 'AI_CREDITS_EXHAUSTED', message: 'No AI credits left.');
    }
    _used += 1;
    final names = [for (final id in fileIds) _files[id]?.name ?? id];
    final user = AiMessage(id: _id('msg'), role: 'USER', text: text, attachments: names);
    final lower = text.toLowerCase();
    if (lower.contains('happy hour')) {
      final cs = _newSet(AiKinds.priceRule, 'Happy hour 5-8 pm, 30% off', [
        _MockItem(
          row: null,
          entity: 'priceRule',
          action: 'CREATE',
          data: {'name': 'Happy hour 5-8 pm', 'category': 'Beer', 'percentOff': '30'},
        ),
      ]);
      final bot = AiMessage(
        id: _id('msg'),
        role: 'ASSISTANT',
        text: 'I drafted a happy hour price rule: 30% off, 5 to 8 pm. Review it, then apply.',
        changeSetId: cs.id,
      );
      return AiSendResult(messages: [user, bot], changeSets: [cs.summary()]);
    }
    final reply = lower.contains('translate')
        ? 'I can translate your menu to Tamil. Names and descriptions come back as a proposal you can review.'
        : (fileIds.isEmpty
            ? 'Tell me what to set up, or drop a menu or staff file here.'
            : 'I read the file. Check the column mapping, then build a preview.');
    return AiSendResult(messages: [user, AiMessage(id: _id('msg'), role: 'ASSISTANT', text: reply)]);
  }

  @override
  Future<AiFileRef> uploadFile(String name, List<int> bytes) async {
    calls.add('upload:$name');
    final lower = name.toLowerCase();
    final isStaff = lower.contains('staff');
    final kind = lower.endsWith('.pdf')
        ? 'pdf'
        : (lower.endsWith('.csv') ? 'csv' : (lower.endsWith('.xlsx') ? 'xlsx' : 'image'));
    final sheets = kind == 'pdf' || kind == 'image'
        ? const <AiSheet>[]
        : [
            if (isStaff)
              const AiSheet(name: 'Staff', headers: ['Name', 'Username', 'Phone', 'Role'], rowCount: 18)
            else
              const AiSheet(
                name: 'Menu',
                headers: ['Item Name', 'Rate (30)', 'Btl Rate', 'Grp', 'Remarks'],
                rowCount: 186,
              ),
          ];
    final f = AiFileRef(id: _id('file'), name: name, kind: kind, sheets: sheets);
    _files[f.id] = f;
    return f;
  }

  static const _menuSuggestion = <String, (String?, String, String)>{
    'Item Name': ('item_name', AiConfidence.high, 'Single Malt 12Y'),
    'Rate (30)': ('variant_price:30 ml', AiConfidence.high, '280'),
    'Btl Rate': ('variant_price:bottle', AiConfidence.check, '6200'),
    'Grp': ('category', AiConfidence.check, 'SPRT'),
    'Remarks': ('ignore', AiConfidence.check, 'new stock'),
  };
  static const _staffSuggestion = <String, (String?, String, String)>{
    'Name': ('name', AiConfidence.high, 'Asha Rao'),
    'Username': ('username', AiConfidence.high, 'asha'),
    'Phone': ('phone', AiConfidence.check, '98450 11122'),
    'Role': ('persona', AiConfidence.check, 'Cashier'),
  };

  @override
  Future<AiMappingSuggestion> suggestMapping({required String fileId, required String sheet, required String kind}) async {
    calls.add('suggest:$kind');
    final file = _files[fileId];
    var headers = const <String>[];
    if (file != null && file.sheets.isNotEmpty) {
      headers = file.sheets.firstWhere((s) => s.name == sheet, orElse: () => file.sheets.first).headers;
    }
    final table = kind == AiKinds.staff ? _staffSuggestion : _menuSuggestion;
    return AiMappingSuggestion(columns: [
      for (final h in headers)
        if (table[h] != null)
          AiMappingColumn(header: h, target: table[h]!.$1, confidence: table[h]!.$2, sample: table[h]!.$3)
        else
          AiMappingColumn(header: h, target: null, confidence: AiConfidence.low, sample: ''),
    ]);
  }

  @override
  Future<void> saveMappingProfile({
    required String kind,
    required String name,
    required List<String> headers,
    required Map<String, String?> mapping,
  }) async {
    calls.add('saveMapping:$kind');
  }

  _MockSet _newSet(String kind, String title, List<_MockItem> items) {
    final s = _MockSet(id: _id('cs'), kind: kind, title: title, items: items, createdAt: DateTime(2026, 12, 8, 12));
    for (final i in items) {
      i.id = _id('item');
      s.revalidate(i);
    }
    _sets[s.id] = s;
    _setOrder.insert(0, s.id);
    return s;
  }

  @override
  Future<AiChangeSetSummary> buildChangeSet({
    required String kind,
    required String fileId,
    required String sheet,
    required Map<String, String?> mapping,
    bool createMissingCategories = false,
  }) async {
    calls.add('build:$kind:create=$createMissingCategories');
    final items = kind == AiKinds.staff ? _staffItems() : _menuItems();
    final s = _newSet(kind, kind == AiKinds.staff ? 'Staff import' : 'Menu import', items);
    s.createMissing = createMissingCategories;
    for (final i in items) {
      s.revalidate(i);
    }
    return s.summary();
  }

  /// 186 rows: 10 updates, 172 new, 4 with issues (rows 12, 48, 91, 132).
  List<_MockItem> _menuItems() {
    final items = <_MockItem>[];
    for (var row = 1; row <= 186; row++) {
      final category = mockKnownCategories[row % mockKnownCategories.length];
      final spirit = row % 3 == 0;
      final item = _MockItem(
        row: row,
        entity: 'product',
        action: row <= 10 ? 'UPDATE' : 'CREATE',
        data: {
          'name': 'Item $row',
          'category': category,
          'taxClass': spirit ? 'VAT liquor' : 'GST 5%',
          if (spirit) 'variants': {'30 ml': '${150 + row}', 'bottle': '${3000 + row * 10}'} else 'price': '${120 + row}',
        },
      );
      switch (row) {
        case 12:
          item.data
            ..['name'] = 'Royal Stag 750'
            ..['category'] = 'Whisky'
            ..['variants'] = {'30 ml': '', 'bottle': ''}
            ..remove('price');
        case 48:
          item.data['name'] = 'Item 47';
          item.dupOf = 'Item 47';
        case 91:
          item.data
            ..['name'] = 'Mango Smoothie'
            ..['category'] = 'Smoothies'
            ..['taxClass'] = 'GST 5%'
            ..['price'] = '160';
        case 132:
          item.data
            ..['name'] = 'Bloody Mary'
            ..['category'] = 'Cocktails'
            ..remove('variants')
            ..['price'] = 'N/A';
      }
      items.add(item);
    }
    return items;
  }

  /// 18 staff: 15 fit the plan, 3 are over the 15-user limit.
  List<_MockItem> _staffItems() => [
        for (var i = 1; i <= 18; i++)
          _MockItem(
            row: i,
            entity: 'user',
            action: 'CREATE',
            data: {'name': 'Staff $i', 'username': 'staff$i', 'persona': 'Cashier'},
            overLimit: i > 15,
          ),
      ];

  @override
  Future<List<AiChangeSetSummary>> history({String? kind}) async {
    calls.add('history');
    return [
      for (final id in _setOrder)
        if (kind == null || _sets[id]!.kind == kind) _sets[id]!.summary(),
    ];
  }

  @override
  Future<AiChangeSetPage> changeSet(String id, {String filter = 'all', int page = 1}) async {
    calls.add('changeSet:$id:$filter:$page');
    final s = _set(id);
    final rows = filter == 'needs_input' ? s.items.where((i) => i.state == AiItemState.needsInput).toList() : s.items;
    const size = 100;
    final from = (page - 1) * size;
    final slice = from >= rows.length ? <_MockItem>[] : rows.sublist(from, (from + size).clamp(0, rows.length));
    return AiChangeSetPage(
      summary: s.counts(),
      items: [for (final i in slice) i.toModel()],
      status: s.status,
      kind: s.kind,
      title: s.title,
      total: rows.length,
    );
  }

  @override
  Future<AiChangeItem> patchItem(String id, String itemId, {Map<String, dynamic>? data, String? action}) async {
    calls.add('patch:$itemId');
    final s = _set(id);
    final item = s.items.firstWhere((i) => i.id == itemId);
    if (data != null) item.data = {...item.data, ...data};
    if (action != null) item.action = action;
    s.revalidate(item);
    return item.toModel();
  }

  @override
  Future<AiApplyResult> apply(String id, {required bool skipIssues, bool createMissingCategories = false}) async {
    calls.add('apply:$id:skip=$skipIssues');
    final s = _set(id);
    if (createMissingCategories && !s.createMissing) {
      s.createMissing = true;
      for (final i in s.items) {
        s.revalidate(i);
      }
    }
    final blocked = s.items.where((i) => i.state == AiItemState.needsInput).toList();
    if (blocked.any((i) => !i.overLimit) && !skipIssues) {
      throw const ApiError(status: 409, code: 'CHANGE_SET_HAS_ISSUES', message: 'Some rows need your input.');
    }
    var applied = 0;
    final links = <AiInviteLink>[];
    for (final i in s.items) {
      if (i.state == AiItemState.ready && i.action != 'SKIP') {
        i.state = AiItemState.applied;
        applied += 1;
        if (i.entity == 'user') {
          links.add(AiInviteLink(name: i.data['name'].toString(), url: 'https://app.example.test/invite/${i.data['username']}'));
        }
      }
    }
    s.status = blocked.isEmpty ? AiStatus.applied : AiStatus.partiallyApplied;
    s.appliedAt = DateTime(2026, 12, 8, 12, 5);
    if (s.kind == AiKinds.menu) _done.add('menu');
    if (s.kind == AiKinds.staff) _done.add('staff');
    return AiApplyResult(
      status: s.status,
      applied: applied,
      skipped: blocked.length,
      inviteLinks: links,
    );
  }

  @override
  Future<void> undo(String id) async {
    calls.add('undo:$id');
    final s = _set(id);
    if (s.status != AiStatus.applied && s.status != AiStatus.partiallyApplied) {
      throw const ApiError(status: 409, code: 'CHANGE_SET_NOT_UNDOABLE', message: 'This change set cannot be undone.');
    }
    for (final i in s.items) {
      if (i.state == AiItemState.applied) i.state = AiItemState.undone;
    }
    s.status = AiStatus.undone;
    if (s.kind == AiKinds.menu) _done.remove('menu');
    if (s.kind == AiKinds.staff) _done.remove('staff');
  }

  @override
  Future<AiDailyInsight> dailyInsight({required String outletId, required String date}) async {
    calls.add('daily:$outletId:$date');
    final err = insightsError;
    if (err != null) throw err;
    return AiDailyInsight(
      date: date,
      byAi: true,
      text: 'Yesterday you sold Rs 84,200 across 61 orders and 212 covers. '
          'That is 8% above the last four Mondays. '
          'Single Malt 12Y and the Classic Mojito led the day. '
          'Two bills had discounts above 20% and one void was over Rs 1,500. '
          'House Whisky ran out at 9 pm.',
    );
  }

  @override
  Future<AiForecast> forecast({required String outletId, int days = 7}) async {
    calls.add('forecast:$outletId:$days');
    final err = insightsError;
    if (err != null) throw err;
    return AiForecast(
      days: [
        for (var d = 0; d < days; d++)
          AiForecastDay(
            date: '2026-12-${(9 + d).toString().padLeft(2, '0')}',
            net: 70000 + d * 4500,
            covers: 180 + d * 12,
          ),
      ],
      topItems: const [
        AiForecastItem(productId: 'p1', name: 'Classic Mojito', qty: 142),
        AiForecastItem(productId: 'p2', name: 'Chicken Biryani', qty: 96),
        AiForecastItem(productId: 'p3', name: 'Premium Lager 650 ml', qty: 88),
      ],
    );
  }

  _MockSet _set(String id) {
    final s = _sets[id];
    if (s == null) throw const ApiError(status: 404, code: 'CHANGE_SET_NOT_FOUND', message: 'Change set not found.');
    return s;
  }
}

class _MockItem {
  _MockItem({
    required this.row,
    required this.entity,
    required this.action,
    required this.data,
    this.overLimit = false,
  });

  String id = '';
  final int? row;
  final String entity;
  String action;
  Map<String, dynamic> data;
  final bool overLimit;

  /// Name this row duplicates (cleared by renaming or by choosing another action).
  String? dupOf;
  String state = AiItemState.ready;
  List<String> issues = [];

  AiChangeItem toModel() => AiChangeItem(
        id: id,
        row: row,
        entity: entity,
        action: action,
        state: state,
        issues: List.of(issues),
        data: Map.of(data),
      );
}

class _MockSet {
  _MockSet({required this.id, required this.kind, required this.title, required this.items, required this.createdAt});

  final String id;
  final String kind;
  final String title;
  final List<_MockItem> items;
  final DateTime createdAt;
  String status = AiStatus.draft;
  DateTime? appliedAt;
  bool createMissing = false;

  static bool _isNumber(String s) => num.tryParse(s.trim()) != null;

  /// The server's validation, reduced to the issues of the exit test.
  void revalidate(_MockItem i) {
    if (i.state == AiItemState.applied || i.state == AiItemState.undone) return;
    final out = <String>[];
    if (i.overLimit) out.add('OVER_LIMIT');
    if (i.entity == 'product') {
      final prices = <String>[
        if (i.data['price'] != null) i.data['price'].toString(),
        if (i.data['variants'] is Map) ...[for (final v in (i.data['variants'] as Map).values) v.toString()],
      ];
      final given = prices.where((p) => p.trim().isNotEmpty).toList();
      if (given.isEmpty) {
        out.add('PRICE_MISSING');
      } else if (given.any((p) => !_isNumber(p))) {
        out.add('NOT_A_NUMBER');
      }
      final cat = (i.data['category'] ?? '').toString();
      if (!createMissing && !mockKnownCategories.contains(cat)) out.add('UNKNOWN_CATEGORY');
      if (i.dupOf != null && i.action == 'CREATE' && i.data['name'] == i.dupOf) out.add('DUPLICATE');
    }
    i.issues = out;
    i.state = out.isEmpty ? AiItemState.ready : AiItemState.needsInput;
  }

  AiChangeCounts counts() {
    var created = 0;
    var update = 0;
    var needs = 0;
    for (final i in items) {
      if (i.state == AiItemState.needsInput) {
        needs += 1;
      } else if (i.state == AiItemState.ready) {
        if (i.action == 'UPDATE') {
          update += 1;
        } else if (i.action == 'CREATE') {
          created += 1;
        }
      }
    }
    return AiChangeCounts(created: created, update: update, needsInput: needs);
  }

  AiChangeSetSummary summary() => AiChangeSetSummary(
        id: id,
        kind: kind,
        title: title,
        status: status,
        counts: counts(),
        createdAt: createdAt,
        appliedAt: appliedAt,
      );
}
