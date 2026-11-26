import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_assignment.dart';
import '../bloc/manager_detail_cubit.dart';
import '../bloc/manager_form_cubit.dart';
import '../widgets/manager_widgets.dart';
import 'manager_form_route.dart';

class ManagerDetailPage extends StatelessWidget {
  const ManagerDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return BlocConsumer<ManagerDetailCubit, ManagerDetailState>(
      listener: (context, state) {
        if (state is ManagerDetailLoaded && state.notice != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.notice!)));
        }
      },
      builder: (context, state) => Scaffold(
        backgroundColor: palette.background,
        appBar: ownerAppBar(context, 'Chi tiết quản lý viên'),
        body: switch (state) {
          ManagerDetailLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          ManagerDetailFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<ManagerDetailCubit>().load(),
          ),
          ManagerDetailLoaded() => _Body(state: state),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state});

  final ManagerDetailLoaded state;

  Future<void> _edit(BuildContext context, ManagerFormMode mode) async {
    final cubit = context.read<ManagerDetailCubit>();
    await Navigator.of(context).pushNamed(
      AppRoutes.managerForm,
      arguments: ManagerFormRouteArguments(
        mode: mode,
        managerId: state.manager.id,
      ),
    );
    cubit.load();
  }

  Future<void> _changeProperty(BuildContext context) async {
    final cubit = context.read<ManagerDetailCubit>();
    final manager = state.manager;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: RoomPalette.of(context).surface,
      showDragHandle: true,
      builder: (context) {
        final palette = RoomPalette.of(context);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final p in state.directory.properties)
                ListTile(
                  title: Text(p.name, style: TextStyle(color: palette.text)),
                  trailing: p.id == manager.propertyId
                      ? Icon(Icons.check_rounded, color: palette.blue)
                      : null,
                  onTap: () => Navigator.of(context).pop(p.id),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || picked == manager.propertyId || !context.mounted) {
      return;
    }
    final name = state.directory.propertyName(picked);
    if (await confirmManagerAction(
      context,
      title: 'Đổi nhà trọ được phân công',
      message: 'Chuyển ${manager.fullName} sang quản lý $name?',
    )) {
      cubit.changeProperty(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    final manager = state.manager;
    final cubit = context.read<ManagerDetailCubit>();
    final suspended = manager.status == ManagerStatus.suspended;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoomPanel(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      RenterAvatar(name: manager.fullName, size: 64),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              manager.fullName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: palette.text,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              manager.email,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.secondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            OwnerPill(
                              label: manager.status.label,
                              color: managerStatusColor(
                                palette,
                                manager.status,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Chỉnh sửa thông tin',
                        onPressed: state.busy
                            ? null
                            : () => _edit(context, ManagerFormMode.editInfo),
                        icon: Icon(Icons.edit_outlined, color: palette.blue),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const RenterGroupTitle(
                  icon: Icons.person_outline_rounded,
                  title: 'Thông tin cá nhân',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.mail_outline_rounded,
                      label: 'Email',
                      value: manager.email,
                    ),
                    RenterInfoRow(
                      icon: Icons.call_outlined,
                      label: 'Số điện thoại',
                      value: manager.phone.isEmpty ? 'Chưa có' : manager.phone,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.apartment_rounded,
                  title: 'Thông tin phân công',
                ),
                RoomPanel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    onTap: state.busy ? null : () => _changeProperty(context),
                    leading: Icon(
                      Icons.home_work_outlined,
                      color: palette.blue,
                    ),
                    title: Text(
                      'Nhà trọ quản lý',
                      style: TextStyle(color: palette.secondary),
                    ),
                    subtitle: Text(
                      state.directory.propertyName(manager.propertyId),
                      style: TextStyle(
                        color: palette.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    trailing: Icon(
                      Icons.swap_horiz_rounded,
                      color: palette.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Expanded(
                      child: RenterGroupTitle(
                        icon: Icons.shield_outlined,
                        title: 'Quyền hạn',
                      ),
                    ),
                    TextButton(
                      onPressed: state.busy
                          ? null
                          : () =>
                                _edit(context, ManagerFormMode.editPermissions),
                      child: const Text('Chỉnh sửa quyền'),
                    ),
                  ],
                ),
                RoomPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    children: [
                      for (final permission in ManagerPermission.values)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              Icon(
                                managerPermissionIcon(permission),
                                color: palette.muted,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  permission.title,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: palette.text,
                                  ),
                                ),
                              ),
                              Icon(
                                manager.permissions.contains(permission)
                                    ? Icons.check_circle_rounded
                                    : Icons.remove_circle_outline_rounded,
                                color: manager.permissions.contains(permission)
                                    ? palette.green
                                    : palette.muted,
                                semanticLabel:
                                    manager.permissions.contains(permission)
                                    ? 'Được cấp'
                                    : 'Không được cấp',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: state.busy
                      ? null
                      : () async {
                          final ok = await confirmManagerAction(
                            context,
                            title: suspended
                                ? 'Kích hoạt lại'
                                : 'Tạm khóa tài khoản',
                            message: suspended
                                ? 'Kích hoạt lại ${manager.fullName}?'
                                : '${manager.fullName} sẽ mất quyền truy cập '
                                      'cho đến khi được kích hoạt lại.',
                          );
                          if (ok) {
                            suspended ? cubit.activate() : cubit.suspend();
                          }
                        },
                  icon: Icon(
                    suspended
                        ? Icons.lock_open_rounded
                        : Icons.lock_outline_rounded,
                  ),
                  label: Text(
                    suspended ? 'Kích hoạt lại' : 'Tạm khóa tài khoản',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: suspended ? palette.green : palette.red,
                    side: BorderSide(
                      color: (suspended ? palette.green : palette.red)
                          .withValues(alpha: .7),
                    ),
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
