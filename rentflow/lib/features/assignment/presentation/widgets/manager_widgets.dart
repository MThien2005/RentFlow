import 'package:flutter/material.dart';

import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_assignment.dart';

Color managerStatusColor(RoomPalette palette, ManagerStatus status) =>
    switch (status) {
      ManagerStatus.active => palette.green,
      ManagerStatus.pending => palette.amber,
      ManagerStatus.suspended => palette.red,
      ManagerStatus.revoked => palette.muted,
    };

IconData managerPermissionIcon(ManagerPermission permission) =>
    switch (permission) {
      ManagerPermission.rooms => Icons.bed_rounded,
      ManagerPermission.tenants => Icons.groups_rounded,
      ManagerPermission.contracts => Icons.description_outlined,
      ManagerPermission.bills => Icons.receipt_long_outlined,
      ManagerPermission.maintenance => Icons.build_outlined,
      ManagerPermission.revenue => Icons.bar_chart_rounded,
      ManagerPermission.services => Icons.tune_rounded,
      ManagerPermission.utilityReadings => Icons.electric_meter_rounded,
    };

class ManagerPermissionSwitch extends StatelessWidget {
  const ManagerPermissionSwitch({
    required this.permission,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final ManagerPermission permission;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return MergeSemantics(
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Colors.white,
        activeTrackColor: palette.blue,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        secondary: Icon(managerPermissionIcon(permission), color: palette.blue),
        title: Text(
          permission.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          permission.summary,
          style: theme.textTheme.bodySmall?.copyWith(color: palette.secondary),
        ),
      ),
    );
  }
}

Future<bool> confirmManagerAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Xác nhận',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}
