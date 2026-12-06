import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../accounting/data/accounting_models.dart' show dateToWire;
import 'ho_models.dart';
import 'ho_repository.dart';

/// Nav id of "Head office" (nav_registry.dart).
const hoNavId = 'ho';

/// "Now" for the period chips. Tests override it.
final hoClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The period chips of `/ho`.
enum HoPreset { today, yesterday, week, month, custom }

/// A chosen period: a preset, or custom dates (`YYYY-MM-DD`).
class HoPeriodSel {
  const HoPeriodSel(this.preset, {this.customFrom, this.customTo});

  final HoPreset preset;
  final String? customFrom;
  final String? customTo;

  /// `(from, to)` as business dates.
  (String, String) range(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (preset) {
      case HoPreset.today:
        return (dateToWire(today), dateToWire(today));
      case HoPreset.yesterday:
        final y = today.subtract(const Duration(days: 1));
        return (dateToWire(y), dateToWire(y));
      case HoPreset.week:
        final monday = today.subtract(Duration(days: today.weekday - 1));
        return (dateToWire(monday), dateToWire(today));
      case HoPreset.month:
        return (dateToWire(DateTime(today.year, today.month, 1)), dateToWire(today));
      case HoPreset.custom:
        final from = customFrom ?? dateToWire(today);
        return (from, customTo ?? from);
    }
  }
}

final hoPeriodProvider = StateProvider<HoPeriodSel>((ref) => const HoPeriodSel(HoPreset.today));

/// Outlets the dashboard is filtered to; empty means all.
final hoOutletFilterProvider = StateProvider<Set<String>>((ref) => const {});

/// `(from, to, outletIds)`; outlet ids as one sorted comma-separated string.
typedef HoQuery = (String from, String to, String outletIds);

List<String> _ids(String csv) => csv.isEmpty ? const [] : csv.split(',');

/// The query for the current period and outlet filter.
HoQuery hoQueryOf(WidgetRef ref) {
  final (from, to) = ref.watch(hoPeriodProvider).range(ref.watch(hoClockProvider)());
  final ids = ref.watch(hoOutletFilterProvider).toList()..sort();
  return (from, to, ids.join(','));
}

final hoOutletsProvider = FutureProvider.autoDispose<List<HoOutletLive>>(
  (ref) => ref.watch(hoRepositoryProvider).outlets(),
);

final hoSummaryProvider = FutureProvider.autoDispose.family<HoSummary, HoQuery>(
  (ref, q) => ref.watch(hoRepositoryProvider).summary(from: q.$1, to: q.$2, outletIds: _ids(q.$3)),
);

/// Today's consolidated summary for the phone dashboard's "All" chip.
final hoTodayProvider = FutureProvider.autoDispose.family<HoSummary, String>(
  (ref, date) => ref.watch(hoRepositoryProvider).summary(from: date, to: date),
);

/// `(date, outletIds)`.
typedef HoDateQuery = (String date, String outletIds);

final hoHoursProvider = FutureProvider.autoDispose.family<HoSalesByHour, HoDateQuery>(
  (ref, q) => ref.watch(hoRepositoryProvider).salesByHour(date: q.$1, outletIds: _ids(q.$2)),
);

final hoTopProductsProvider = FutureProvider.autoDispose.family<List<HoTopProduct>, HoQuery>(
  (ref, q) => ref.watch(hoRepositoryProvider).topProducts(from: q.$1, to: q.$2, outletIds: _ids(q.$3)),
);

final hoDayCloseProvider = FutureProvider.autoDispose.family<List<HoDayClose>, HoDateQuery>(
  (ref, q) => ref.watch(hoRepositoryProvider).dayClose(date: q.$1, outletIds: _ids(q.$2)),
);

final hoAlertsProvider = FutureProvider.autoDispose.family<List<HoAlert>, String>(
  (ref, outletIds) => ref.watch(hoRepositoryProvider).alerts(outletIds: _ids(outletIds)),
);

final hoApprovalsProvider = FutureProvider.autoDispose.family<List<HoApproval>, String>(
  (ref, outletIds) => ref.watch(hoRepositoryProvider).approvals(outletIds: _ids(outletIds)),
);

/// Hands the Excel export to the user: a browser download on the web, the
/// system save sheet on Android and iOS. Throws on failure. Tests override it.
typedef HoExportSaver = Future<void> Function(HoFile file);

Future<void> _saveExport(HoFile file) async {
  await FilePicker.platform.saveFile(
    dialogTitle: file.filename,
    fileName: file.filename,
    type: FileType.custom,
    allowedExtensions: const ['xlsx'],
    bytes: Uint8List.fromList(file.bytes),
  );
}

final hoExportSaverProvider = Provider<HoExportSaver>((ref) => _saveExport);
