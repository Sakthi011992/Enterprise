import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/queue/data/mock_queue_repository.dart';
import 'package:pos_billing/features/queue/data/queue_models.dart';
import 'package:pos_billing/features/queue/domain/queue_rules.dart';
import 'package:pos_billing/features/queue/presentation/queue_dialogs.dart';
import 'package:pos_billing/features/queue/presentation/queue_l10n.dart';
import 'package:pos_billing/features/queue/presentation/queue_widgets.dart';
import 'package:pos_billing/l10n/app_localizations_en.dart';

void main() {
  group('phone rules', () {
    test('normalisePhone follows the server rules', () {
      expect(normalisePhone('98765 43210'), '+919876543210');
      expect(normalisePhone('98765-43210'), '+919876543210');
      expect(normalisePhone('+91 98765 43210'), '+919876543210');
      expect(normalisePhone('+44 7700 900123'), '+447700900123');
      expect(normalisePhone('98765432'), isNull);
      expect(normalisePhone('+91 98765 432'), isNull);
      expect(normalisePhone('abc'), isNull);
      expect(normalisePhone(''), isNull);
    });

    test('localDigitCount ignores the +91 prefix, like the board', () {
      expect(localDigitCount('+91 98765 432'), 8);
      expect(localDigitCount('98765432'), 8);
      expect(localDigitCount(''), 0);
    });
  });

  group('token validation', () {
    test('the three errors of MobileQueue', () {
      final v = validateToken(name: '', phone: '+91 98765 432', consent: false);
      expect(v.nameMissing, isTrue);
      expect(v.phoneInvalid, isTrue);
      expect(v.phoneDigits, 8);
      expect(v.consentMissing, isTrue);
      expect(v.errorCount, 3);
      expect(v.isValid, isFalse);
    });

    test('a good number with consent is valid', () {
      expect(validateToken(name: 'Priya', phone: '9876543210', consent: true).isValid, isTrue);
    });

    test('consent without a number is an error (a number is needed to send)', () {
      final v = validateToken(name: 'Priya', phone: '', consent: true);
      expect(v.phoneInvalid, isTrue);
      expect(v.consentMissing, isFalse);
    });

    test('no number and no consent is a paper token', () {
      expect(validateToken(name: 'Priya', phone: '', consent: false).isValid, isTrue);
    });

    test('a number without consent is refused', () {
      final v = validateToken(name: 'Priya', phone: '9876543210', consent: false);
      expect(v.consentMissing, isTrue);
      expect(v.phoneInvalid, isFalse);
    });

    test('editing may leave the number empty', () {
      expect(validateToken(name: 'Priya', phone: '', consent: true, editing: true).isValid, isTrue);
      expect(validateToken(name: 'Priya', phone: '123', consent: true, editing: true).phoneInvalid, isTrue);
    });

    test('party groups and pills', () {
      expect([for (final n in [1, 2, 3, 4, 5, 8]) QueueGroups.of(n)], ['A', 'A', 'B', 'B', 'C', 'C']);
      expect([for (final n in [1, 5, 6, 12]) pillOf(n)], [1, 5, 6, 6]);
    });

    test('wait severity thresholds', () {
      expect(waitSeverity(19), WaitSeverity.ok);
      expect(waitSeverity(20), WaitSeverity.warn);
      expect(waitSeverity(29), WaitSeverity.warn);
      expect(waitSeverity(30), WaitSeverity.late);
    });
  });

  group('actions per status', () {
    test('primary buttons follow the board', () {
      expect(primaryActions(QueueStatuses.waiting), [QueueAction.call, QueueAction.edit, QueueAction.cancel]);
      expect(primaryActions(QueueStatuses.onHold), [QueueAction.resume, QueueAction.edit, QueueAction.cancel]);
      expect(primaryActions(QueueStatuses.called), [QueueAction.seat, QueueAction.recall, QueueAction.noShow]);
      expect(primaryActions(QueueStatuses.seated), isEmpty);
      expect(primaryActions(QueueStatuses.cancelled), isEmpty);
      expect(primaryActions(QueueStatuses.noShow), isEmpty);
    });

    test('the menu holds the rest, closed entries keep Messages only', () {
      expect(menuActions(QueueStatuses.waiting), contains(QueueAction.seat));
      expect(menuActions(QueueStatuses.waiting), contains(QueueAction.hold));
      expect(menuActions(QueueStatuses.onHold), isNot(contains(QueueAction.hold)));
      expect(menuActions(QueueStatuses.called), containsAll([QueueAction.edit, QueueAction.cancel]));
      for (final s in [QueueStatuses.waiting, QueueStatuses.onHold, QueueStatuses.called]) {
        expect(menuActions(s), containsAll([QueueAction.linkTab, QueueAction.print, QueueAction.messages]));
      }
      expect(menuActions(QueueStatuses.seated), [QueueAction.messages]);
      expect(menuActions(QueueStatuses.noShow), [QueueAction.messages]);
    });

    test('only Messages works with VIEW', () {
      expect([for (final a in QueueAction.values) if (!actionNeedsEdit(a)) a], [QueueAction.messages]);
    });
  });

  group('seat and pick lists', () {
    final entries = MockQueueRepository.demoEntries(DateTime(2026, 11, 30, 21));
    final tables = MockQueueRepository.demoTables();
    QueueEntry byId(String id) => entries.firstWhere((e) => e.id == id);

    test('seatChoices keeps free tables that fit, suggested first', () {
      final choices = seatChoices(byId('q-w010'), tables, suggestedTableId: 't-i3');
      expect([for (final t in choices) t.id], ['t-i3', 't-r5']);
    });

    test('without a suggestion the preferred area comes first, then the smallest table', () {
      final choices = seatChoices(byId('q-w010'), tables);
      // W-010 prefers Rooftop: R5 is rooftop, I3 is indoor.
      expect([for (final t in choices) t.id], ['t-r5', 't-i3']);
    });

    test('a party of 6 has no free table', () {
      expect(seatChoices(byId('q-w009'), tables), isEmpty);
    });

    test('pickAnotherChoices are waiting parties that fit, oldest first', () {
      const table = QueueSuggestedTable(id: 't-r5', name: 'R5', seats: 2);
      final picks = pickAnotherChoices(QueueSuggestion(table: table, entry: byId('q-w010')), entries);
      expect([for (final e in picks) e.id], ['q-w010', 'q-w012']);
    });

    test('repliesOf lists entries with a reply, newest first', () {
      final replies = repliesOf(entries);
      expect([for (final e in replies) e.id], ['q-w011']);
    });
  });

  group('models', () {
    test('QueueEntry.fromJson reads the 2.4 view, null area means Any', () {
      final e = QueueEntry.fromJson({
        'id': 'e1',
        'token': 'W-014',
        'guestName': 'Priya M.',
        'phoneMasked': '98•••••10',
        'partySize': 2,
        'group': 'A',
        'area': null,
        'notes': null,
        'whatsappConsent': true,
        'source': 'HOST',
        'status': 'WAITING',
        'position': 3,
        'etaMinutes': 15,
        'quotedMinutes': 15,
        'waitedMinutes': 22,
        'callCount': 0,
        'calledAt': null,
        'graceUntil': null,
        'graceOver': false,
        'graceExtended': false,
        'lastReply': null,
        'lastMessage': {'kind': 'TOKEN_CREATED', 'status': 'DELIVERED', 'channel': 'WHATSAPP'},
        'table': null,
        'tab': {'id': 't1', 'number': 'T-08'},
        'createdAt': '2026-11-30T15:30:00.000Z',
        'seatedAt': null,
        'closedAt': null,
      });
      expect(e.area, isNull);
      expect(e.tab!.number, 'T-08');
      expect(e.lastMessage!.status, 'DELIVERED');
      expect(e.position, 3);
      expect(e.isWaiting, isTrue);
      expect(e.createdAt.toUtc().hour, 15);
    });

    test('copyWith can clear nullable fields', () {
      final e = MockQueueRepository.demoEntries(DateTime(2026, 11, 30)).first;
      expect(e.copyWith(position: null).position, isNull);
      expect(e.copyWith(guestName: 'X').position, e.position);
      expect(e.copyWith(partySize: 6).group, 'C');
    });

    test('QueueConfig round-trips the 2.2 shape and applies defaults', () {
      const c = QueueConfig(selfJoin: true, monitorPromo: ['a', 'b']);
      final json = c.toJson();
      expect(json['whatsapp'], {'enabled': true});
      expect(json['smsFallback'], {'enabled': false});
      expect((json['monitor'] as Map)['languages'], ['en', 'ta', 'hi']);
      final back = QueueConfig.fromJson(json);
      expect(back.selfJoin, isTrue);
      expect(back.monitorPromo, ['a', 'b']);
      expect(back.graceMinutes, 10);
      expect(QueueConfig.fromJson(const {}).autoNoShowAfterMinutes, 20);
      expect(QueueConfig.fromJson(const {'minFillRatio': 1}).minFillRatio, 1.0);
    });

    test('NewQueueToken leaves out empty optional fields', () {
      expect(
        const NewQueueToken(guestName: 'A', partySize: 2).toJson(),
        {'guestName': 'A', 'partySize': 2, 'whatsappConsent': false},
      );
      expect(
        const NewQueueToken(guestName: 'A', phone: '98', partySize: 2, areaId: 'x', notes: 'hi', whatsappConsent: true)
            .toJson(),
        {'guestName': 'A', 'phone': '98', 'partySize': 2, 'areaId': 'x', 'notes': 'hi', 'whatsappConsent': true},
      );
    });

    test('QueueSuggestion.fromJson', () {
      final s = QueueSuggestion.fromJson({
        'table': {
          'id': 't',
          'name': 'R5',
          'seats': 2,
          'area': {'id': 'a', 'name': 'Rooftop'},
        },
        'entry': {'id': 'e', 'token': 'W-010', 'guestName': 'Priya', 'partySize': 2, 'status': 'WAITING'},
      });
      expect(s.table.areaName, 'Rooftop');
      expect(s.entry.token, 'W-010');
    });
  });

  group('API error messages (PLAN 2.4)', () {
    final l = AppLocalizationsEn();
    String msg(String code, {int status = 409}) =>
        queueErrorMessage(l, ApiError(status: status, code: code, message: 'server text'));

    test('every documented code has its own friendly message', () {
      final codes = {
        'GUEST_NAME_REQUIRED': l.queue_err_guest_name_required,
        'PHONE_INVALID': l.queue_err_phone_invalid,
        'CONSENT_REQUIRED': l.queue_err_consent_required,
        'AREA_NOT_FOUND': l.queue_err_area_not_found,
        'QUEUE_DISABLED': l.queue_err_disabled,
        'QUEUE_ENTRY_CLOSED': l.queue_err_entry_closed,
        'QUEUE_BAD_STATUS': l.queue_err_bad_status,
        'TABLE_OCCUPIED': l.queue_err_table_occupied,
        'TABLE_NOT_FOUND': l.queue_err_table_not_found,
        'TAB_NOT_LINKABLE': l.queue_err_tab_not_linkable,
        'QUEUE_TOKEN_CONFLICT': l.queue_err_token_conflict,
      };
      codes.forEach((code, expected) {
        expect(msg(code), expected, reason: code);
        expect(msg(code), isNot('server text'), reason: code);
      });
      expect(codes.values.toSet().length, codes.length);
    });

    test('unknown codes show the server message, offline shows the network message', () {
      expect(msg('SOMETHING_NEW'), 'server text');
      expect(
        queueErrorMessage(l, const ApiError(status: 0, message: 'x')),
        'Couldn’t reach the server. Check your connection.',
      );
      expect(queueErrorMessage(l, StateError('boom')), 'Something went wrong. Try again.');
    });

    test('table occupied reads as a sentence the host can act on', () {
      expect(msg('TABLE_OCCUPIED'), 'That table was just taken. Pick another table.');
    });
  });

  group('labels', () {
    final l = AppLocalizationsEn();
    final now = DateTime(2026, 11, 30, 21);
    final base = MockQueueRepository.demoEntries(now);

    test('status label', () {
      final called = base.firstWhere((e) => e.id == 'q-w008');
      expect(queueStatusLabel(l, called, now: now), 'Called 3 min');
      expect(queueStatusLabel(l, called.copyWith(graceOver: true), now: now), 'Grace over');
      expect(queueStatusLabel(l, base.firstWhere((e) => e.id == 'q-w011'), now: now), 'On hold');
    });

    test('whatsapp label', () {
      String wa(String id) => queueWhatsAppLabel(l, base.firstWhere((e) => e.id == id));
      expect(wa('q-w008'), 'Called · read');
      expect(wa('q-w009'), 'Delivered');
      expect(wa('q-w010'), 'Read');
      expect(wa('q-w011'), 'Replied “5 MIN”');
      expect(wa('q-w013'), 'SMS fallback');
    });
  });
}
