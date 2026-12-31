import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_contract.dart';
import '../bloc/owner_contract_list_cubit.dart';
import '../widgets/owner_contract_widgets.dart';

class OwnerContractListPage extends StatefulWidget {
  const OwnerContractListPage({
    this.bottomNavigationBar = const OwnerBottomNavigation(selectedIndex: 4),
    this.detailRoute = AppRoutes.contractDetails,
    super.key,
  });

  final Widget bottomNavigationBar;
  final String detailRoute;

  @override
  State<OwnerContractListPage> createState() => _OwnerContractListPageState();
}

class _OwnerContractListPageState extends State<OwnerContractListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickProperty(OwnerContractListLoaded state) async {
    final cubit = context.read<OwnerContractListCubit>();
    final selected = await showOwnerPropertyPicker(
      context,
      properties: state.directory.properties,
      selectedId: state.propertyId,
    );
    if (selected != null) {
      cubit.filterByProperty(selected.isEmpty ? null : selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Danh sách hợp đồng'),
      bottomNavigationBar: widget.bottomNavigationBar,
      body: BlocBuilder<OwnerContractListCubit, OwnerContractListState>(
        builder: (context, state) => switch (state) {
          OwnerContractListLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerContractListFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerContractListCubit>().load(),
          ),
          OwnerContractListLoaded() => _content(context, state, palette),
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    OwnerContractListLoaded state,
    RoomPalette palette,
  ) {
    final cubit = context.read<OwnerContractListCubit>();
    final visible = state.visible;
    final now = DateTime.now();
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
                    hint: 'Tìm mã hợp đồng, người thuê, phòng...',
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      selected: state.archivedOnly,
                      avatar: const Icon(Icons.archive_outlined, size: 18),
                      label: const Text('Lịch sử lưu trữ'),
                      onSelected: cubit.showArchived,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OwnerFilterChips<OwnerContractState?>(
                    selected: state.state,
                    onSelected: cubit.filterByState,
                    options: const [
                      (null, 'Tất cả'),
                      (OwnerContractState.active, 'Đang hiệu lực'),
                      (OwnerContractState.expiring, 'Sắp hết hạn'),
                      (OwnerContractState.expired, 'Đã hết hạn'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: RenterMessage(
                        icon: Icons.description_outlined,
                        title: 'Không tìm thấy hợp đồng phù hợp.',
                      ),
                    )
                  else
                    for (final contract in visible) ...[
                      OwnerListTile(
                        leading: RoomPhoto(
                          asset: contract.photoAsset,
                          width: 58,
                          height: 58,
                          borderRadius: 12,
                        ),
                        title: contract.contractId,
                        lines: [
                          '${contract.tenantName} • ${contract.roomCode}',
                          contract.propertyName,
                          ownerContractTerm(contract),
                        ],
                        trailing: OwnerPill(
                          label: contract.archived
                              ? 'Đã lưu trữ'
                              : ownerContractStateLabel(contract.stateAt(now)),
                          color: contract.archived
                              ? palette.secondary
                              : ownerContractStateColor(palette, contract.stateAt(now)),
                        ),
                        onTap: () async {
                          final result = await Navigator.of(context).pushNamed(
                            widget.detailRoute,
                            arguments: contract.contractId,
                          );
                          if (result == true && context.mounted) await cubit.load();
                        },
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
