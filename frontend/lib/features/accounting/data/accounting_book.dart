import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The accounting "Book" (PLAN 2.6): `company` (head office and company-owned
/// outlets) or `outlet:<id>` (one outlet's own books, a franchise's among
/// them). Reports and lists send it as the `book` query parameter.
const companyBook = 'company';

/// The Book the accounting screens show. Changing it reloads the ledger,
/// P&L, trial balance, payables and receivables.
final accountingBookProvider = StateProvider<String>((ref) => companyBook);

/// `book=outlet:<id>` for an outlet's book.
String outletBook(String outletId) => 'outlet:$outletId';

/// Query parameters for [book]: nothing for the company book, which is the
/// server's default.
Map<String, dynamic> bookQuery(String book) =>
    book.isEmpty || book == companyBook ? const <String, dynamic>{} : <String, dynamic>{'book': book};
