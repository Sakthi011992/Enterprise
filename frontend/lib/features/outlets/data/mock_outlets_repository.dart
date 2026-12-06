import '../../../core/auth/api_error.dart';
import 'outlets_models.dart';
import 'outlets_repository.dart';

ApiError _err(int status, String code, String message) => ApiError(status: status, code: code, message: message);

/// In-memory outlets: Main outlet, Rooftop bar, Central kitchen and Pollachi
/// (a franchise), as in the Phase 9 seed. Enforces the server's validation
/// (GSTIN, invoice prefix, franchise terms) so the screens can be exercised
/// without a backend.
class MockOutletsRepository implements OutletsRepository {
  MockOutletsRepository({List<Outlet>? outlets}) : _outlets = [...(outlets ?? _seed())];

  final List<Outlet> _outlets;
  int _seq = 100;

  /// What the tests check: the last create call.
  OutletInput? lastCreateInput;
  CloneRequest? lastCloneFrom;
  FranchiseAgreement? lastFranchise;

  /// Counts the mock reports per cloned part.
  static const clonedCounts = <String, int>{
    'settings': 1,
    'tax': 4,
    'floor': 27,
    'printers': 3,
    'stockLocations': 3,
    'menu': 120,
    'priceRules': 2,
    'hrConfig': 1,
    'stations': 4,
    'shiftTemplates': 5,
  };

  static List<Outlet> _seed() => const [
        Outlet(
          id: 'o-main',
          name: 'Main outlet',
          code: 'MAIN',
          address: '12 Race Course Road, Coimbatore',
          timezone: 'Asia/Kolkata',
          isActive: true,
          invoicePrefix: 'INV',
          counts: OutletCounts(users: 14, tables: 22, devices: 5),
        ),
        Outlet(
          id: 'o-roof',
          name: 'Rooftop bar',
          code: 'ROOF',
          timezone: 'Asia/Kolkata',
          isActive: true,
          invoicePrefix: 'RTB',
          counts: OutletCounts(users: 8, tables: 12, devices: 3),
        ),
        Outlet(
          id: 'o-ck',
          name: 'Central kitchen Peelamedu',
          code: 'CK',
          timezone: 'Asia/Kolkata',
          isActive: true,
          kind: OutletKind.centralKitchen,
          invoicePrefix: 'CKT',
          counts: OutletCounts(users: 4, tables: 0, devices: 1),
        ),
        Outlet(
          id: 'o-pol',
          name: 'Pollachi',
          code: 'POL',
          timezone: 'Asia/Kolkata',
          isActive: true,
          ownership: OutletOwnership.franchise,
          legalName: 'Green Valley Hospitality LLP',
          gstin: '33AAAAA0000A1Z5',
          stateCode: '33',
          invoicePrefix: 'POL',
          franchise: FranchiseAgreement(
            franchiseeName: 'Green Valley Hospitality LLP',
            startDate: '2026-11-01',
            royaltyPercent: '6.00',
            marketingFeePercent: '2.00',
            supplyMarkupPercent: '10.00',
          ),
          counts: OutletCounts(users: 6, tables: 10, devices: 2),
        ),
      ];

  static final _gstin = RegExp(r'^[0-9]{2}[A-Z0-9]{13}$');
  static final _prefix = RegExp(r'^[A-Z0-9]{1,8}$');

  void _validate(OutletInput input, {String? exceptId, bool requireFranchise = true}) {
    final gstin = input.gstin;
    if (gstin != null && gstin.isNotEmpty && !_gstin.hasMatch(gstin)) {
      throw _err(400, 'GSTIN_INVALID', 'GSTIN is not valid');
    }
    if (!_prefix.hasMatch(input.invoicePrefix)) {
      throw _err(400, 'VALIDATION_ERROR', 'Invoice prefix is not valid');
    }
    if (_outlets.any((o) => o.id != exceptId && o.invoicePrefix == input.invoicePrefix)) {
      throw _err(409, 'INVOICE_PREFIX_TAKEN', 'Another outlet uses this invoice prefix');
    }
    if (requireFranchise && input.ownership == OutletOwnership.franchise && input.franchise == null) {
      throw _err(400, 'FRANCHISE_TERMS_REQUIRED', 'Franchise terms are required');
    }
  }

  Outlet _build(
    String id,
    OutletInput input, {
    OutletCounts counts = const OutletCounts(),
    bool active = true,
    FranchiseAgreement? franchise,
  }) {
    String? blank(String? v) => (v == null || v.isEmpty) ? null : v;
    final gstin = blank(input.gstin);
    return Outlet(
      id: id,
      name: input.name,
      code: input.code,
      address: blank(input.address),
      timezone: input.timezone,
      isActive: input.isActive ?? active,
      kind: input.kind,
      ownership: input.ownership,
      legalName: blank(input.legalName),
      gstin: gstin,
      stateCode: blank(input.stateCode) ?? (gstin == null ? null : gstin.substring(0, 2)),
      phone: blank(input.phone),
      invoicePrefix: input.invoicePrefix,
      franchise: input.ownership == OutletOwnership.franchise ? (input.franchise ?? franchise) : null,
      counts: counts,
    );
  }

  @override
  Future<List<Outlet>> list() async => List.unmodifiable(_outlets);

  @override
  Future<CreateOutletResult> create(OutletInput input, {CloneRequest? cloneFrom}) async {
    _validate(input);
    lastCreateInput = input;
    lastCloneFrom = cloneFrom;
    final outlet = _build('o-${_seq++}', input);
    _outlets.add(outlet);
    final cloned = <String, int>{
      if (cloneFrom != null)
        for (final p in cloneFrom.parts) p: clonedCounts[p] ?? 0,
      if (cloneFrom != null && cloneFrom.parts.contains('floor')) 'areas': 3,
    };
    return CreateOutletResult(outlet: outlet, cloned: cloned);
  }

  @override
  Future<Outlet> update(String id, OutletInput input) async {
    final i = _outlets.indexWhere((o) => o.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Outlet not found');
    final old = _outlets[i];
    if (old.ownership != input.ownership && old.counts.users > 0 && old.id == 'o-main') {
      throw _err(409, 'OWNERSHIP_LOCKED', 'Ownership cannot change once the outlet has journal entries');
    }
    // The franchise terms have their own call, so an update keeps the existing agreement.
    _validate(input, exceptId: id, requireFranchise: false);
    final next = _build(id, input, counts: old.counts, active: old.isActive, franchise: old.franchise);
    _outlets[i] = next;
    return next;
  }

  @override
  Future<FranchiseAgreement> saveFranchise(String outletId, FranchiseAgreement agreement) async {
    final i = _outlets.indexWhere((o) => o.id == outletId);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Outlet not found');
    final o = _outlets[i];
    if (!o.isFranchise) throw _err(400, 'FRANCHISE_TERMS_REQUIRED', 'Outlet is not a franchise');
    lastFranchise = agreement;
    _outlets[i] = Outlet(
      id: o.id,
      name: o.name,
      code: o.code,
      address: o.address,
      timezone: o.timezone,
      isActive: o.isActive,
      kind: o.kind,
      ownership: o.ownership,
      legalName: o.legalName,
      gstin: o.gstin,
      stateCode: o.stateCode,
      phone: o.phone,
      invoicePrefix: o.invoicePrefix,
      franchise: agreement,
      counts: o.counts,
    );
    return agreement;
  }
}
