import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/permissions.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/auth/session_controller.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/outlets/data/outlets_repository.dart';
import 'package:pos_billing/features/personas/data/admin_api.dart';

import '../data/devices_repository.dart';
import 'register_device_dialog.dart';

/// Settings > Devices. Pick an outlet, then see and register its tablets, KDS, printers.
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  String? _outletId;
  String? _error;

  Future<void> _deactivate(String outletId, Device device) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Deactivate ${device.name}?',
      message: 'This device stops working until you register it again.',
      confirmLabel: 'Deactivate',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _error = null);
    try {
      await ref.read(devicesRepositoryProvider).deactivate(device.id);
      ref.invalidate(devicesListProvider(outletId));
      if (mounted) showAppToast(context, 'Device deactivated');
    } catch (e) {
      if (mounted) setState(() => _error = AdminApiError.from(e).friendly);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = can(ref, Perm.adminSettings, AccessLevel.edit);
    final outlets = ref.watch(outletsListProvider);
    final t = context.tokens;

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: 'Devices and printers', breadcrumb: 'Settings'),
            if (_error != null) ...[
              SizedBox(height: t.spacing.md),
              InlineAlert(message: _error!),
            ],
            SizedBox(height: t.spacing.md),
            Expanded(
              child: outlets.when(
                skipLoadingOnReload: true,
                loading: () => DelayedSkeleton(child: SkeletonList()),
                error: (e, _) => ErrorState(
                  message: AdminApiError.from(e).friendly,
                  onRetry: () => ref.invalidate(outletsListProvider),
                ),
                data: (list) {
                  if (list.isEmpty) {
                    return EmptyState(
                      title: 'No outlets yet',
                      message: 'Create an outlet before you register devices.',
                      icon: Icons.storefront_outlined,
                    );
                  }
                  // Start on the outlet this device is signed in to.
                  final here = ref.read(sessionProvider).session?.outlet.id;
                  final selectedId =
                      list.any((o) => o.id == _outletId)
                          ? _outletId!
                          : list.any((o) => o.id == here)
                              ? here!
                              : list.first.id;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: AppSelect<String>(
                              label: 'Outlet',
                              value: selectedId,
                              items: [for (final o in list) AppSelectItem(o.id, o.name)],
                              onChanged: (v) {
                                if (v != null) setState(() => _outletId = v);
                              },
                            ),
                          ),
                          if (canEdit) ...[
                            SizedBox(width: t.spacing.md),
                            AppButton(
                              label: 'Add device',
                              icon: Icons.add,
                              variant: AppButtonVariant.primary,
                              onPressed: () => showRegisterDeviceDialog(
                                context,
                                outlets: list,
                                initialOutletId: selectedId,
                              ),
                            ),
                          ],
                        ],
                      ),
                      SizedBox(height: t.spacing.md),
                      Expanded(
                        child: _DeviceTable(
                          outletId: selectedId,
                          canEdit: canEdit,
                          onDeactivate: (device) => _deactivate(selectedId, device),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A device counts as online when it checked in within this many minutes.
const kDeviceOnlineMinutes = 5;

enum DeviceHealth { online, offline, never, deactivated }

DeviceHealth deviceHealth(Device d, DateTime now) {
  if (!d.isActive) return DeviceHealth.deactivated;
  final seen = d.lastSeenAt;
  if (seen == null) return DeviceHealth.never;
  return now.difference(seen).inMinutes < kDeviceOnlineMinutes ? DeviceHealth.online : DeviceHealth.offline;
}

/// "now", "14 min ago", "3 h ago", "12 Dec".
String deviceLastSeen(DateTime? at, DateTime now) {
  if (at == null) return 'Never';
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return DateFormat('d MMM').format(at.toLocal());
}

/// Filters above the list, by kind of device.
enum _DeviceFilter { all, tills, screens, printers, attention }

bool _matches(_DeviceFilter f, Device d, DateTime now) => switch (f) {
      _DeviceFilter.all => true,
      _DeviceFilter.tills => d.type == 'POS_TABLET' || d.type == 'PHONE',
      _DeviceFilter.screens => d.type == 'KDS' || d.type == 'TV' || d.type == 'KIOSK',
      _DeviceFilter.printers => d.type == 'PRINTER',
      _DeviceFilter.attention => deviceHealth(d, now) == DeviceHealth.offline,
    };

class _DeviceTable extends ConsumerStatefulWidget {
  const _DeviceTable({required this.outletId, required this.canEdit, required this.onDeactivate});

  final String outletId;
  final bool canEdit;
  final void Function(Device device) onDeactivate;

  @override
  ConsumerState<_DeviceTable> createState() => _DeviceTableState();
}

class _DeviceTableState extends ConsumerState<_DeviceTable> {
  _DeviceFilter _filter = _DeviceFilter.all;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final devices = ref.watch(devicesListProvider(widget.outletId));
    final now = DateTime.now();
    if (devices.isLoading && !devices.hasValue) return DelayedSkeleton(child: SkeletonList());
    if (devices.hasError && !devices.hasValue) {
      return ErrorState(
        message: AdminApiError.from(devices.error!).friendly,
        onRetry: () => ref.invalidate(devicesListProvider(widget.outletId)),
      );
    }
    final all = devices.valueOrNull ?? const <Device>[];
    if (all.isEmpty) {
      return EmptyState(
        title: 'No devices yet',
        message: 'Register a POS tablet, KDS, TV or printer for this outlet.',
        icon: Icons.devices_other_outlined,
      );
    }
    final shown = all.where((d) => _matches(_filter, d, now)).toList();
    final offline = all.where((d) => deviceHealth(d, now) == DeviceHealth.offline).length;
    String label(_DeviceFilter f, String name) {
      final n = all.where((d) => _matches(f, d, now)).length;
      return '$name $n';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${all.length} ${all.length == 1 ? 'device' : 'devices'}${offline > 0 ? ' · $offline offline' : ''}',
          key: const ValueKey('devices-summary'),
          style: TextStyle(color: t.color.content.secondary),
        ),
        SizedBox(height: t.spacing.sm),
        AppSegmentedBar(
          key: const ValueKey('devices-filter'),
          maxWidth: 720,
          minSegmentWidth: 96,
          segments: [
            for (final (f, name) in [
              (_DeviceFilter.all, 'All'),
              (_DeviceFilter.tills, 'Tills'),
              (_DeviceFilter.screens, 'Screens'),
              (_DeviceFilter.printers, 'Printers'),
              (_DeviceFilter.attention, 'Offline'),
            ])
              AppSegment(
                key: ValueKey('devices-filter-${f.name}'),
                label: label(f, name),
                selected: _filter == f,
                onTap: () => setState(() => _filter = f),
              ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        Expanded(
          child: shown.isEmpty
              ? EmptyState(
                  title: _filter == _DeviceFilter.attention ? 'Every device is online' : 'Nothing here',
                  message: 'Pick another filter to see the rest.',
                  icon: Icons.check_circle_outline,
                )
              // AppCard sizes to its content, so the rows go in a plain
              // Column and the page scrolls around the card.
              : SingleChildScrollView(
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < shown.length; i++) ...[
                          if (i > 0) Divider(height: t.borderWidth.hairline, color: t.color.border.subtle),
                          _DeviceRow(
                            device: shown[i],
                            now: now,
                            canEdit: widget.canEdit,
                            onDeactivate: () => widget.onDeactivate(shown[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({required this.device, required this.now, required this.canEdit, required this.onDeactivate});

  final Device device;
  final DateTime now;
  final bool canEdit;
  final VoidCallback onDeactivate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final health = deviceHealth(device, now);
    final (String status, StatusTone tone) = switch (health) {
      DeviceHealth.online => ('Online', StatusTone.success),
      DeviceHealth.offline => ('Offline', StatusTone.danger),
      DeviceHealth.never => ('Not connected yet', StatusTone.neutral),
      DeviceHealth.deactivated => ('Deactivated', StatusTone.neutral),
    };
    // StatusBadge carries the tone's icon, so status never rests on colour alone.
    final badge = StatusBadge(key: ValueKey('device-status-${device.id}'), label: status, tone: tone);
    final seen = deviceLastSeen(device.lastSeenAt, now);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 640;
      final name = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(device.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: t.typography.body.size)),
        Text(
          wide ? deviceTypeLabel(device.type) : '${deviceTypeLabel(device.type)} · $seen',
          style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
        ),
      ]);
      final action = canEdit && device.isActive
          ? AppIconButton(icon: Icons.block, tooltip: 'Deactivate ${device.name}', onPressed: onDeactivate)
          : null;
      return Padding(
        key: ValueKey('device-${device.id}'),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
        child: Row(children: [
          Expanded(flex: 4, child: name),
          if (wide) ...[
            Expanded(flex: 3, child: Align(alignment: Alignment.centerLeft, child: badge)),
            Expanded(flex: 2, child: Text(seen, style: TextStyle(color: t.color.content.secondary))),
          ] else
            badge,
          if (action != null) action else SizedBox(width: wide ? t.spacing.xl : 0),
        ]),
      );
    });
  }
}
