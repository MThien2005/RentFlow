import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_assignment.dart';
import '../bloc/manager_list_cubit.dart';
import '../widgets/manager_widgets.dart';
import 'manager_form_route.dart';

class ManagerListPage extends StatefulWidget {
  const ManagerListPage({super.key});

  @override
  State<ManagerListPage> createState() => _ManagerListPageState();
}

class _ManagerListPageState extends State<ManagerListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(String route, Object? arguments) async {
    final cubit = context.read<ManagerListCubit>();
    await Navigator.of(context).pushNamed(route, arguments: arguments);
    cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Quản lý viên'),
      bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 4),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Thêm quản lý viên',
        backgroundColor: palette.blue,
        foregroundColor: Colors.white,
        onPressed: () =>
            _open(AppRoutes.managerForm, const ManagerFormRouteArguments()),
        child: const Icon(Icons.add_rounded),
      ),
      body: BlocBuilder<ManagerListCubit, ManagerListState>(
        builder: (context, state) => switch (state) {
          ManagerListLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          ManagerListFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<ManagerListCubit>().load(),
          ),
          ManagerListLoaded() => _content(context, state, palette),
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    ManagerListLoaded state,
    RoomPalette palette,
  ) {
    final cubit = context.read<ManagerListCubit>();
    final theme = Theme.of(context);
    final visible = state.visible;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color),
    );
    return RefreshIndicator(
      color: palette.blue,
      backgroundColor: palette.surface,
      onRefresh: cubit.load,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Phân công và quản lý quyền hạn của quản lý viên.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.secondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (final (label, value, color) in [
                        (
                          'Quản lý viên',
                          state.directory.managers.length,
                          palette.blue,
                        ),
                        (
                          'Đang hoạt động',
                          state.count(ManagerStatus.active),
                          palette.green,
                        ),
                        (
                          'Tạm khóa',
                          state.count(ManagerStatus.suspended),
                          palette.red,
                        ),
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: RoomPanel(
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 6,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    '$value',
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          color: color,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      label,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: palette.secondary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: cubit.search,
                    style: TextStyle(color: palette.text),
                    decoration: InputDecoration(
                      hintText: 'Tìm tên, email, số điện thoại, nhà trọ...',
                      hintStyle: TextStyle(color: palette.muted),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: palette.muted,
                      ),
                      filled: true,
                      fillColor: palette.surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: border(palette.border),
                      enabledBorder: border(palette.border),
                      focusedBorder: border(palette.blue),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OwnerFilterChips<ManagerStatus?>(
                    selected: state.status,
                    onSelected: cubit.filterStatus,
                    options: const [
                      (null, 'Tất cả'),
                      (ManagerStatus.active, 'Đang hoạt động'),
                      (ManagerStatus.pending, 'Chờ kích hoạt'),
                      (ManagerStatus.suspended, 'Tạm khóa'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: RenterMessage(
                        icon: Icons.manage_accounts_outlined,
                        title: state.directory.managers.isEmpty
                            ? 'Chưa có quản lý viên. Nhấn + để thêm.'
                            : 'Không tìm thấy quản lý viên phù hợp.',
                      ),
                    )
                  else
                    for (final manager in visible) ...[
                      OwnerListTile(
                        leading: RenterAvatar(name: manager.fullName),
                        title: manager.fullName,
                        lines: [
                          manager.email,
                          manager.phone.isEmpty
                              ? 'Chưa có số điện thoại'
                              : manager.phone,
                          state.directory.propertyName(manager.propertyId),
                        ],
                        trailing: OwnerPill(
                          label: manager.status.label,
                          color: managerStatusColor(palette, manager.status),
                        ),
                        onTap: () =>
                            _open(AppRoutes.managerDetails, manager.id),
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
