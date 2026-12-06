import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/franchise/data/franchise_models.dart';
import 'package:pos_billing/features/supply/data/supply_models.dart';
import 'package:pos_billing/features/supply/data/supply_repository.dart';
import 'package:pos_billing/features/supply/domain/supply_rules.dart';

import 'supply_test_helpers.dart';

void main() {
  test('Indent parses the nested M-C shape', () {
    final i = Indent.fromJson({
      'id': 'i1',
      'number': 'IND-0001',
      'status': 'DISPATCHED',
      'fromOutlet': {'id': 'o-roof', 'name': 'Rooftop bar', 'code': 'ROOF'},
      'toOutlet': {'id': 'o-ck', 'name': 'Central kitchen', 'code': 'CK'},
      'toLocation': {'id': 'l1', 'name': 'Kitchen'},
      'fromLocation': {'id': 'l2', 'name': null},
      'neededBy': '2026-11-21',
      'isFranchise': false,
      'lineCount': 1,
      'lines': [
        {
          'id': 'l1',
          'stockItemId': 's1',
          'name': 'Gravy',
          'unit': 'g',
          'qtyRequested': '6000.000',
          'qtyDispatched': '5000.000',
          'qtyShort': null,
          'unitCost': null,
          'onHandFrom': null,
          'onHandTo': '100.000',
        }
      ],
    });
    expect(i.fromOutletId, 'o-roof');
    expect(i.toOutletName, 'Central kitchen');
    expect(i.toLocationId, 'l1');
    expect(i.fromLocationId, 'l2');
    expect(i.lines.single.unitCost, isNull);
    expect(i.lines.single.qtyDispatched, '5000.000');
  });

  test('Indent still reads the flat names', () {
    final i = Indent.fromJson({'id': 'i', 'fromOutletId': 'a', 'fromOutletName': 'A', 'toOutletId': 'b', 'toOutletName': 'B', 'toLocationId': 'c'});
    expect(i.fromOutletId, 'a');
    expect(i.toOutletName, 'B');
  });

  test('ProdBatch reads createdBy.name and unit', () {
    final b = ProdBatch.fromJson({
      'id': 'b1',
      'number': 'PB-0001',
      'recipeId': 'r',
      'outputName': 'Gravy',
      'unit': 'g',
      'multiplier': '2.000',
      'outputQty': '20000.000',
      'totalCost': '3600.00',
      'unitCost': '0.180000',
      'createdBy': {'id': 'u', 'name': 'Asha'},
      'inputs': [],
    });
    expect(b.createdByName, 'Asha');
    expect(b.outputUnit, 'g');
  });

  test('FrAccount parses openItems', () {
    final a = FrAccount.fromJson({
      'rows': [],
      'balance': '4158.00',
      'openItems': [
        {'id': 'i1', 'kind': 'SUPPLY', 'number': 'SUP-0001', 'date': '2026-11-20', 'total': '4158.00', 'paid': '0.00', 'due': '4158.00'}
      ],
    });
    expect(a.openItems.single.number, 'SUP-0001');
    expect(a.openItems.single.due, '4158.00');
  });

  test('receiptProblem', () {
    expect(receiptProblem(dispatched: 10, qtyText: '12', reason: null), ReceiptProblem.overDispatched);
    expect(receiptProblem(dispatched: 10, qtyText: '8', reason: null), ReceiptProblem.reasonRequired);
    expect(receiptProblem(dispatched: 10, qtyText: '8', reason: 'DAMAGED'), isNull);
    expect(receiptProblem(dispatched: 10, qtyText: 'x', reason: null), ReceiptProblem.notANumber);
  });

  test('qtyWire has three decimals', () => expect(qtyWire(6), '6.000'));

  test('HttpSupplyRepository reads {lines} and {data}', () async {
    final a = CaptureAdapter((o) {
      if (o.path.endsWith('/suggest')) {
        return {
          'lines': [
            {'stockItemId': 's1', 'name': 'Gravy', 'unit': 'g', 'onHand': '1000.000', 'par': '8000.000', 'qty': '7000.000'}
          ]
        };
      }
      return {'data': []};
    });
    final repo = HttpSupplyRepository(captureDio(a));
    final s = await repo.suggest(toLocationId: 'l', fromOutletId: 'o');
    expect(s.single.qty, '7000.000');
    expect(a.requests.single.queryParameters['toLocationId'], 'l');
    expect(await repo.indents(direction: 'out'), isEmpty);
    expect(a.requests.last.queryParameters['direction'], 'out');
  });
}
