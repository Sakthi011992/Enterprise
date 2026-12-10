import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'monitoring_models.dart';
import 'monitoring_repository.dart';

/// How often the shell asks for live support sessions. Null turns the poll off (tests).
final supportPollIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 30));

final consentProvider = FutureProvider.autoDispose<ConsentState>(
  (ref) => ref.watch(monitoringRepositoryProvider).consent(),
);

final healthProvider = FutureProvider.autoDispose<HealthView>(
  (ref) => ref.watch(monitoringRepositoryProvider).health(),
);

final issuesProvider = FutureProvider.autoDispose<List<IssueRow>>(
  (ref) => ref.watch(monitoringRepositoryProvider).issues(),
);

final checksProvider = FutureProvider.autoDispose<List<CheckRow>>(
  (ref) => ref.watch(monitoringRepositoryProvider).checks(),
);

final accessLogProvider = FutureProvider.autoDispose<List<AccessLogEntry>>(
  (ref) => ref.watch(monitoringRepositoryProvider).accessLog(),
);

final ticketsProvider = FutureProvider.autoDispose<List<TicketRow>>(
  (ref) => ref.watch(monitoringRepositoryProvider).tickets(),
);

final ticketDetailProvider = FutureProvider.autoDispose.family<TicketRow, String>(
  (ref, id) => ref.watch(monitoringRepositoryProvider).ticket(id),
);

/// Support sessions that are waiting or running. Lives as long as the shell
/// (not autoDispose) so the banner and the countdown chip never flicker.
final supportSessionsProvider = FutureProvider<List<SupportSessionRow>>(
  (ref) => ref.watch(monitoringRepositoryProvider).sessions(),
);
