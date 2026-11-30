import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/reservations/data/reservation_models.dart';
import 'package:pos_billing/features/reservations/domain/reservation_rules.dart';

Reservation _r({
  String status = ReservationStatuses.confirmed,
  DateTime? start,
  List<ResTable> tables = const [ResTable(id: 't1', name: 'R9', seats: 6)],
  bool holdOver = false,
  bool consent = true,
  String phone = '98•••••30',
  String name = 'Arjun N',
  int party = 6,
}) {
  final s = start ?? DateTime(2026, 11, 28, 21, 30);
  return Reservation(
    id: 'r1',
    guestName: name,
    phoneMasked: phone,
    partySize: party,
    startAt: s,
    endAt: s.add(const Duration(hours: 2)),
    tables: tables,
    status: status,
    whatsappConsent: consent,
    holdOver: holdOver,
  );
}

void main() {
  final noon = DateTime(2026, 11, 28, 12);

  group('actions per status', () {
    test('unconfirmed: confirm, remind, edit, cancel', () {
      expect(
        reservationActions(_r(status: ReservationStatuses.unconfirmed), now: noon),
        [
          ReservationAction.confirm,
          ReservationAction.remind,
          ReservationAction.edit,
          ReservationAction.cancel,
        ],
      );
    });

    test('confirmed before the time: seat, remind, edit, cancel, no no-show', () {
      expect(reservationActions(_r(), now: noon), [
        ReservationAction.seat,
        ReservationAction.remind,
        ReservationAction.edit,
        ReservationAction.cancel,
      ]);
    });

    test('confirmed after the time (or hold over) also offers no-show', () {
      final late = DateTime(2026, 11, 28, 22);
      expect(reservationActions(_r(), now: late), contains(ReservationAction.noShow));
      expect(reservationActions(_r(holdOver: true), now: noon), contains(ReservationAction.noShow));
    });

    test('seated: complete and edit only', () {
      expect(reservationActions(_r(status: ReservationStatuses.seated), now: noon), [
        ReservationAction.complete,
        ReservationAction.edit,
      ]);
    });

    test('closed bookings have no actions', () {
      for (final s in [
        ReservationStatuses.cancelled,
        ReservationStatuses.noShow,
        ReservationStatuses.completed,
      ]) {
        expect(reservationActions(_r(status: s), now: noon), isEmpty, reason: s);
      }
    });

    test('remind needs a phone and WhatsApp consent', () {
      expect(reservationActions(_r(consent: false), now: noon), isNot(contains(ReservationAction.remind)));
      expect(reservationActions(_r(phone: ''), now: noon), isNot(contains(ReservationAction.remind)));
    });
  });

  group('form problems', () {
    List<ReservationProblem> p({
      String name = 'Arjun',
      String phone = '9876543210',
      int? party = 4,
      bool slot = true,
      bool consent = true,
      bool deposit = false,
      String amount = '',
      bool editing = false,
    }) =>
        reservationProblems(
          name: name,
          phone: phone,
          partySize: party,
          hasSlot: slot,
          consent: consent,
          depositOn: deposit,
          depositAmount: amount,
          phoneOptionalWhenEditing: editing,
        );

    test('a complete form has no problems', () => expect(p(), isEmpty));
    test('name is required', () => expect(p(name: '  '), [ReservationProblem.name]));
    test('a typed number must be 10 digits', () {
      expect(p(phone: '12345'), [ReservationProblem.phone]);
      expect(p(phone: '+91 98765 43210'), isEmpty);
    });
    test('party is 1 to 50', () {
      expect(p(party: 0), [ReservationProblem.party]);
      expect(p(party: 51), [ReservationProblem.party]);
      expect(p(party: null), [ReservationProblem.party]);
      expect(p(party: 50), isEmpty);
    });
    test('a time must be chosen', () => expect(p(slot: false), [ReservationProblem.slot]));
    test('consent needs a number, except when editing a booking that has one', () {
      expect(p(phone: '', consent: true), [ReservationProblem.consentNeedsPhone]);
      expect(p(phone: '', consent: false), isEmpty);
      expect(p(phone: '', consent: true, editing: true), isEmpty);
    });
    test('a deposit that is on needs an amount above zero', () {
      expect(p(deposit: true, amount: ''), [ReservationProblem.deposit]);
      expect(p(deposit: true, amount: '0'), [ReservationProblem.deposit]);
      expect(p(deposit: true, amount: '1500'), isEmpty);
    });
  });

  group('floor helpers', () {
    test('label is time, first name and party', () {
      expect(reservationTableLabel(_r()), '21:30 · Arjun · 6');
    });

    test('upcoming picks the earliest unseated booking on the table', () {
      final early = _r(start: DateTime(2026, 11, 28, 20));
      final late = _r(start: DateTime(2026, 11, 28, 22));
      expect(upcomingReservationForTable([late, early], 't1', now: noon), same(early));
      expect(upcomingReservationForTable([late, early], 'other', now: noon), isNull);
    });

    test('seated, cancelled and finished bookings are not upcoming', () {
      expect(
        upcomingReservationForTable([_r(status: ReservationStatuses.seated)], 't1', now: noon),
        isNull,
      );
      expect(
        upcomingReservationForTable([_r(status: ReservationStatuses.cancelled)], 't1', now: noon),
        isNull,
      );
      expect(upcomingReservationForTable([_r()], 't1', now: DateTime(2026, 11, 29)), isNull);
    });

    test('seatable only within the next hour (or already started)', () {
      final r = _r(start: DateTime(2026, 11, 28, 21, 30));
      expect(seatableReservationForTable([r], 't1', now: DateTime(2026, 11, 28, 20, 29)), isNull);
      expect(seatableReservationForTable([r], 't1', now: DateTime(2026, 11, 28, 20, 30)), same(r));
      expect(seatableReservationForTable([r], 't1', now: DateTime(2026, 11, 28, 21, 45)), same(r));
    });
  });

  test('date keys are zero padded', () => expect(reservationDateKey(DateTime(2026, 3, 5)), '2026-03-05'));

  test('mobile digits drop the country prefix', () {
    expect(mobileDigits('+91 98765 43210'), '9876543210');
    expect(mobileDigits('098765 43210'), '9876543210');
    expect(isValidMobileNumber('98765 4321'), isFalse);
  });

  test('times are lower case 12-hour', () => expect(reservationTime(DateTime(2026, 1, 1, 21, 30)), '9:30 pm'));
}
