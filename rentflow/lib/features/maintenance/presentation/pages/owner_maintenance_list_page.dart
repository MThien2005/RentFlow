import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../bloc/owner_maintenance_list_cubit.dart';
import '../widgets/owner_maintenance_widgets.dart';

class OwnerMaintenanceListPage extends StatefulWidget {
  const OwnerMaintenanceListPage({
    this.bottomNavigationBar = const OwnerBottomNavigation(selectedIndex: 4),
    this.detailRoute = AppRoutes.maintenanceDetails,
    super.key,
  });

  final Widget bottomNavigationBar;
  final String detailRoute;

  @override
  State<OwnerMaintenanceListPage> createState() =>
      _OwnerMaintenanceListPageState();
}

class _OwnerMaintenanceListPageState extends State<OwnerMaintenanceListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickProperty(OwnerMaintenanceListLoaded state) async {
    final cubit = context.read<OwnerMaintenanceListCubit>();
    final selected = await showOwnerPropertyPicker(
      context,
      properties: state.directory.properties,
      selectedId: state.propertyId,
    );
    if (selected != null) {
      cubit.filterByProperty(selected.isEmpty ? null : selected);
    }
  }

  Future<void> _open(String requestId) async {
    final cubit = context.read<OwnerMaintenanceListCubit>();
    await Navigator.of(
      context,
    ).pushNamed(widget.detailRoute, arguments: requestId);
    cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Yêu cầu sửa chữa'),
      bottomNavigationBar: widget.bottomNavigationBar,
      body: BlocBuilder<OwnerMaintenanceListCubit, OwnerMaintenanceListState>(
        builder: (context, state) => switch (state) {
          OwnerMaintenanceListLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerMaintenanceListFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerMaintenanceListCubit>().load(),
          ),
          OwnerMaintenanceListLoaded() => _content(context, state, palette),
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    OwnerMaintenanceListLoaded state,
    RoomPalette palette,
  ) {
    final cubit = context.read<OwnerMaintenanceListCubit>();
    final visible = state.visible;
    return RefreshIndicator(
      color: palette.blue,
      backgroundColor: palette.surface,
      onRefresh: cubit.load,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OwnerSearchRow(
                    controller: _search,
                    hint: 'Tìm mã yêu cầu, phòng, người gửi...',
                    filtered: state.propertyId != null,
                    onChanged: cubit.search,
                    onFilter: () => _pickProperty(state),
                  ),
                  if (state.propertyId != null) ...[
                    const SizedBox(height: 10),
                    OwnerPropertyTag(
                      name: state.directory.properties
                          .firstWhere((p) => p.id == state.propertyId)
                          .name,
                      onClear: () => cubit.filterByProperty(null),
                    ),
                  ],
                  const SizedBox(height: 12),
                  OwnerFilterChips<OwnerRepairFilter>(
                    selected: state.filter,
                    onSelected: cubit.setFilter,
                    options: const [
                      (OwnerRepairFilter.all, 'Tất cả'),
                      (OwnerRepairFilter.processing, 'Đang xử lý'),
                      (OwnerRepairFilter.completed, 'Đã hoàn thành'),
                      (OwnerRepairFilter.rejected, 'Đã từ chối'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: RenterMessage(
                        icon: Icons.build_circle_outlined,
                        title: 'Không tìm thấy yêu cầu phù hợp.',
                      ),
                    )
                  else
                    for (final request in visible) ...[
                      OwnerListTile(
                        leading: const OwnerIconTile(
                          icon: Icons.build_circle_outlined,
                        ),
                        title: '${request.code} · ${request.roomCode}',
                        lines: [
                          request.title,
                          '${request.tenantName} • ${formatDate(request.createdAt)}',
                        ],
                        trailing: OwnerPill(
                          label: ownerRepairStatusLabel(request.status),
                          color: ownerRepairStatusColor(
                            palette,
                            request.status,
                          ),
                        ),
                        onTap: () => _open(request.id),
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
