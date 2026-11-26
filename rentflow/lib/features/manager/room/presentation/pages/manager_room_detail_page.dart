import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../maintenance/presentation/widgets/owner_maintenance_widgets.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/domain/entities/room_records.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../../dashboard/domain/entities/manager_access.dart';
import '../bloc/manager_room_cubit.dart';

class ManagerRoomDetailPage extends StatelessWidget {
  const ManagerRoomDetailPage({
    required this.roomId,
    required this.access,
    super.key,
  });

  final String roomId;
  final ManagerAccess access;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = context.watch<ManagerRoomDetailCubit>().state;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Chi tiết phòng'),
      body: switch (state) {
        ManagerRoomDetailLoading() => Center(
          child: CircularProgressIndicator(color: palette.blue),
        ),
        ManagerRoomDetailFailure(:final message) => RenterMessage(
          icon: Icons.error_outline_rounded,
          title: message,
          actionLabel: 'Thử lại',
          onAction: () => context.read<ManagerRoomDetailCubit>().load(roomId),
        ),
        ManagerRoomDetailLoaded(:final detail) => _body(
          context,
          detail,
          palette,
        ),
      },
    );
  }

  Widget _body(BuildContext context, RoomDetail detail, RoomPalette palette) {
    final room = detail.room;
    final tenant = detail.tenant;
    final contract = detail.contract;
    final occupied = room.status == RoomStatus.occupied;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        RoomPhoto(asset: room.photoAsset, width: double.infinity, height: 180),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                'Phòng ${room.code}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            OwnerPill(
              label: occupied ? 'Đang thuê' : 'Trống',
              color: occupied ? palette.green : palette.amber,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          detail.property.name,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 16),
        RenterInfoGroup(
          rows: [
            RenterInfoRow(
              icon: Icons.layers_outlined,
              label: 'Tầng',
              value: '${room.floor}',
            ),
            RenterInfoRow(
              icon: Icons.square_foot_rounded,
              label: 'Diện tích',
              value: '${room.areaSqm.toStringAsFixed(0)} m²',
            ),
            RenterInfoRow(
              icon: Icons.payments_outlined,
              label: 'Giá thuê',
              value: '${formatVnd(room.rentVnd)}đ/tháng',
            ),
          ],
        ),
        if (tenant != null && access.can(ManagerPermission.tenants)) ...[
          const SizedBox(height: 16),
          const RenterGroupTitle(
            icon: Icons.person_outline_rounded,
            title: 'Người thuê',
          ),
          RenterInfoGroup(
            rows: [
              RenterInfoRow(
                icon: Icons.person_outline_rounded,
                label: 'Họ tên',
                value: tenant.fullName,
                onTap: () => Navigator.of(context).pushNamed(
                  AppRoutes.managerRenterDetail,
                  arguments: tenant.id,
                ),
              ),
              RenterInfoRow(
                icon: Icons.phone_outlined,
                label: 'Điện thoại',
                value: tenant.phone,
              ),
            ],
          ),
        ],
        if (contract != null && access.can(ManagerPermission.contracts)) ...[
          const SizedBox(height: 16),
          const RenterGroupTitle(
            icon: Icons.description_outlined,
            title: 'Hợp đồng',
          ),
          RenterInfoGroup(
            rows: [
              RenterInfoRow(
                icon: Icons.tag_rounded,
                label: 'Mã hợp đồng',
                value: contract.id.toUpperCase(),
                onTap: () => Navigator.of(context).pushNamed(
                  AppRoutes.managerContractDetail,
                  arguments: contract.id,
                ),
              ),
              RenterInfoRow(
                icon: Icons.event_outlined,
                label: 'Hết hạn',
                value: formatDate(contract.endDate),
              ),
            ],
          ),
        ],
        if (detail.repairRequests.isNotEmpty &&
            access.can(ManagerPermission.maintenance)) ...[
          const SizedBox(height: 16),
          const RenterGroupTitle(
            icon: Icons.build_outlined,
            title: 'Yêu cầu sửa chữa',
          ),
          RenterInfoGroup(
            rows: [
              for (final request in detail.repairRequests)
                RenterInfoRow(
                  icon: Icons.build_outlined,
                  label: request.title,
                  value: formatDate(request.createdAt),
                  suffix: ownerRepairStatusLabel(request.status),
                  suffixColor: ownerRepairStatusColor(palette, request.status),
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.managerMaintenanceDetail,
                    arguments: request.id,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
