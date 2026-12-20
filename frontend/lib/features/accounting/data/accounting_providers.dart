import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../reports/data/day_close_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_models.dart';
import 'accounting_repository.dart';
import 'gst_models.dart';

/// Nav id of "Accounting" (nav_registry.dart).
const accountingNavId = 'accounting';

/// The clock the screens use for "this week" and "today". Tests override it.
final accountingClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// `GET /day-close/z-preview` for one date; null means today's business date.
/// Output GST for a month ("2026-11").
final gstSummaryProvider = FutureProvider.autoDispose.family<GstSummary, String>(
  (ref, month) => ref.watch(accountingRepositoryProvider).gstSummary(month),
);

final zPreviewProvider = FutureProvider.autoDispose.family<ZPreview, String?>(
  (ref, date) => ref.watch(accountingRepositoryProvider).zPreview(date: date),
);

/// Expense categories, the cash tolerance and the PIN rule.
final accountingBasicsProvider = FutureProvider.autoDispose<AccountingBasics>(
  (ref) => ref.watch(accountingRepositoryProvider).basics(),
);

/// The live X-report for the shift dialog.
final xReportViewProvider = FutureProvider.autoDispose<DaySummary>(
  (ref) => ref.watch(accountingRepositoryProvider).xReport(),
);

final expensesProvider = FutureProvider.autoDispose.family<ExpensePage, ExpenseQuery>(
  (ref, query) => ref.watch(accountingRepositoryProvider).expenses(query),
);

/// Bills, optionally filtered by status (empty string means all).
final billsProvider = FutureProvider.autoDispose.family<BillList, String>(
  (ref, status) => ref.watch(accountingRepositoryProvider).bills(status: status),
);

final billDetailProvider = FutureProvider.autoDispose.family<BillDetail, String>(
  (ref, id) => ref.watch(accountingRepositoryProvider).bill(id),
);

final houseAccountsProvider = FutureProvider.autoDispose<List<HouseAccount>>(
  (ref) => ref.watch(accountingRepositoryProvider).houseAccounts(),
);

final houseStatementProvider = FutureProvider.autoDispose.family<HouseStatement, String>(
  (ref, customerId) => ref.watch(accountingRepositoryProvider).houseStatement(customerId),
);

/// The order customer's house account for the Pay screen. Null: no account.
final customerHouseAccountProvider = FutureProvider.autoDispose.family<HouseAccountInfo?, String>(
  (ref, customerId) => ref.watch(accountingRepositoryProvider).houseAccountFor(customerId),
);

/// "Save count": the drawer count kept on this device (in memory) per date,
/// so it survives a tab switch. Key is the date or 'today'.
final savedCountProvider = StateProvider.family<DayCount?, String>((ref, date) => null);
