import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/hr_rules.dart';
import 'hr_models.dart';
import 'hr_repository.dart';

/// Nav id of "Staff & shifts" (nav_registry.dart).
const staffNavId = 'staff';

/// "Today" for the week, month and attendance defaults. Tests override it.
final hrClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The tabs of `/staff`.
enum HrTab { roster, attendance, leave, templates, tips, payroll }

/// The roster week being shown (Monday, `YYYY-MM-DD`). Null means this week.
final hrWeekProvider = StateProvider<String?>((ref) => null);

/// The week the roster shows right now.
String hrEffectiveWeek(WidgetRef ref) =>
    ref.watch(hrWeekProvider) ?? mondayOfWire(ref.watch(hrClockProvider)());

/// Asks `/staff` to switch tab (for example the payroll "Fix attendance" link).
final hrTabRequestProvider = StateProvider<HrTab?>((ref) => null);

/// What the roster's shift drawer opens on: an existing shift, or a blank one
/// for a staff member and date.
class HrShiftTarget {
  const HrShiftTarget({this.shift, this.staffId, this.date});

  final HrShift? shift;
  final String? staffId;
  final String? date;
}

/// The header's "Add shift" asks the roster tab to open the drawer.
final hrShiftRequestProvider = StateProvider<HrShiftTarget?>((ref) => null);

final hrConfigProvider = FutureProvider.autoDispose<HrConfig>(
  (ref) => ref.watch(hrRepositoryProvider).config(),
);

final hrStaffProvider = FutureProvider.autoDispose<List<HrStaffProfile>>(
  (ref) => ref.watch(hrRepositoryProvider).staff(),
);

final hrUsersProvider = FutureProvider.autoDispose<List<HrUserOption>>(
  (ref) => ref.watch(hrRepositoryProvider).users(),
);

final hrStationsProvider = FutureProvider.autoDispose<List<HrStation>>(
  (ref) => ref.watch(hrRepositoryProvider).stations(),
);

final hrTemplatesProvider = FutureProvider.autoDispose<List<HrShiftTemplate>>(
  (ref) => ref.watch(hrRepositoryProvider).templates(),
);

final hrRosterProvider = FutureProvider.autoDispose.family<HrRoster, String>(
  (ref, weekStart) => ref.watch(hrRepositoryProvider).roster(weekStart),
);

/// Leave requests by status (empty string means all).
final hrLeaveProvider = FutureProvider.autoDispose.family<List<HrLeaveRequest>, String>(
  (ref, status) => ref.watch(hrRepositoryProvider).leave(status: status),
);

final hrBalancesProvider = FutureProvider.autoDispose<List<HrLeaveBalance>>(
  (ref) => ref.watch(hrRepositoryProvider).leaveBalances(),
);

final hrSwapsProvider = FutureProvider.autoDispose<List<HrSwap>>(
  (ref) => ref.watch(hrRepositoryProvider).swaps(),
);

final hrAttendanceTodayProvider = FutureProvider.autoDispose<List<HrAttendanceRow>>(
  (ref) => ref.watch(hrRepositoryProvider).attendanceToday(),
);

/// `(from, to, staffId)`; an empty staff id means everyone.
typedef HrAttendanceQuery = (String from, String to, String staffId);

final hrAttendanceProvider = FutureProvider.autoDispose.family<List<HrAttendanceDay>, HrAttendanceQuery>(
  (ref, q) => ref.watch(hrRepositoryProvider).attendance(from: q.$1, to: q.$2, staffId: q.$3),
);

final hrTipsProvider = FutureProvider.autoDispose.family<HrTipPool, String>(
  (ref, weekStart) => ref.watch(hrRepositoryProvider).tips(weekStart),
);

/// `(from, to, outletId)`; an empty outlet id means all outlets.
typedef HrPayrollQuery = (String from, String to, String outletId);

final hrPayrollProvider = FutureProvider.autoDispose.family<HrPayrollPreview, HrPayrollQuery>(
  (ref, q) => ref.watch(hrRepositoryProvider).payrollPreview(
        from: q.$1,
        to: q.$2,
        outletIds: q.$3.isEmpty ? const [] : [q.$3],
      ),
);

/// Refreshes everything a roster change touches.
void refreshHrRoster(WidgetRef ref) {
  ref.invalidate(hrRosterProvider);
  ref.invalidate(hrAttendanceTodayProvider);
}

/// Refreshes everything an attendance change touches (payroll blockers too).
void refreshHrAttendance(WidgetRef ref) {
  ref.invalidate(hrAttendanceProvider);
  ref.invalidate(hrAttendanceTodayProvider);
  ref.invalidate(hrPayrollProvider);
  ref.invalidate(hrTipsProvider);
}

/// Hands a payroll file to the user: a browser download on the web, the
/// system save sheet on Android and iOS. Throws on failure. Tests override
/// [hrExportSaverProvider].
typedef HrExportSaver = Future<void> Function(HrFile file);

Future<void> _saveExport(HrFile file) async {
  final dot = file.filename.lastIndexOf('.');
  final ext = dot < 0 ? 'csv' : file.filename.substring(dot + 1);
  await FilePicker.platform.saveFile(
    dialogTitle: file.filename,
    fileName: file.filename,
    type: FileType.custom,
    allowedExtensions: [ext],
    bytes: Uint8List.fromList(file.bytes),
  );
}

final hrExportSaverProvider = Provider<HrExportSaver>((ref) => _saveExport);
