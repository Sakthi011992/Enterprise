import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/ho/data/ho_models.dart';
import 'package:pos_billing/features/ho/data/ho_providers.dart';
import 'package:pos_billing/features/ho/presentation/mo_l10n.dart';
import 'package:pos_billing/features/menu/data/outlet_prices_models.dart';
import 'package:pos_billing/features/outlets/data/outlets_models.dart';

void main() {
  group('outlets models', () {
    test('an outlet parses kind, ownership, legal identity, counts and the agreement', () {
      final o = Outlet.fromJson({
        'id': 'o-pol',
        'name': 'Pollachi',
        'code': 'POL',
        'timezone': 'Asia/Kolkata',
        'isActive': true,
        'kind': 'OUTLET',
        'ownership': 'FRANCHISE',
        'legalName': 'Green Valley Hospitality LLP',
        'gstin': '33AAAAA0000A1Z5',
        'stateCode': '33',
        'invoicePrefix': 'POL',
        'counts': {'users': 6, 'tables': 10, 'devices': 2},
        'franchise': {
          'id': 'f1',
          'franchiseeName': 'Green Valley Hospitality LLP',
          'startDate': '2026-11-01T00:00:00.000Z',
          'royaltyPercent': '6.00',
          'marketingFeePercent': 2,
          'supplyMarkupPercent': '10.00',
          'active': true,
        },
      });
      expect(o.isFranchise, isTrue);
      expect(o.isCentralKitchen, isFalse);
      expect(o.counts.tables, 10);
      expect(o.franchise!.startDate, '2026-11-01');
      expect(o.franchise!.marketingFeePercent, '2');
    });

    test('an old outlet payload still parses with the defaults', () {
      final o = Outlet.fromJson({'id': 'o', 'name': 'Main', 'code': 'MAIN'});
      expect(o.kind, OutletKind.outlet);
      expect(o.ownership, OutletOwnership.companyOwned);
      expect(o.franchise, isNull);
      expect(o.counts.users, 0);
    });

    test('the create body carries the franchise only for a franchise', () {
      const fr = FranchiseAgreement(franchiseeName: 'F', startDate: '2026-11-01', royaltyPercent: '6');
      const company = OutletInput(name: 'A', code: 'A1', invoicePrefix: 'A1', franchise: fr);
      expect(company.toJson().containsKey('franchise'), isFalse);
      const franchise = OutletInput(
        name: 'B',
        code: 'B1',
        invoicePrefix: 'B1',
        ownership: OutletOwnership.franchise,
        kind: OutletKind.centralKitchen,
        franchise: fr,
      );
      final json = franchise.toJson();
      expect(json['ownership'], 'FRANCHISE');
      expect(json['kind'], 'CENTRAL_KITCHEN');
      expect((json['franchise'] as Map)['royaltyPercent'], '6');
      expect(json.containsKey('isActive'), isFalse);
    });

    test('the create result reads the copied counts', () {
      final r = CreateOutletResult.fromJson({
        'outlet': {'id': 'o9', 'name': 'New', 'code': 'NEW'},
        'cloned': {'floor': 27, 'tax': 4},
      });
      expect(r.outlet.id, 'o9');
      expect(r.cloned, {'floor': 27, 'tax': 4});
    });
  });

  group('head office models', () {
    test('a summary parses totals and per-outlet metrics', () {
      final s = HoSummary.fromJson({
        'from': '2026-11-20',
        'to': '2026-11-20',
        'compareFrom': '2026-11-19',
        'compareTo': '2026-11-19',
        'totals': {'netSales': '175500.00', 'orders': 301, 'covers': 590, 'labourPercent': null, 'changePercent': '8.7'},
        'outlets': [
          {
            'outletId': 'o-roof',
            'name': 'Rooftop bar',
            'code': 'ROOF',
            'kind': 'OUTLET',
            'ownership': 'COMPANY_OWNED',
            'netSales': '61500.00',
            'changePercent': null,
          },
        ],
      });
      expect(s.totals.netSales, '175500.00');
      expect(s.totals.labourPercent, isNull);
      expect(s.totals.changePercent, '8.7');
      expect(s.outlets.single.outletId, 'o-roof');
      expect(s.outlets.single.metrics.changePercent, isNull);
      expect(s.outlets.single.metrics.orders, 0);
    });

    test('an approval keeps its outlet and finds the amount', () {
      final a = HoApproval.fromJson({
        'id': 'a1',
        'outletId': 'o-roof',
        'outletName': 'Rooftop bar',
        'type': 'REFUND',
        'status': 'PENDING',
        'reason': 'Cold food',
        'payload': {'amount': '450.00'},
      });
      expect(a.outletName, 'Rooftop bar');
      expect(a.amount, '450.00');
    });

    test('change text uses the board minus and a dash for no comparison', () {
      expect(moChange('8.7'), '+8.7%');
      expect(moChange('-3.9'), '−3.9%');
      expect(moChange('0.0'), '0%');
      expect(moChange(null), '—');
    });

    test('the period presets resolve to business dates', () {
      final now = DateTime(2026, 11, 20, 12); // a Friday
      expect(const HoPeriodSel(HoPreset.today).range(now), ('2026-11-20', '2026-11-20'));
      expect(const HoPeriodSel(HoPreset.yesterday).range(now), ('2026-11-19', '2026-11-19'));
      expect(const HoPeriodSel(HoPreset.week).range(now), ('2026-11-16', '2026-11-20'));
      expect(const HoPeriodSel(HoPreset.month).range(now), ('2026-11-01', '2026-11-20'));
      expect(
        const HoPeriodSel(HoPreset.custom, customFrom: '2026-10-01', customTo: '2026-10-31').range(now),
        ('2026-10-01', '2026-10-31'),
      );
      // A Monday is its own week start.
      expect(const HoPeriodSel(HoPreset.week).range(DateTime(2026, 11, 16)), ('2026-11-16', '2026-11-16'));
    });
  });

  group('outlet prices models', () {
    test('a matrix parses cells by outlet and lists its categories', () {
      final m = OpMatrix.fromJson({
        'outlets': [
          {'id': 'a', 'name': 'A', 'code': 'A'},
        ],
        'rows': [
          {
            'productId': 'p1',
            'name': 'Mojito',
            'categoryId': 'c1',
            'categoryName': 'Cocktails',
            'basePrice': '350.00',
            'cells': [
              {'outletId': 'a', 'price': '385.00', 'listed': true, 'is86': false},
            ],
            'variants': [
              {
                'variantId': 'v1',
                'name': 'Large',
                'basePrice': '450.00',
                'cells': [
                  {'outletId': 'a', 'price': null},
                ],
              },
            ],
          },
          {'productId': 'p2', 'name': 'Wings', 'categoryId': 'c2', 'categoryName': 'Starters', 'basePrice': '320.00'},
        ],
        'combos': [
          {
            'comboId': 'k1',
            'name': 'Happy',
            'basePrice': '599.00',
            'cells': [
              {'outletId': 'a', 'price': null, 'listed': false},
            ],
          },
        ],
      });
      expect(m.rows.first.cell('a')!.price, '385.00');
      expect(m.rows.first.cell('zzz'), isNull);
      expect(m.rows.first.variants.single.cell('a')!.price, isNull);
      expect(m.combos.single.cell('a')!.listed, isFalse);
      expect(m.categories, [('c1', 'Cocktails'), ('c2', 'Starters')]);
    });

    test('a change only sends what was set', () {
      const price = OpChange(outletId: 'a', productId: 'p1', priceSet: true, price: '385.00');
      expect(price.toJson(), {'outletId': 'a', 'productId': 'p1', 'price': '385.00'});
      const clear = OpChange(outletId: 'a', variantId: 'v1', priceSet: true);
      expect(clear.toJson(), {'outletId': 'a', 'variantId': 'v1', 'price': null});
      const listed = OpChange(outletId: 'a', comboId: 'k1', listed: false);
      expect(listed.toJson(), {'outletId': 'a', 'comboId': 'k1', 'listed': false});
      final both = price.copyWith(listed: true);
      expect(both.toJson(), {'outletId': 'a', 'productId': 'p1', 'price': '385.00', 'listed': true});
      expect(price.copyWith(priceSet: true, clearPrice: true).toJson()['price'], isNull);
    });

    test('the bulk body follows the contract', () {
      const percent = OpBulkRequest(
        outletId: 'a',
        categoryIds: ['c1'],
        mode: 'PERCENT',
        percent: '10',
        rounding: 'NEAREST_5',
        dryRun: true,
      );
      expect(percent.toJson(), {
        'outletId': 'a',
        'categoryIds': ['c1'],
        'mode': 'PERCENT',
        'percent': '10',
        'rounding': 'NEAREST_5',
        'dryRun': true,
      });
      const clear = OpBulkRequest(outletId: 'a', productIds: ['p1'], mode: 'CLEAR', dryRun: false);
      expect(clear.toJson(), {'outletId': 'a', 'productIds': ['p1'], 'mode': 'CLEAR', 'dryRun': false});
    });
  });
}
