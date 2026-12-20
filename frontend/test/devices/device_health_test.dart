import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/devices/data/devices_repository.dart';
import 'package:pos_billing/features/devices/presentation/devices_screen.dart';

Device _device({DateTime? seen, bool active = true}) => Device(
      id: 'd1',
      outletId: 'o1',
      name: 'Bar till',
      type: 'POS_TABLET',
      lastSeenAt: seen,
      isActive: active,
    );

void main() {
  final now = DateTime(2026, 12, 20, 12);

  test('online within five minutes, offline after', () {
    expect(deviceHealth(_device(seen: now.subtract(const Duration(minutes: 2))), now), DeviceHealth.online);
    expect(deviceHealth(_device(seen: now.subtract(const Duration(minutes: 6))), now), DeviceHealth.offline);
  });

  test('never seen and deactivated', () {
    expect(deviceHealth(_device(), now), DeviceHealth.never);
    expect(deviceHealth(_device(seen: now, active: false), now), DeviceHealth.deactivated);
  });

  test('last seen reads in plain words', () {
    expect(deviceLastSeen(null, now), 'Never');
    expect(deviceLastSeen(now.subtract(const Duration(seconds: 20)), now), 'now');
    expect(deviceLastSeen(now.subtract(const Duration(minutes: 14)), now), '14 min ago');
    expect(deviceLastSeen(now.subtract(const Duration(hours: 3)), now), '3 h ago');
    expect(deviceLastSeen(DateTime(2026, 12, 12, 9), now), '12 Dec');
  });
}
