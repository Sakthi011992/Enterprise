// Plain helpers behind the floor plan (Dec 2026 redesign, option B): counts
// for the area bar and legend, the long-stay rule, server initials, and the
// list view's order. No widgets here, so they are easy to test.

import '../data/floor_repository.dart';
import 'table_status.dart';

/// Guests have sat this long before a table turns red with an alarm icon.
/// The handoff asks for an outlet setting; until it exists this is the default.
const longStayAfter = Duration(minutes: 90);

/// True when guests are at the table (an order is open on it).
bool isSeated(FloorTable table) =>
    table.status == TableStatus.occupied || table.status == TableStatus.billPrinted;

/// Whole minutes since the table's order was opened, or null without an order.
int? minutesOpen(FloorTable table, DateTime now) {
  final opened = table.order?.openedAt;
  if (opened == null) return null;
  final minutes = now.difference(opened).inMinutes;
  return minutes < 0 ? 0 : minutes;
}

/// True when a seated table has been open for [longStayAfter] or more.
bool isLongStay(FloorTable table, DateTime now) {
  if (!isSeated(table)) return false;
  final minutes = minutesOpen(table, now);
  return minutes != null && minutes >= longStayAfter.inMinutes;
}

/// The style a tile shows: long stay wins over the stored status.
TableStatusStyle tileStyle(FloorTable table, DateTime now) =>
    isLongStay(table, now) ? longStayStyle : tableStatusStyle(table.status);

/// "45 min" or "1 h 32 min".
String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// "AK" for "Arjun Kumar", "M1" for "Manager 1", "R" for "Ravi".
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
}

/// Stable index into a colour list for a server, so each server keeps the same
/// colour on every tile and every device.
int serverColorIndex(String name, int colours) {
  var hash = 0;
  for (final unit in name.trim().toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return colours <= 0 ? 0 : hash % colours;
}

/// Tables shown on the floor: merged tables are drawn as the table they joined.
List<FloorTable> visibleTables(Iterable<FloorTable> tables, String areaId) => [
      for (final table in tables)
        if (table.areaId == areaId && !table.isMerged) table,
    ];

/// (seated, total) for an area, for the area bar ("Indoor 5/8").
(int, int) areaCounts(Iterable<FloorTable> tables, String areaId) {
  final inArea = visibleTables(tables, areaId);
  return (inArea.where(isSeated).length, inArea.length);
}

/// Legend counts for one area. Long-stay tables count under "Long stay" only.
Map<String, int> legendCounts(Iterable<FloorTable> tables, DateTime now) {
  final counts = <String, int>{};
  for (final table in tables) {
    final key = isLongStay(table, now) ? longStayKey : table.status;
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return counts;
}

/// Legend key for long-stay tables (not an API status).
const longStayKey = 'LONG_STAY';

/// List view: tables with an open order, longest open first.
List<FloorTable> openChecks(Iterable<FloorTable> tables) {
  final list = [for (final t in tables) if (t.order != null && !t.isMerged) t];
  list.sort((a, b) {
    final ao = a.order!.openedAt;
    final bo = b.order!.openedAt;
    if (ao == null && bo == null) return a.name.compareTo(b.name);
    if (ao == null) return 1;
    if (bo == null) return -1;
    return ao.compareTo(bo);
  });
  return list;
}

/// Grid size (columns, rows) that holds every table in [tables], at least 3 x 2.
/// Tables are placed by cell on the floor setup grid (12 x 8).
(int, int) gridExtent(Iterable<FloorTable> tables) {
  var cols = 3;
  var rows = 2;
  for (final t in tables) {
    final x = t.posX.clamp(0, 11) + 1;
    final y = t.posY.clamp(0, 7) + 1;
    if (x > cols) cols = x;
    if (y > rows) rows = y;
  }
  return (cols, rows);
}
