import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/reservations/data/public_booking_repository.dart';
import 'package:pos_billing/features/reservations/data/reservation_models.dart';
import 'package:pos_billing/features/reservations/presentation/reservation_l10n.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

void main() {
  test('Reservation.fromJson reads the ReservationView of PLAN 2.5', () {
    final r = Reservation.fromJson({
      'id': 'r1',
      'guestName': 'Arjun N',
      'phoneMasked': '98•••••30',
      'partySize': 6,
      'startAt': '2026-11-28T16:00:00.000Z',
      'endAt': '2026-11-28T18:00:00.000Z',
      'area': {'id': 'a1', 'name': 'Rooftop'},
      'tables': [
        {'id': 't9', 'name': 'R9', 'seats': 6}
      ],
      'occasion': null,
      'status': 'CONFIRMED',
      'source': 'HOST',
      'deposit': {'status': 'PAID', 'amount': '1500.00', 'method': 'UPI', 'required': '1500.00'},
      'customer': {'id': 'c1', 'name': 'Arjun N', 'tier': 'MEMBER'},
      'whatsappConsent': true,
      'lastReply': null,
      'lastMessage': {'kind': 'RES_CONFIRMED', 'status': 'DELIVERED'},
      'holdOver': false,
    });
    expect(r.guestName, 'Arjun N');
    expect(r.startAt.isUtc, isFalse);
    expect(r.startAt.toUtc(), DateTime.utc(2026, 11, 28, 16));
    expect(r.area?.name, 'Rooftop');
    expect(r.tables.single.name, 'R9');
    expect(r.deposit.isPaid, isTrue);
    expect(r.deposit.amount, '1500.00');
    expect(r.customer?.tier, 'MEMBER');
    expect(r.lastMessage?.kind, 'RES_CONFIRMED');
    expect(r.needsTables, isFalse);
    expect(r.hasPhone, isTrue);
  });

  test('a booking without tables needs tables; missing keys do not throw', () {
    final r = Reservation.fromJson({'id': 'r2', 'guestName': 'Group', 'partySize': 8, 'status': 'UNCONFIRMED'});
    expect(r.needsTables, isTrue);
    expect(r.deposit.status, DepositStatuses.none);
    expect(r.isUnconfirmed, isTrue);
  });

  test('Availability.fromJson reads slots, suggested tables and the deposit', () {
    final a = Availability.fromJson({
      'slots': [
        {
          'start': '2026-11-28T14:30:00.000Z',
          'available': true,
          'suggestedTables': [
            {'id': 't9', 'name': 'R9', 'seats': 6}
          ],
        },
        {'start': '2026-11-28T15:00:00.000Z', 'available': false, 'suggestedTables': []},
      ],
      'depositRequired': 1500,
    });
    expect(a.slots.length, 2);
    expect(a.slots.first.suggestedTables.single.id, 't9');
    expect(a.slots.last.available, isFalse);
    expect(a.depositRequired, '1500.00');
    expect(a.needsDeposit, isTrue);
    expect(const Availability().needsDeposit, isFalse);
  });

  test('ReservationDraft sends only what is set', () {
    final json = ReservationDraft(
      guestName: 'Arjun N',
      phone: '9876543210',
      partySize: 6,
      startAt: DateTime.utc(2026, 11, 28, 16),
      areaId: 'a1',
      tableIds: const ['t9'],
      whatsappConsent: true,
      deposit: const DepositInput(amount: '1500.00', method: 'UPI', reference: 'UTR1'),
      status: 'CONFIRMED',
    ).toJson();
    expect(json['startAt'], '2026-11-28T16:00:00.000Z');
    expect(json['tableIds'], ['t9']);
    expect(json['deposit'], {'amount': '1500.00', 'method': 'UPI', 'reference': 'UTR1'});
    expect(json.containsKey('occasion'), isFalse);

    final bare = ReservationDraft(
      guestName: 'X',
      partySize: 2,
      startAt: DateTime.utc(2026, 1, 1),
      tableIds: const [],
    ).toJson();
    expect(bare.containsKey('tableIds'), isFalse);
    expect(bare.containsKey('phone'), isFalse);
    expect(bare['whatsappConsent'], isFalse);
  });

  test('ReservationConfig round trips with the contract defaults', () {
    const d = ReservationConfig();
    expect(d.slotMinutes, 30);
    expect(d.durationMinutes, 120);
    expect(d.holdMinutes, 15);
    expect(d.autoNoShowAfterMinutes, 30);
    expect(d.reserveTableBeforeMinutes, 30);
    expect(d.protectForWalkInMinutes, 60);
    expect(d.depositFromParty, 6);
    expect(d.depositPerPerson, 250);
    expect(d.openingHours.length, 7);
    expect(d.openingHours.first.afterMidnight, isTrue);
    expect(ReservationConfig.fromJson(const {}).maxDaysAhead, 30);

    final changed = d.copyWith(onlineBooking: true, openingHours: [
      const OpeningHours(day: 5, open: '12:00', close: '23:00'),
    ]);
    final back = ReservationConfig.fromJson(changed.toJson());
    expect(back.onlineBooking, isTrue);
    expect(back.openingHours.single.day, 5);
    expect(back.openingHours.single.afterMidnight, isFalse);
  });

  test('public models read the PLAN 2.5 public API', () {
    final info = PublicBookingInfo.fromJson({
      'outletName': 'Pegs & Bottles',
      'onlineBooking': true,
      'areas': [
        {'id': 'a1', 'name': 'Rooftop'}
      ],
      'slots': [
        {'start': '2026-11-28T14:30:00.000Z', 'available': false}
      ],
      'depositRequired': '1500.00',
      'freeCancelHoursBefore': 4,
      'maxPartyOnline': 10,
      'maxDaysAhead': 30,
    });
    expect(info.areas.single.name, 'Rooftop');
    expect(info.slots.single.available, isFalse);
    expect(info.needsDeposit, isTrue);
    expect(parsePublicBookingStatus('CONFIRMED'), PublicBookingStatus.confirmed);
    expect(parsePublicBookingStatus('NO_SHOW'), PublicBookingStatus.noShow);
    expect(parsePublicBookingStatus(null), PublicBookingStatus.unconfirmed);
    final b = PublicBooking.fromJson({
      'outletName': 'PB',
      'status': 'CANCELLED',
      'startAt': '2026-11-28T14:30:00.000Z',
      'area': {'id': 'a1', 'name': 'Rooftop'},
    });
    expect(b.active, isFalse);
    expect(b.areaName, 'Rooftop');
  });

  group('error messages', () {
    final l = lookupAppLocalizations(const Locale('en'));
    ApiError err(String code, {Map<String, dynamic>? details}) =>
        ApiError(status: 409, code: code, message: 'server text', details: details);

    test('TABLE_CONFLICT names the tables', () {
      expect(
        reservationErrorMessage(
          l,
          err('TABLE_CONFLICT', details: {'tableIds': ['t1', 't2']}),
          tableNames: {'t1': 'R7', 't2': 'R8'},
        ),
        'R7, R8 is already booked at that time.',
      );
      expect(
        reservationErrorMessage(l, err('TABLE_CONFLICT')),
        'A chosen table is already booked at that time.',
      );
    });

    test('TABLE_OCCUPIED names the table', () {
      expect(
        reservationErrorMessage(l, err('TABLE_OCCUPIED', details: {'tableId': 't9'}), tableNames: {'t9': 'R9'}),
        'R9 is occupied right now.',
      );
    });

    test('known codes are localised and unknown ones keep the server text', () {
      expect(reservationErrorMessage(l, err('SLOT_CLOSED')), 'The venue is closed at that time.');
      expect(reservationErrorMessage(l, err('PHONE_INVALID')), 'Enter a valid 10-digit mobile number.');
      expect(reservationErrorMessage(l, err('SLOT_UNAVAILABLE')), contains('just taken'));
      expect(reservationErrorMessage(l, err('SOMETHING_ELSE')), 'server text');
      expect(reservationErrorMessage(l, StateError('bug')), l.res_err_generic);
      expect(
        reservationErrorMessage(l, const ApiError(status: 0, message: 'x')),
        l.res_err_network,
      );
    });
  });

  test('rupees format whole amounts without decimals and with Indian grouping', () {
    expect(rupees('5000.00'), '₹5,000');
    expect(rupees('214600'), '₹2,14,600');
    expect(rupees('99.50'), '₹99.50');
  });
}
