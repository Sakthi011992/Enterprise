import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../supply/data/outlet_directory.dart';
import '../../supply/data/supply_models.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../data/accounting_book.dart';

/// The accounting "Book" dropdown (PLAN 2.7): Company, then each outlet. It
/// sets [accountingBookProvider], which the report repositories send as
/// `book`. Hidden in a franchise session, where the server pins the book to
/// the outlet's own. While the outlet's ownership is unknown it shows.
class BookSelector extends ConsumerWidget {
  const BookSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final franchiseSession = ref.watch(currentSupOutletProvider).valueOrNull?.isFranchise ?? false;
    if (franchiseSession) return const SizedBox.shrink();
    final l = context.supL10n;
    final outlets = ref.watch(supOutletsProvider).valueOrNull ?? const <SupOutlet>[];
    final book = ref.watch(accountingBookProvider);
    final values = {companyBook, for (final o in outlets) outletBook(o.id)};
    return SizedBox(
      width: 280,
      child: AppSelect<String>(
        key: const ValueKey('acc-book'),
        label: l.sup_book_label,
        value: values.contains(book) ? book : companyBook,
        items: [
          AppSelectItem(companyBook, l.sup_book_company),
          for (final o in outlets) AppSelectItem(outletBook(o.id), o.name),
        ],
        onChanged: (v) => ref.read(accountingBookProvider.notifier).state = v ?? companyBook,
      ),
    );
  }
}
