import '../../../core/auth/api_error.dart';
import '../domain/supply_rules.dart';
import 'outlet_directory.dart';
import 'supply_models.dart';
import 'supply_repository.dart';

/// Outlet ids of the mock (the exit test's outlets).
const mockMainId = 'o-main';
const mockRoofId = 'o-roof';
const mockCkId = 'o-ck';
const mockPolId = 'o-pol';

/// Stock location ids of the mock.
const mockRoofKitchenId = 'loc-roof-kitchen';
const mockCkStoreId = 'loc-ck-store';
const mockPolStoreId = 'loc-pol-store';

/// Stock item ids of the mock.
const mockGravyId = 'si-gravy';
const mockPattyId = 'si-patty';
const mockOnionId = 'si-onion';
const mockTomatoId = 'si-tomato';
const mockMasalaId = 'si-masala';
const mockChickenId = 'si-chicken';
const mockCrumbsId = 'si-crumbs';
const mockSpiceId = 'si-spice';

const _mockOutlets = [
  SupOutlet(id: mockMainId, name: 'Main outlet', code: 'MAIN'),
  SupOutlet(id: mockRoofId, name: 'Rooftop bar', code: 'ROOF'),
  SupOutlet(id: mockCkId, name: 'Central kitchen', code: 'CK', kind: SupOutletKind.centralKitchen),
  SupOutlet(id: mockPolId, name: 'Pollachi', code: 'POL', ownership: SupOwnership.franchise),
];

class _Item {
  _Item(this.id, this.name, this.unit, this.avgCost);

  final String id;
  final String name;
  final String unit;
  num avgCost;
}

/// In-memory Supply backend with the exit test's data: Rooftop's pending
/// indent to the central kitchen, the gravy base and burger patty recipes
/// and CK stock. It enforces the server's rules (quantities, short reasons,
/// stock) so the screens and tests behave as against the real API.
class MockSupplyRepository implements SupplyRepository {
  MockSupplyRepository({this.currentOutletId = mockRoofId, DateTime? now})
      : _now = now ?? DateTime(2026, 11, 20, 12) {
    _seed();
  }

  /// The instance of `--dart-define=SUPPLY_MOCK=true`.
  static final MockSupplyRepository shared = MockSupplyRepository();

  /// The outlet the calls act as. Tests switch it to act as the supplier.
  String currentOutletId;
  final DateTime _now;

  final _items = <String, _Item>{};
  final _stock = <String, Map<String, num>>{}; // location -> item -> on hand
  final _par = <String, Map<String, num>>{}; // location -> item -> par
  final _locations = <String, List<SupLocation>>{};
  final _locationOutlet = <String, String>{};
  final _indents = <Indent>[];
  final _recipes = <ProdRecipe>[];
  final _batches = <ProdBatch>[];
  var _indentSeq = 0;
  var _batchSeq = 0;
  var _recipeSeq = 0;
  var _supplySeq = 0;

  String get _today => supDateWire(_now);
  String get _tomorrow => supDateWire(_now.add(const Duration(days: 1)));

  SupOutlet _outlet(String id) => _mockOutlets.firstWhere((o) => o.id == id);

  void _seed() {
    void item(String id, String name, String unit, num avg) => _items[id] = _Item(id, name, unit, avg);
    item(mockGravyId, 'Gravy base', 'G', 0.18);
    item(mockPattyId, 'Burger patty', 'PC', 30);
    item(mockOnionId, 'Onion', 'G', 0.10);
    item(mockTomatoId, 'Tomato', 'G', 0.15);
    item(mockMasalaId, 'Curry masala', 'G', 0.70);
    item(mockChickenId, 'Minced chicken', 'G', 0.35);
    item(mockCrumbsId, 'Bread crumbs', 'G', 0.20);
    item(mockSpiceId, 'Burger spice mix', 'G', 0.50);

    void location(String id, String outletId, String name) {
      _locations.putIfAbsent(outletId, () => []).add(SupLocation(id: id, name: name));
      _locationOutlet[id] = outletId;
      _stock[id] = {};
      _par[id] = {};
    }

    location(mockRoofKitchenId, mockRoofId, 'Rooftop kitchen');
    location(mockCkStoreId, mockCkId, 'CK store');
    location(mockPolStoreId, mockPolId, 'Pollachi store');
    location('loc-main-store', mockMainId, 'Main store');

    _stock[mockCkStoreId] = {
      mockGravyId: 4000,
      mockPattyId: 100,
      mockOnionId: 50000,
      mockTomatoId: 40000,
      mockMasalaId: 10000,
      mockChickenId: 20000,
      mockCrumbsId: 5000,
      mockSpiceId: 2000,
    };
    _stock[mockRoofKitchenId] = {mockGravyId: 0, mockPattyId: 0};
    _stock[mockPolStoreId] = {mockGravyId: 0};
    _par[mockRoofKitchenId] = {mockGravyId: 6000, mockPattyId: 40};
    _par[mockPolStoreId] = {mockGravyId: 20000};

    _recipes.addAll([
      ProdRecipe(
        id: 'rec-gravy',
        outputStockItemId: mockGravyId,
        outputName: 'Gravy base',
        outputUnit: 'G',
        outputQty: '10000.000',
        lines: [
          RecipeLine(stockItemId: mockOnionId, name: 'Onion', unit: 'G', qty: '5000.000'),
          RecipeLine(stockItemId: mockTomatoId, name: 'Tomato', unit: 'G', qty: '4000.000'),
          RecipeLine(stockItemId: mockMasalaId, name: 'Curry masala', unit: 'G', qty: '1000.000'),
        ],
      ),
      ProdRecipe(
        id: 'rec-patty',
        outputStockItemId: mockPattyId,
        outputName: 'Burger patty',
        outputUnit: 'PC',
        outputQty: '40.000',
        lines: [
          RecipeLine(stockItemId: mockChickenId, name: 'Minced chicken', unit: 'G', qty: '3000.000'),
          RecipeLine(stockItemId: mockCrumbsId, name: 'Bread crumbs', unit: 'G', qty: '500.000'),
          RecipeLine(stockItemId: mockSpiceId, name: 'Burger spice mix', unit: 'G', qty: '100.000'),
        ],
      ),
    ]);
    _recipeSeq = 2;

    // Rooftop has already asked for gravy base and patties.
    final id = _nextIndentId();
    _indents.add(Indent(
      id: id.$1,
      number: id.$2,
      status: IndentStatus.submitted,
      fromOutletId: mockCkId,
      fromOutletName: 'Central kitchen',
      toOutletId: mockRoofId,
      toOutletName: 'Rooftop bar',
      toLocationId: mockRoofKitchenId,
      neededBy: _tomorrow,
      lines: [
        IndentLine(id: '${id.$1}-l1', stockItemId: mockGravyId, name: 'Gravy base', unit: 'G', qtyRequested: '6000.000'),
        IndentLine(id: '${id.$1}-l2', stockItemId: mockPattyId, name: 'Burger patty', unit: 'PC', qtyRequested: '40.000'),
      ],
      lineCount: 2,
    ));
  }

  (String, String) _nextIndentId() {
    _indentSeq += 1;
    return ('ind-$_indentSeq', 'IND-${_indentSeq.toString().padLeft(4, '0')}');
  }

  // --- test helpers ---------------------------------------------------------

  /// On hand of [itemId] at [locationId].
  num onHandAt(String locationId, String itemId) => _stock[locationId]?[itemId] ?? 0;

  /// The stored indent, for assertions.
  Indent indentById(String id) => _indents.firstWhere((i) => i.id == id);

  List<Indent> get allIndents => List.unmodifiable(_indents);

  List<ProdBatch> get allBatches => List.unmodifiable(_batches);

  // --- helpers --------------------------------------------------------------

  ApiError _err(String code, String message, {int status = 400, Map<String, dynamic>? details}) =>
      ApiError(status: status, code: code, message: message, details: details);

  Indent _find(String id) {
    for (final i in _indents) {
      if (i.id == id) return i;
    }
    throw _err('NOT_FOUND', 'Indent not found.', status: 404);
  }

  void _replace(Indent indent) {
    final idx = _indents.indexWhere((i) => i.id == indent.id);
    _indents[idx] = indent;
  }

  Indent _summary(Indent i) => i.copyWith(lines: const []).withCount(i.lines.length);

  List<IndentLine> _linesFrom(String indentId, List<IndentLineInput> input) {
    var n = 0;
    return [
      for (final l in input)
        IndentLine(
          id: '$indentId-l${++n}',
          stockItemId: l.stockItemId,
          name: _items[l.stockItemId]?.name ?? l.stockItemId,
          unit: _items[l.stockItemId]?.unit ?? 'PC',
          qtyRequested: l.qty,
        ),
    ];
  }

  Indent _detail(Indent i) {
    // On hand at the supplier's and requester's locations, as the detail sends them.
    final fromLoc = i.fromLocationId ?? _locations[i.fromOutletId]?.first.id;
    return i.copyWith(lines: [
      for (final l in i.lines)
        IndentLine(
          id: l.id,
          stockItemId: l.stockItemId,
          name: l.name,
          unit: l.unit,
          qtyRequested: l.qtyRequested,
          qtyApproved: l.qtyApproved,
          qtyDispatched: l.qtyDispatched,
          qtyReceived: l.qtyReceived,
          unitCost: l.unitCost,
          unitPrice: l.unitPrice,
          gstPercent: l.gstPercent,
          shortReason: l.shortReason,
          note: l.note,
          onHandFrom: qtyWire(onHandAt(fromLoc ?? '', l.stockItemId)),
          onHandTo: qtyWire(onHandAt(i.toLocationId, l.stockItemId)),
        ),
    ]);
  }

  // --- indents --------------------------------------------------------------

  @override
  Future<List<Indent>> indents({required String direction, String? status, String? from, String? to}) async {
    final out = direction == 'out';
    return [
      for (final i in _indents.reversed)
        if ((out ? i.toOutletId : i.fromOutletId) == currentOutletId &&
            (status == null || status.isEmpty || i.status == status))
          _summary(i),
    ];
  }

  @override
  Future<Indent> indent(String id) async => _detail(_find(id));

  @override
  Future<List<SuggestLine>> suggest({required String toLocationId, required String fromOutletId}) async {
    final par = _par[toLocationId] ?? const <String, num>{};
    final supplierHas = <String>{
      for (final loc in _locations[fromOutletId] ?? const <SupLocation>[]) ...?_stock[loc.id]?.keys,
    };
    final lines = <SuggestLine>[];
    par.forEach((itemId, p) {
      final onHand = onHandAt(toLocationId, itemId);
      final gap = p <= 0 ? 0 : (p - onHand).clamp(0, double.infinity);
      if (gap > 0 && supplierHas.contains(itemId)) {
        final item = _items[itemId]!;
        lines.add(SuggestLine(
          stockItemId: itemId,
          name: item.name,
          unit: item.unit,
          onHand: qtyWire(onHand),
          par: qtyWire(p),
          qty: qtyWire(gap),
        ));
      }
    });
    return lines;
  }

  void _checkInput(IndentInput input) {
    final from = _mockOutlets.where((o) => o.id == input.fromOutletId);
    if (from.isEmpty || input.fromOutletId == currentOutletId || from.first.isFranchise) {
      throw _err('SUPPLIER_INVALID', 'That outlet cannot supply you.');
    }
    if (_locationOutlet[input.toLocationId] != currentOutletId) {
      throw _err('LOCATION_INVALID', 'That location does not belong to this outlet.');
    }
    if (input.lines.isEmpty) throw _err('LINES_REQUIRED', 'Add at least one line.');
  }

  @override
  Future<Indent> createIndent(IndentInput input) async {
    _checkInput(input);
    final id = _nextIndentId();
    final me = _outlet(currentOutletId);
    final from = _outlet(input.fromOutletId);
    final indent = Indent(
      id: id.$1,
      number: id.$2,
      status: IndentStatus.draft,
      fromOutletId: from.id,
      fromOutletName: from.name,
      toOutletId: me.id,
      toOutletName: me.name,
      toLocationId: input.toLocationId,
      neededBy: input.neededBy,
      note: input.note,
      lines: _linesFrom(id.$1, input.lines),
    );
    _indents.add(indent.copyWith());
    return _detail(indent);
  }

  @override
  Future<Indent> updateIndent(String id, IndentInput input) async {
    final cur = _find(id);
    if (cur.status != IndentStatus.draft) throw _err('INVALID_STATUS', 'Only a draft can be changed.', status: 409);
    _checkInput(input);
    final from = _outlet(input.fromOutletId);
    final next = cur.copyWith(
      fromOutletId: from.id,
      fromOutletName: from.name,
      toLocationId: input.toLocationId,
      neededBy: input.neededBy,
      note: input.note,
      lines: _linesFrom(id, input.lines),
    );
    _replace(next);
    return _detail(next);
  }

  @override
  Future<Indent> submit(String id) async {
    final cur = _find(id);
    if (cur.status != IndentStatus.draft) throw _err('INVALID_STATUS', 'Only a draft can be submitted.', status: 409);
    final next = Indent(
      id: cur.id,
      number: cur.number,
      status: IndentStatus.submitted,
      fromOutletId: cur.fromOutletId,
      fromOutletName: cur.fromOutletName,
      toOutletId: cur.toOutletId,
      toOutletName: cur.toOutletName,
      toLocationId: cur.toLocationId,
      neededBy: cur.neededBy,
      note: cur.note,
      isFranchise: _outlet(cur.toOutletId).isFranchise,
      lineCount: cur.lines.length,
      lines: cur.lines,
    );
    _replace(next);
    return _detail(next);
  }

  @override
  Future<Indent> cancel(String id) async {
    final cur = _find(id);
    if (![IndentStatus.draft, IndentStatus.submitted, IndentStatus.accepted].contains(cur.status)) {
      throw _err('INVALID_STATUS', 'This request can no longer be cancelled.', status: 409);
    }
    final next = cur.copyWith(status: IndentStatus.cancelled);
    _replace(next);
    return _detail(next);
  }

  @override
  Future<Indent> accept(String id, List<({String lineId, String qtyApproved})> lines) async {
    final cur = _find(id);
    if (cur.status != IndentStatus.submitted) throw _err('INVALID_STATUS', 'Only a submitted request can be accepted.', status: 409);
    final approved = {for (final l in lines) l.lineId: l.qtyApproved};
    final next = cur.copyWith(status: IndentStatus.accepted, lines: [
      for (final l in cur.lines)
        () {
          final q = num.tryParse(approved[l.id] ?? l.qtyRequested) ?? 0;
          if (q > l.requestedNum) throw _err('QTY_OVER_REQUESTED', 'Cannot approve more than requested.');
          return l.copyWith(qtyApproved: qtyWire(q));
        }(),
    ]);
    _replace(next);
    return _detail(next);
  }

  @override
  Future<Indent> reject(String id, String reason) async {
    final cur = _find(id);
    if (cur.status != IndentStatus.submitted) throw _err('INVALID_STATUS', 'Only a submitted request can be rejected.', status: 409);
    if (reason.trim().isEmpty) throw _err('REASON_REQUIRED', 'Enter a reason.');
    final next = cur.copyWith(status: IndentStatus.rejected, rejectReason: reason.trim());
    _replace(next);
    return _detail(next);
  }

  @override
  Future<Indent> dispatch(
    String id, {
    required String fromLocationId,
    required List<({String lineId, String qty})> lines,
    String? note,
  }) async {
    final cur = _find(id);
    if (cur.status != IndentStatus.accepted) throw _err('INVALID_STATUS', 'Accept the request first.', status: 409);
    if (_locationOutlet[fromLocationId] != cur.fromOutletId) {
      throw _err('LOCATION_INVALID', 'That location does not belong to the supplier.');
    }
    final qty = {for (final l in lines) l.lineId: num.tryParse(l.qty) ?? 0};
    final franchise = cur.isFranchise;
    final out = <IndentLine>[];
    for (final l in cur.lines) {
      final q = qty[l.id] ?? 0;
      if (q > l.approvedNum) throw _err('QTY_OVER_APPROVED', 'Cannot send more than approved.');
      if (q > onHandAt(fromLocationId, l.stockItemId)) {
        throw _err('INSUFFICIENT_STOCK', 'Not enough ${l.name} in stock.', status: 409);
      }
      final cost = _items[l.stockItemId]?.avgCost ?? 0;
      out.add(l.copyWith(
        qtyDispatched: qtyWire(q),
        unitCost: cost.toStringAsFixed(6),
        unitPrice: franchise ? (cost * 1.10).toStringAsFixed(6) : cost.toStringAsFixed(6),
        gstPercent: franchise ? '5.00' : null,
      ));
    }
    for (final l in out) {
      _stock[fromLocationId]![l.stockItemId] = onHandAt(fromLocationId, l.stockItemId) - l.dispatchedNum;
    }
    final next = cur.copyWith(status: IndentStatus.dispatched, fromLocationId: fromLocationId, lines: out);
    _replace(next);
    return _detail(next);
  }

  @override
  Future<Indent> receive(String id, List<ReceiveLineInput> lines) async {
    final cur = _find(id);
    if (cur.status != IndentStatus.dispatched) throw _err('INVALID_STATUS', 'Nothing to receive yet.', status: 409);
    final input = {for (final l in lines) l.lineId: l};
    final out = <IndentLine>[];
    for (final l in cur.lines) {
      final r = input[l.id];
      final q = num.tryParse(r?.qtyReceived ?? l.qtyDispatched ?? '0') ?? 0;
      if (q > l.dispatchedNum) throw _err('RECEIVE_MORE_THAN_DISPATCHED', 'Cannot receive more than was sent.');
      if (q < l.dispatchedNum && (r?.shortReason == null || r!.shortReason!.isEmpty)) {
        throw _err('SHORT_REASON_REQUIRED', 'Give a reason for the short line.');
      }
      out.add(l.copyWith(qtyReceived: qtyWire(q), shortReason: r?.shortReason, note: r?.note));
    }
    for (final l in out) {
      _stock[cur.toLocationId]![l.stockItemId] = onHandAt(cur.toLocationId, l.stockItemId) + l.receivedNum;
    }
    var next = cur.copyWith(status: IndentStatus.received, lines: out);
    if (cur.isFranchise) {
      var subtotal = 0.0;
      var gst = 0.0;
      for (final l in out) {
        final line = round2(l.receivedNum * (num.tryParse(l.unitPrice ?? '0') ?? 0));
        subtotal += line;
        gst += round2(line * (num.tryParse(l.gstPercent ?? '0') ?? 0) / 100);
      }
      _supplySeq += 1;
      final half = round2(gst / 2);
      next = next.copyWith(
        supplyInvoiceNo: 'SUP-${_supplySeq.toString().padLeft(4, '0')}',
        subtotal: subtotal.toStringAsFixed(2),
        cgst: half.toStringAsFixed(2),
        sgst: (round2(gst) - half).toStringAsFixed(2),
        igst: '0.00',
        total: (subtotal + round2(gst)).toStringAsFixed(2),
      );
    }
    _replace(next);
    return _detail(next);
  }

  @override
  Future<SupplyBoard> board({String? date}) async {
    final open = [
      for (final i in _indents)
        if (i.fromOutletId == currentOutletId &&
            (i.status == IndentStatus.submitted || i.status == IndentStatus.accepted) &&
            (date == null || i.neededBy.compareTo(date) <= 0))
          i,
    ]..sort((a, b) => a.neededBy.compareTo(b.neededBy));
    final totals = <String, num>{};
    final counts = <String, int>{};
    for (final i in open) {
      for (final l in i.lines) {
        final q = i.status == IndentStatus.accepted ? l.approvedNum : l.requestedNum;
        totals[l.stockItemId] = (totals[l.stockItemId] ?? 0) + q;
        counts[l.stockItemId] = (counts[l.stockItemId] ?? 0) + 1;
      }
    }
    num onHandAll(String itemId) {
      var sum = 0.0;
      for (final loc in _locations[currentOutletId] ?? const <SupLocation>[]) {
        sum += onHandAt(loc.id, itemId);
      }
      return sum;
    }

    return SupplyBoard(
      indents: [for (final i in open) _summary(i)],
      pickList: [
        for (final e in totals.entries)
          PickLine(
            stockItemId: e.key,
            name: _items[e.key]?.name ?? e.key,
            unit: _items[e.key]?.unit ?? 'PC',
            qty: qtyWire(e.value),
            onHand: qtyWire(onHandAll(e.key)),
            indents: counts[e.key] ?? 0,
          ),
      ],
    );
  }

  // --- production -----------------------------------------------------------

  @override
  Future<List<ProdRecipe>> recipes() async => [for (final r in _recipes) if (r.active) r];

  ProdRecipe _recipeFrom(String id, RecipeInput input, {bool active = true}) {
    final out = _items[input.outputStockItemId];
    return ProdRecipe(
      id: id,
      outputStockItemId: input.outputStockItemId,
      outputName: out?.name ?? input.outputStockItemId,
      outputUnit: out?.unit ?? 'PC',
      outputQty: input.outputQty,
      note: input.note,
      active: active,
      lines: [
        for (final l in input.lines)
          RecipeLine(
            stockItemId: l.stockItemId,
            name: _items[l.stockItemId]?.name ?? l.stockItemId,
            unit: _items[l.stockItemId]?.unit ?? 'PC',
            qty: l.qty,
          ),
      ],
    );
  }

  @override
  Future<ProdRecipe> createRecipe(RecipeInput input) async {
    if (_recipes.any((r) => r.active && r.outputStockItemId == input.outputStockItemId)) {
      throw _err('RECIPE_EXISTS', 'This item already has a recipe.', status: 409);
    }
    _recipeSeq += 1;
    final r = _recipeFrom('rec-$_recipeSeq', input);
    _recipes.add(r);
    return r;
  }

  @override
  Future<ProdRecipe> updateRecipe(String id, RecipeInput input) async {
    final idx = _recipes.indexWhere((r) => r.id == id);
    if (idx < 0) throw _err('NOT_FOUND', 'Recipe not found.', status: 404);
    final r = _recipeFrom(id, input);
    _recipes[idx] = r;
    return r;
  }

  @override
  Future<void> deleteRecipe(String id) async {
    final idx = _recipes.indexWhere((r) => r.id == id);
    if (idx < 0) throw _err('NOT_FOUND', 'Recipe not found.', status: 404);
    final r = _recipes[idx];
    _recipes[idx] = ProdRecipe(
      id: r.id,
      outputStockItemId: r.outputStockItemId,
      outputName: r.outputName,
      outputUnit: r.outputUnit,
      outputQty: r.outputQty,
      note: r.note,
      active: false,
      lines: r.lines,
    );
  }

  @override
  Future<List<ProdBatch>> production({String? from, String? to}) async => [for (final b in _batches.reversed) b];

  @override
  Future<ProdBatch> recordBatch(BatchRequest request) async {
    final recipe = _recipes.firstWhere(
      (r) => r.id == request.recipeId && r.active,
      orElse: () => throw _err('NOT_FOUND', 'Recipe not found.', status: 404),
    );
    if (_locationOutlet[request.locationId] != currentOutletId) {
      throw _err('LOCATION_INVALID', 'That location does not belong to this outlet.');
    }
    final multiplier = num.tryParse(request.multiplier) ?? 0;
    if (multiplier <= 0) throw _err('MULTIPLIER_INVALID', 'Enter how many batches.');
    final actual = {for (final i in request.inputs ?? const <IndentLineInput>[]) i.stockItemId: num.tryParse(i.qty) ?? 0};
    final inputs = <BatchInput>[];
    var total = 0.0;
    for (final l in recipe.lines) {
      final qty = actual[l.stockItemId] ?? l.qtyNum * multiplier;
      if (qty > onHandAt(request.locationId, l.stockItemId)) {
        throw _err('INSUFFICIENT_STOCK', 'Not enough ${l.name} in stock.', status: 409);
      }
      final cost = _items[l.stockItemId]?.avgCost ?? 0;
      total += qty * cost;
      inputs.add(BatchInput(
        stockItemId: l.stockItemId,
        name: l.name,
        qty: qtyWire(qty),
        unitCost: cost.toStringAsFixed(6),
        cost: round2(qty * cost).toStringAsFixed(2),
      ));
    }
    for (final i in inputs) {
      _stock[request.locationId]![i.stockItemId] = onHandAt(request.locationId, i.stockItemId) - num.parse(i.qty);
    }
    final output = recipe.outputQtyNum * multiplier;
    final rounded = round2(total);
    final unit = output <= 0 ? 0 : rounded / output;
    _stock[request.locationId]![recipe.outputStockItemId] = onHandAt(request.locationId, recipe.outputStockItemId) + output;
    _items[recipe.outputStockItemId]?.avgCost = unit;
    _batchSeq += 1;
    final batch = ProdBatch(
      id: 'pb-$_batchSeq',
      number: 'PB-${_batchSeq.toString().padLeft(4, '0')}',
      recipeId: recipe.id,
      outputName: recipe.outputName,
      outputUnit: recipe.outputUnit,
      multiplier: request.multiplier,
      outputQty: qtyWire(output),
      totalCost: rounded.toStringAsFixed(2),
      unitCost: unit.toStringAsFixed(6),
      note: request.note,
      createdAt: _now.toIso8601String(),
      createdByName: 'Tester',
      inputs: inputs,
    );
    _batches.add(batch);
    return batch;
  }

  // --- stock lookups --------------------------------------------------------

  @override
  Future<List<SupLocation>> locations() async => List.of(_locations[currentOutletId] ?? const []);

  @override
  Future<List<SupStockItem>> stockItems({String? locationId}) async {
    final locIds = locationId != null
        ? [locationId]
        : [for (final l in _locations[currentOutletId] ?? const <SupLocation>[]) l.id];
    return [
      for (final item in _items.values)
        SupStockItem(
          id: item.id,
          name: item.name,
          unit: item.unit,
          onHand: qtyWire(locIds.fold<num>(0, (a, l) => a + onHandAt(l, item.id))),
          parLevel: qtyWire(locationId == null ? 0 : (_par[locationId]?[item.id] ?? 0)),
          avgCost: item.avgCost.toStringAsFixed(6),
        ),
    ];
  }
}

extension on Indent {
  Indent withCount(int n) => Indent(
        id: id,
        number: number,
        status: status,
        fromOutletId: fromOutletId,
        fromOutletName: fromOutletName,
        toOutletId: toOutletId,
        toOutletName: toOutletName,
        toLocationId: toLocationId,
        fromLocationId: fromLocationId,
        neededBy: neededBy,
        note: note,
        rejectReason: rejectReason,
        isFranchise: isFranchise,
        lineCount: n,
        supplyInvoiceNo: supplyInvoiceNo,
        subtotal: subtotal,
        cgst: cgst,
        sgst: sgst,
        igst: igst,
        total: total,
        createdAt: createdAt,
      );
}

/// The mock outlet list for the pickers.
class MockOutletDirectory implements OutletDirectory {
  MockOutletDirectory({String Function()? currentOutletId})
      : _current = currentOutletId ?? (() => MockSupplyRepository.shared.currentOutletId);

  final String Function() _current;

  @override
  Future<List<SupOutlet>> outlets() async => List.of(_mockOutlets);

  @override
  Future<List<SupOutlet>> suppliers() async => [
        for (final o in _mockOutlets)
          if (!o.isFranchise && o.id != _current()) o,
      ]..sort((a, b) => (b.isCentralKitchen ? 1 : 0) - (a.isCentralKitchen ? 1 : 0));

  @override
  Future<List<SupOutlet>> franchiseOutlets() async => [for (final o in _mockOutlets) if (o.isFranchise) o];
}
