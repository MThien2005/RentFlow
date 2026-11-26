import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_contract.dart';
import '../bloc/owner_contract_detail_cubit.dart';
import '../widgets/owner_contract_widgets.dart';

class OwnerContractDetailPage extends StatelessWidget {
  const OwnerContractDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Chi tiết hợp đồng'),
      body: BlocBuilder<OwnerContractDetailCubit, OwnerContractDetailState>(
        builder: (context, state) => switch (state) {
          OwnerContractDetailLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerContractDetailFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerContractDetailCubit>().load(),
          ),
          OwnerContractDetailLoaded(:final contract) => _Body(
            contract: contract,
          ),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.contract});

  final OwnerContract contract;

  void _soon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature đang được xây dựng.')));
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = contract.stateAt(DateTime.now());
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OwnerDetailHeader(
                  icon: Icons.description_outlined,
                  title: contract.contractId,
                  subtitle: 'Hợp đồng thuê phòng',
                  badge: OwnerPill(
                    label: ownerContractStateLabel(state),
                    color: ownerContractStateColor(palette, state),
                  ),
                ),
                const SizedBox(height: 20),
                const RenterGroupTitle(
                  icon: Icons.article_outlined,
                  title: 'Thông tin hợp đồng',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.tag_rounded,
                      label: 'Mã hợp đồng',
                      value: contract.contractId,
                    ),
                    RenterInfoRow(
                      icon: Icons.verified_outlined,
                      label: 'Trạng thái',
                      value: ownerContractStateLabel(state),
                      valueColor: ownerContractStateColor(palette, state),
                    ),
                    RenterInfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Người thuê đại diện',
                      value: contract.tenantName,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.home_outlined,
                  title: 'Thông tin thuê',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.meeting_room_outlined,
                      label: 'Phòng',
                      value: contract.roomCode,
                    ),
                    RenterInfoRow(
                      icon: Icons.apartment_rounded,
                      label: 'Nhà trọ',
                      value: contract.propertyName,
                    ),
                    RenterInfoRow(
                      icon: Icons.login_rounded,
                      label: 'Ngày vào ở',
                      value: formatDate(contract.moveInDate),
                    ),
                    RenterInfoRow(
                      icon: Icons.event_busy_outlined,
                      label: 'Ngày kết thúc',
                      value: formatDate(contract.endDate),
                    ),
                    RenterInfoRow(
                      icon: Icons.logout_rounded,
                      label: 'Ngày chuyển đi',
                      value: contract.moveOutDate == null
                          ? 'Chưa chuyển đi'
                          : formatDate(contract.moveOutDate!),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.payments_outlined,
                  title: 'Chi phí',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.attach_money_rounded,
                      label: 'Giá thuê',
                      value: '${formatVnd(contract.monthlyRent)}đ/tháng',
                    ),
                    RenterInfoRow(
                      icon: Icons.savings_outlined,
                      label: 'Tiền đặt cọc',
                      value: '${formatVnd(contract.depositAmount)}đ',
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.draw_outlined,
                  title: 'Thông tin ký kết',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.edit_calendar_outlined,
                      label: 'Ngày ký',
                      value: formatDate(contract.signedAt),
                    ),
                    RenterInfoRow(
                      icon: Icons.badge_outlined,
                      label: 'Người tạo',
                      value: contract.createdByName,
                    ),
                    RenterInfoRow(
                      icon: Icons.schedule_rounded,
                      label: 'Ngày tạo',
                      value: formatDate(contract.createdAt),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.sticky_note_2_outlined,
                  title: 'Ghi chú',
                ),
                RoomPanel(
                  child: Text(
                    (contract.note ?? '').trim().isEmpty
                        ? 'Không có ghi chú.'
                        : contract.note!,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _soon(context, 'Tải hợp đồng'),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Tải hợp đồng'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.text,
                          side: BorderSide(color: palette.blue),
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _soon(context, 'Xem file hợp đồng'),
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Xem file'),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.blue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
