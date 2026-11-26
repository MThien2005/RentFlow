import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../renter/domain/entities/renter_records.dart';
import '../../../../renter/presentation/bloc/renter_list_cubit.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../../dashboard/presentation/widgets/manager_shell_widgets.dart';

class ManagerRenterListPage extends StatefulWidget {
  const ManagerRenterListPage({super.key});

  @override
  State<ManagerRenterListPage> createState() => _ManagerRenterListPageState();
}

class _ManagerRenterListPageState extends State<ManagerRenterListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final cubit = context.read<RenterListCubit>();
    final state = context.watch<RenterListCubit>().state;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Người thuê'),
      bottomNavigationBar: const ManagerBottomNavigation(selectedIndex: 0),
      body: switch (state) {
        RenterListLoading() => Center(
          child: CircularProgressIndicator(color: palette.blue),
        ),
        RenterListFailure(:final message) => RenterMessage(
          icon: Icons.error_outline_rounded,
          title: message,
          actionLabel: 'Thử lại',
          onAction: cubit.load,
        ),
        RenterListLoaded() => RefreshIndicator(
          color: palette.blue,
          onRefresh: cubit.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            children: [
              TextField(
                controller: _search,
                onChanged: cubit.search,
                style: TextStyle(color: palette.text),
                decoration: InputDecoration(
                  hintText: 'Tìm theo tên, số điện thoại',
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
              OwnerFilterChips<RenterStatus?>(
                options: [
                  (null, 'Tất cả (${state.countOf(null)})'),
                  for (final status in RenterStatus.values)
                    (
                      status,
                      '${renterStatusLabel(status)} (${state.countOf(status)})',
                    ),
                ],
                selected: state.status,
                onSelected: cubit.filterByStatus,
              ),
              const SizedBox(height: 14),
              if (state.visible.isEmpty)
                const RenterMessage(
                  icon: Icons.search_off_rounded,
                  title: 'Không có người thuê phù hợp.',
                ),
              for (final renter in state.visible) ...[
                OwnerListTile(
                  leading: RenterAvatar(name: renter.fullName),
                  title: renter.fullName,
                  lines: [renter.phone, renter.roomLabel],
                  trailing: RenterStatusBadge(status: renter.status),
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.managerRenterDetail,
                    arguments: renter.id,
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      },
    );
  }
}
