import '../../pos/data/pos_models.dart';

/// Phase 9 (M-E): outlet model with kind, ownership, legal identity and the
/// franchise agreement (PLAN 2.1 and 2.4). Decimals stay in wire form (String).

enum OutletKind {
  outlet('OUTLET'),
  centralKitchen('CENTRAL_KITCHEN');

  const OutletKind(this.wire);
  final String wire;

  static OutletKind fromWire(Object? v) =>
      v == 'CENTRAL_KITCHEN' ? OutletKind.centralKitchen : OutletKind.outlet;
}

enum OutletOwnership {
  companyOwned('COMPANY_OWNED'),
  franchise('FRANCHISE');

  const OutletOwnership(this.wire);
  final String wire;

  static OutletOwnership fromWire(Object? v) =>
      v == 'FRANCHISE' ? OutletOwnership.franchise : OutletOwnership.companyOwned;
}

/// What "copy setup from" can copy (PLAN 2.4 `CloneSetupPart`), in wizard order.
const cloneSetupParts = <String>[
  'settings',
  'tax',
  'floor',
  'printers',
  'stockLocations',
  'menu',
  'priceRules',
  'hrConfig',
  'stations',
  'shiftTemplates',
];

/// `YYYY-MM-DD` from a date or timestamp string.
String? _dateOnly(Object? v) {
  if (v == null) return null;
  final s = v.toString();
  return s.length >= 10 ? s.substring(0, 10) : s;
}

class FranchiseAgreement {
  const FranchiseAgreement({
    this.id,
    required this.franchiseeName,
    this.contactName,
    this.phone,
    this.email,
    required this.startDate,
    required this.royaltyPercent,
    this.marketingFeePercent = '0',
    this.supplyMarkupPercent = '0',
    this.active = true,
  });

  final String? id;
  final String franchiseeName;
  final String? contactName;
  final String? phone;
  final String? email;

  /// `YYYY-MM-DD`.
  final String startDate;
  final String royaltyPercent;
  final String marketingFeePercent;
  final String supplyMarkupPercent;
  final bool active;

  factory FranchiseAgreement.fromJson(Map<String, dynamic> j) => FranchiseAgreement(
        id: readStringOrNull(j, 'id'),
        franchiseeName: readString(j, 'franchiseeName'),
        contactName: readStringOrNull(j, 'contactName'),
        phone: readStringOrNull(j, 'phone'),
        email: readStringOrNull(j, 'email'),
        startDate: _dateOnly(j['startDate']) ?? '',
        royaltyPercent: readString(j, 'royaltyPercent', '0'),
        marketingFeePercent: readString(j, 'marketingFeePercent', '0'),
        supplyMarkupPercent: readString(j, 'supplyMarkupPercent', '0'),
        active: j['active'] != false,
      );

  Map<String, dynamic> toJson() => {
        'franchiseeName': franchiseeName,
        'contactName': contactName,
        'phone': phone,
        'email': email,
        'startDate': startDate,
        'royaltyPercent': royaltyPercent,
        'marketingFeePercent': marketingFeePercent,
        'supplyMarkupPercent': supplyMarkupPercent,
        'active': active,
      };
}

class OutletCounts {
  const OutletCounts({this.users = 0, this.tables = 0, this.devices = 0});

  final int users;
  final int tables;
  final int devices;

  factory OutletCounts.fromJson(Map<String, dynamic> j) =>
      OutletCounts(users: readInt(j, 'users'), tables: readInt(j, 'tables'), devices: readInt(j, 'devices'));
}

class Outlet {
  const Outlet({
    required this.id,
    required this.name,
    required this.code,
    this.address,
    required this.timezone,
    required this.isActive,
    this.kind = OutletKind.outlet,
    this.ownership = OutletOwnership.companyOwned,
    this.legalName,
    this.gstin,
    this.stateCode,
    this.phone,
    this.invoicePrefix,
    this.franchise,
    this.counts = const OutletCounts(),
  });

  final String id;
  final String name;
  final String code;
  final String? address;
  final String timezone;
  final bool isActive;
  final OutletKind kind;
  final OutletOwnership ownership;
  final String? legalName;
  final String? gstin;
  final String? stateCode;
  final String? phone;
  final String? invoicePrefix;
  final FranchiseAgreement? franchise;
  final OutletCounts counts;

  bool get isFranchise => ownership == OutletOwnership.franchise;
  bool get isCentralKitchen => kind == OutletKind.centralKitchen;

  factory Outlet.fromJson(Map<String, dynamic> json) => Outlet(
        id: json['id'] as String,
        name: json['name'] as String,
        code: (json['code'] as String?) ?? '',
        address: json['address'] as String?,
        timezone: (json['timezone'] as String?) ?? 'Asia/Kolkata',
        isActive: json['isActive'] != false,
        kind: OutletKind.fromWire(json['kind']),
        ownership: OutletOwnership.fromWire(json['ownership']),
        legalName: readStringOrNull(json, 'legalName'),
        gstin: readStringOrNull(json, 'gstin'),
        stateCode: readStringOrNull(json, 'stateCode'),
        phone: readStringOrNull(json, 'phone'),
        invoicePrefix: readStringOrNull(json, 'invoicePrefix'),
        franchise: json['franchise'] is Map ? FranchiseAgreement.fromJson(asMap(json['franchise'])) : null,
        counts: json['counts'] is Map ? OutletCounts.fromJson(asMap(json['counts'])) : const OutletCounts(),
      );
}

/// Fields of `POST /outlets` and `PATCH /outlets/:id`.
class OutletInput {
  const OutletInput({
    required this.name,
    required this.code,
    this.address,
    this.timezone = 'Asia/Kolkata',
    this.kind = OutletKind.outlet,
    this.ownership = OutletOwnership.companyOwned,
    this.legalName,
    this.gstin,
    this.stateCode,
    this.phone,
    required this.invoicePrefix,
    this.franchise,
    this.isActive,
  });

  final String name;
  final String code;
  final String? address;
  final String timezone;
  final OutletKind kind;
  final OutletOwnership ownership;
  final String? legalName;
  final String? gstin;
  final String? stateCode;
  final String? phone;
  final String invoicePrefix;
  final FranchiseAgreement? franchise;

  /// Only sent on update.
  final bool? isActive;

  Map<String, dynamic> toJson() => {
        'name': name,
        'code': code,
        'address': address,
        'timezone': timezone,
        'kind': kind.wire,
        'ownership': ownership.wire,
        'legalName': legalName,
        'gstin': gstin,
        'stateCode': stateCode,
        'phone': phone,
        'invoicePrefix': invoicePrefix,
        if (ownership == OutletOwnership.franchise && franchise != null) 'franchise': franchise!.toJson(),
        if (isActive != null) 'isActive': isActive,
      };
}

/// `cloneFrom` of `POST /outlets`.
class CloneRequest {
  const CloneRequest({required this.outletId, required this.parts});

  final String outletId;
  final List<String> parts;

  Map<String, dynamic> toJson() => {'outletId': outletId, 'parts': parts};
}

/// `{ outlet, cloned: { [part]: number } }`.
class CreateOutletResult {
  const CreateOutletResult({required this.outlet, this.cloned = const {}});

  final Outlet outlet;
  final Map<String, int> cloned;

  factory CreateOutletResult.fromJson(Map<String, dynamic> j) {
    // Tolerate a bare outlet body.
    final outletJson = j['outlet'] is Map ? asMap(j['outlet']) : j;
    final raw = asMap(j['cloned']);
    return CreateOutletResult(
      outlet: Outlet.fromJson(outletJson),
      cloned: {for (final e in raw.entries) e.key: (e.value is num) ? (e.value as num).toInt() : 0},
    );
  }
}
