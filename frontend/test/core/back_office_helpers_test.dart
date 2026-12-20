import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/app_number_pad.dart';
import 'package:pos_billing/features/hr/domain/hr_rules.dart';

void main() {
  group('roster helpers', () {
    test('short times drop am/pm and keep minutes', () {
      expect(shortTimeRange('17:00', '01:00'), '5–1');
      expect(shortTimeRange('11:30', '17:00'), '11:30–5');
      expect(shortTimeRange('00:00', '12:00'), '12–12');
    });

    test('roles map to the four roster colours', () {
      expect(roleGroupOf('bartender'), HrRoleGroup.bar);
      expect(roleGroupOf('chef'), HrRoleGroup.kitchen);
      expect(roleGroupOf('manager'), HrRoleGroup.manager);
      expect(roleGroupOf('captain'), HrRoleGroup.floor);
      expect(roleGroupOf('cashier'), HrRoleGroup.floor);
    });

    test('labour percent needs a forecast', () {
      expect(labourPercent('2000.00', '10000.00'), 20);
      expect(labourPercent('2000.00', null), isNull);
      expect(labourPercent('2000.00', '0'), isNull);
    });
  });

  group('number pad', () {
    test('types digits, one decimal point and backspace', () {
      var s = '';
      for (final k in ['1', '2', '.', '5', '.', '0']) {
        s = applyPadKey(s, k);
      }
      expect(s, '12.50');
      expect(applyPadKey(s, kPadBackspace), '12.5');
      expect(applyPadKey('', kPadBackspace), '');
    });
  });
}
