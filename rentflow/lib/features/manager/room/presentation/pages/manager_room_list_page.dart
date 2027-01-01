import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/domain/entities/room_records.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../../dashboard/presentation/widgets/manager_shell_widgets.dart';
import '../bloc/manager_room_cubit.dart';

class ManagerRoomListPage extends StatefulWidget {
  const ManagerRoomListPage({required this.propertyName, super.key});

  final String propertyName;

  @override
  State<ManagerRoomListPage> createState() => _ManagerRoomListPageState();
}

class _ManagerRoomListPageState extends State<ManagerRoomListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = context.watch<ManagerRoomCubit>().state;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Phòng'),
      bottomNavigationBar: const ManagerBottomNavigation(selectedIndex: 1),
      body: switch (state) {
        ManagerRoomLoading() => Center(
          child: CircularProgressIndicator(color: palette.blue),
        ),
        ManagerRoomFailure(:final message) => RenterMessage(
          icon: Icons.error_outline_rounded,
          title: message,
          actionLabel: 'Thử lại',
          onAction: () => context.read<ManagerRoomCubit>().load(),
        ),
        ManagerRoomLoaded() => _body(context, state, palette),
      },
    );
  }

  Widget _body(
    BuildContext context,
    ManagerRoomLoaded state,
    RoomPalette palette,
  ) {
    final cubit = context.read<ManagerRoomCubit>();
    final rooms = state.visible;
    return RefreshIndicator(
      color: palette.blue,
      onRefresh: cubit.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Text(
            widget.propertyName,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            onChanged: cubit.search,
            style: TextStyle(color: palette.text),
            decoration: InputDecoration(
              hintText: 'Tìm theo số phòng, người thuê',
              hintStyle: TextStyle(color: palette.muted),
              prefixIcon: Icon(Icons.search_rounded, color: palette.muted),
              filled: true,
              fillColor: palette.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: palette.border),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OwnerFilterChips<RoomStatus?>(
            options: [
              (null, 'Tất cả (${state.countOf(null)})'),
              (
                RoomStatus.occupied,
                'Đang thuê (${state.countOf(RoomStatus.occupied)})',
              ),
              (
                RoomStatus.vacant,
                'Trống (${state.countOf(RoomStatus.vacant)})',
              ),
            ],
            selected: state.status,
            onSelected: cubit.filter,
          ),
          const SizedBox(height: 14),
          if (rooms.isEmpty)
            const RenterMessage(
              icon: Icons.search_off_rounded,
              title: 'Không có phòng phù hợp.',
            ),
          for (final room in rooms) ...[
            OwnerListTile(
              leading: RoomPhoto(asset: room.photoAsset, width: 56, height: 56),
              title: 'Phòng ${room.code}',
              lines: [
                'Tầng ${room.floor} • ${room.areaSqm.toStringAsFixed(0)} m²',
                room.displayedRentVnd == null
                    ? room.displayedRentLabel
                    : '${room.displayedRentLabel}: ${formatVnd(room.displayedRentVnd!)}đ/tháng',
              ],
              trailing: OwnerPill(
                label: room.status == RoomStatus.occupied
                    ? 'Đang thuê'
                    : 'Trống',
                color: room.status == RoomStatus.occupied
                    ? palette.green
                    : palette.amber,
              ),
              onTap: () => Navigator.of(
                context,
              ).pushNamed(AppRoutes.managerRoomDetail, arguments: room.id),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
