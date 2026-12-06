import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart' show asMap, asMaps;
import '../domain/ledger_rules.dart';
import 'ledger_models.dart';
import 'accounting_book.dart';
import 'mock_ledger_repository.dart';

/// `--dart-define=ACCOUNTING_MOCK=true` runs the accounting screens on
/// in-memory data with the board's figures.
const accountingMockEnabled = bool.fromEnvironment('ACCOUNTING_MOCK');

/// Ledger-side calls of the accounting screens (PLAN 2.2, 2.5, 2.7): accounts,
/// ledger, journals, P&L and trial balance, bank reconciliation, export and
/// the accounting config. Dio errors come out as [ApiError] with the server
/// `code` (for example `JOURNAL_UNBALANCED`, `DAY_LOCKED`).
abstract interface class LedgerRepository {
  /// GET /accounting/accounts?asOf=YYYY-MM-DD (flat, sorted by code).
  Future<List<LedgerAccount>> accounts({String? asOf});

  /// POST /accounting/accounts
  Future<LedgerAccount> createAccount(AccountDraft draft);

  /// PATCH /accounting/accounts/:id with only the changed fields.
  Future<LedgerAccount> updateAccount(String id, Map<String, dynamic> changes);

  /// GET /accounting/ledger
  Future<LedgerPage> ledger(LedgerQuery query);

  /// GET /accounting/journals/:id
  Future<JournalView> journal(String id);

  /// POST /accounting/journals
  Future<JournalView> createJournal(JournalDraft draft);

  /// POST /accounting/journals/:id/reverse `{reason}`
  Future<JournalView> reverseJournal(String id, String reason);

  /// GET /accounting/reports/pl?from=&to=
  Future<PlReport> profitLoss({required String from, required String to});

  /// GET /accounting/reports/trial-balance?asOf=
  Future<TrialBalance> trialBalance({required String asOf});

  /// POST /accounting/bank/import (multipart CSV)
  Future<BankImportResult> importBankCsv(List<int> bytes, {String filename = 'statement.csv'});

  /// GET /accounting/bank/lines (all statuses, newest first).
  Future<List<BankLine>> bankLines();

  /// Ledger lines near [line]'s date a user can pick by hand: BANK and the
  /// card/UPI clearing accounts. Built from the ledger API.
  Future<List<BankSuggestion>> bankCandidates(BankLine line);

  /// POST /accounting/bank/lines/:id/match `{journalLineIds}`
  Future<void> matchBankLine(String id, List<String> journalLineIds);

  /// POST /accounting/bank/lines/:id/unmatch
  Future<void> unmatchBankLine(String id);

  /// POST /accounting/bank/lines/:id/ignore
  Future<void> ignoreBankLine(String id);

  /// POST /accounting/bank/lines/:id/create-expense `{category, paidTo}`
  Future<void> createExpenseFromBankLine(String id, {required String category, required String paidTo});

  /// GET /accounting/export/tally or /accounting/export/journals.csv
  Future<ExportFile> exportFile({required ExportFormat format, required String from, required String to});

  /// GET /accounting/config
  Future<LedgerConfig> config();

  /// PUT /accounting/config
  Future<LedgerConfig> saveConfig(LedgerConfig config);
}

/// Ledger query: also the provider family key (records compare by value).
typedef LedgerQuery = ({String accountId, String? from, String? to, String? partyId, int page});

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  if (accountingMockEnabled) return MockLedgerRepository();
  // Phase 9 (M-F): the Book selector's choice rides on every report call.
  return HttpLedgerRepository(ref.watch(dioProvider), book: ref.watch(accountingBookProvider));
});

/// Real implementation against the staff API.
class HttpLedgerRepository implements LedgerRepository {
  HttpLedgerRepository(this._dio, {this.book = companyBook});

  final Dio _dio;

  /// `company` or `outlet:<id>` (PLAN 2.6), sent as `book` on report calls.
  final String book;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  static List<Map<String, dynamic>> _rows(Object? body) =>
      asMaps(body is Map ? body['data'] ?? body['items'] : body);

  @override
  Future<List<LedgerAccount>> accounts({String? asOf}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/accounting/accounts',
          queryParameters: {if (asOf != null) 'asOf': asOf, ...bookQuery(book)},
        );
        return LedgerAccount.listFrom(r.data);
      });

  @override
  Future<LedgerAccount> createAccount(AccountDraft draft) => _guard(() async {
        final r = await _dio.post<dynamic>('/accounting/accounts', data: draft.toJson());
        return LedgerAccount.fromJson(asMap(r.data));
      });

  @override
  Future<LedgerAccount> updateAccount(String id, Map<String, dynamic> changes) => _guard(() async {
        final r = await _dio.patch<dynamic>('/accounting/accounts/$id', data: changes);
        return LedgerAccount.fromJson(asMap(r.data));
      });

  @override
  Future<LedgerPage> ledger(LedgerQuery query) => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/ledger', queryParameters: {
          'accountId': query.accountId,
          if (query.from != null) 'from': query.from,
          if (query.to != null) 'to': query.to,
          if (query.partyId != null) 'partyId': query.partyId,
          'page': query.page,
          ...bookQuery(book),
        });
        return LedgerPage.fromJson(asMap(r.data));
      });

  @override
  Future<JournalView> journal(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/journals/$id');
        return JournalView.fromJson(asMap(r.data));
      });

  @override
  Future<JournalView> createJournal(JournalDraft draft) => _guard(() async {
        final r = await _dio.post<dynamic>('/accounting/journals', data: draft.toJson());
        return JournalView.fromJson(asMap(r.data));
      });

  @override
  Future<JournalView> reverseJournal(String id, String reason) => _guard(() async {
        final r = await _dio.post<dynamic>('/accounting/journals/$id/reverse', data: {'reason': reason});
        return JournalView.fromJson(asMap(r.data));
      });

  @override
  Future<PlReport> profitLoss({required String from, required String to}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/accounting/reports/pl',
          queryParameters: {'from': from, 'to': to, ...bookQuery(book)},
        );
        return PlReport.fromJson(asMap(r.data));
      });

  @override
  Future<TrialBalance> trialBalance({required String asOf}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/accounting/reports/trial-balance',
          queryParameters: {'asOf': asOf, ...bookQuery(book)},
        );
        return TrialBalance.fromJson(asMap(r.data));
      });

  @override
  Future<BankImportResult> importBankCsv(List<int> bytes, {String filename = 'statement.csv'}) =>
      _guard(() async {
        final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)});
        final r = await _dio.post<dynamic>(
          '/accounting/bank/import',
          data: form,
          queryParameters: const {'accountKey': 'BANK'},
        );
        return BankImportResult.fromJson(asMap(r.data));
      });

  @override
  Future<List<BankLine>> bankLines() => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/bank/lines');
        return [for (final j in _rows(r.data)) BankLine.fromJson(j)];
      });

  @override
  Future<List<BankSuggestion>> bankCandidates(BankLine line) => _guard(() async {
        final date = parseIsoDate(line.date);
        final from = date == null ? null : isoDate(date.subtract(const Duration(days: 15)));
        final to = date == null ? null : isoDate(date.add(const Duration(days: 15)));
        final all = await accounts();
        final out = <BankSuggestion>[];
        for (final a in all) {
          final key = a.systemKey;
          if (key != 'BANK' && !clearingAccountKeys.contains(key)) continue;
          final page = await ledger((accountId: a.id, from: from, to: to, partyId: null, page: 1));
          for (final l in page.lines) {
            // Already reconciled lines are not offered.
            if (l.bankLineId != null) continue;
            // Money out of the bank matches a credit on BANK; money in matches
            // a debit on BANK or on a clearing account.
            final paise = line.isMoneyIn ? l.debitPaise : (key == 'BANK' ? l.creditPaise : 0);
            if (paise <= 0) continue;
            out.add(BankSuggestion(
              journalLineId: l.id,
              narration: l.narration,
              amount: paiseText(paise),
              date: l.date,
              accountKey: key,
              accountName: a.name,
            ));
          }
        }
        return out;
      });

  @override
  Future<void> matchBankLine(String id, List<String> journalLineIds) => _guard(() async {
        await _dio.post<dynamic>(
          '/accounting/bank/lines/$id/match',
          data: {'journalLineIds': journalLineIds},
        );
      });

  @override
  Future<void> unmatchBankLine(String id) => _guard(() async {
        await _dio.post<dynamic>('/accounting/bank/lines/$id/unmatch');
      });

  @override
  Future<void> ignoreBankLine(String id) => _guard(() async {
        await _dio.post<dynamic>('/accounting/bank/lines/$id/ignore');
      });

  @override
  Future<void> createExpenseFromBankLine(String id, {required String category, required String paidTo}) =>
      _guard(() async {
        await _dio.post<dynamic>(
          '/accounting/bank/lines/$id/create-expense',
          data: {'category': category, 'paidTo': paidTo},
        );
      });

  @override
  Future<ExportFile> exportFile({
    required ExportFormat format,
    required String from,
    required String to,
  }) =>
      _guard(() async {
        final isTally = format == ExportFormat.tally;
        final r = await _dio.get<List<int>>(
          isTally ? '/accounting/export/tally' : '/accounting/export/journals.csv',
          queryParameters: {'from': from, 'to': to, ...bookQuery(book)},
          options: Options(responseType: ResponseType.bytes),
        );
        final disposition = r.headers.value('content-disposition') ?? '';
        final named = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition)?.group(1);
        return ExportFile(
          bytes: r.data ?? const <int>[],
          filename: named ?? (isTally ? 'tally-$from-$to.xml' : 'journals-$from-$to.csv'),
          mimeType: r.headers.value('content-type') ?? (isTally ? 'application/xml' : 'text/csv'),
        );
      });

  @override
  Future<LedgerConfig> config() => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/config');
        return LedgerConfig.fromJson(asMap(r.data));
      });

  @override
  Future<LedgerConfig> saveConfig(LedgerConfig config) => _guard(() async {
        final r = await _dio.put<dynamic>('/accounting/config', data: config.toJson());
        return LedgerConfig.fromJson(asMap(r.data));
      });
}
