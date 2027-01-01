import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../auth/presentation/widgets/rentflow_logo.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/presentation/bloc/room_cubit.dart';
import '../../../room/presentation/bloc/room_state.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/property_portfolio.dart';
import '../../domain/repositories/property_repository.dart';
import '../bloc/property_cubit.dart';
import '../bloc/property_state.dart';
import '../widgets/property_editor_dialog.dart';
import '../widgets/property_ui.dart';

class PropertyManagementPage extends StatelessWidget {
  const PropertyManagementPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: RoomPalette.of(context).background,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: RoomPalette.of(context).background,
        body: SafeArea(
          top: false,
          child: BlocBuilder<PropertyCubit, PropertyState>(
            builder: (context, state) => switch (state) {
              PropertyLoading() => Center(
                child: CircularProgressIndicator(
                  color: RoomPalette.of(context).blue,
                ),
              ),
              PropertyFailure(:final message) => _PropertyLoadFailure(
                message: message,
              ),
              PropertyLoaded() => _PropertyListContent(state: state),
            },
          ),
        ),
        bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 1),
      ),
    );
  }
}

class _PropertyListContent extends StatelessWidget {
  const _PropertyListContent({required this.state});

  final PropertyLoaded state;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: RoomPalette.of(context).blue,
      backgroundColor: RoomPalette.of(context).surface,
      onRefresh: () async {
        await Future.wait([
          context.read<PropertyCubit>().load(),
          context.read<RoomCubit>().load(),
        ]);
      },
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(child: _PropertyHeader()),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(17, 8, 17, 28),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PropertySearchAndFilter(state: state),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: PropertyMetricTile(
                              label: 'Tổng nhà trọ',
                              value:
                                  state.portfolio.inventory.properties.length,
                              icon: Icons.apartment_rounded,
                              color: RoomPalette.of(context).blue,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: PropertyMetricTile(
                              label: 'Đang hoạt động',
                              value: state.portfolio.activePropertyCount,
                              icon: Icons.check_circle_outline_rounded,
                              color: RoomPalette.of(context).green,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: PropertyMetricTile(
                              label: 'Ngừng hoạt động',
                              value: state.portfolio.inactivePropertyCount,
                              icon: Icons.pause_circle_outline_rounded,
                              color: RoomPalette.of(context).amber,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Danh sách nhà trọ (${state.visibleProperties.length})',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: RoomPalette.of(context).text,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: state.submitting
                                ? null
                                : () => _editProperty(context),
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: Text(
                              state.submitting ? 'Đang lưu...' : 'Thêm nhà trọ',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: RoomPalette.of(context).blue,
                              minimumSize: const Size(48, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      if (state.visibleProperties.isEmpty)
                        RoomPanel(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              state.portfolio.inventory.properties.isEmpty
                                  ? 'Bạn chưa có nhà trọ nào. Hãy thêm nhà trọ đầu tiên để bắt đầu quản lý.'
                                  : 'Không tìm thấy nhà trọ phù hợp.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: RoomPalette.of(context).secondary,
                              ),
                            ),
                          ),
                        )
                      else
                        BlocBuilder<RoomCubit, RoomState>(
                          builder: (context, roomState) {
                            final inventory = roomState is RoomLoaded
                                ? roomState.inventory
                                : null;
                            final propertyIds = inventory?.properties
                                .map((property) => property.id)
                                .toSet();
                            final missingProperty =
                                inventory != null &&
                                state.visibleProperties.any(
                                  (summary) => !propertyIds!.contains(
                                    summary.property.id,
                                  ),
                                );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (roomState is RoomFailure || missingProperty)
                                  RoomPanel(
                                    child: Column(
                                      children: [
                                        Text(
                                          roomState is RoomFailure
                                              ? roomState.message
                                              : 'Không thể tải số phòng của một số nhà trọ.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: RoomPalette.of(
                                              context,
                                            ).secondary,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              context.read<RoomCubit>().load(),
                                          child: const Text('Thử lại'),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (roomState is RoomFailure || missingProperty)
                                  const SizedBox(height: 9),
                                for (final summary
                                    in state.visibleProperties) ...[
                                  _PropertyCard(
                                    summary: summary,
                                    roomSummary:
                                        inventory != null &&
                                            propertyIds!.contains(
                                              summary.property.id,
                                            )
                                        ? PropertyPortfolio(
                                            inventory,
                                          ).summaryFor(summary.property)
                                        : null,
                                    roomLoading: roomState is RoomLoading,
                                    submitting: state.submitting,
                                    onEdit: () => _editProperty(
                                      context,
                                      property: summary.property,
                                    ),
                                    onDelete: () =>
                                        _deleteProperty(context, summary),
                                  ),
                                  const SizedBox(height: 9),
                                ],
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editProperty(
    BuildContext context, {
    PropertyRecord? property,
  }) async {
    final form = await showDialog<PropertyFormData>(
      context: context,
      builder: (_) => PropertyEditorDialog(property: property),
    );
    if (form == null || !context.mounted) return;
    try {
      final cubit = context.read<PropertyCubit>();
      if (property == null) {
        final ownerId = context.read<AuthCubit>().currentUser?.id;
        if (ownerId == null) {
          throw StateError(
            'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
          );
        }
        await cubit.addProperty(
          name: form.name,
          address: form.address,
          ownerId: ownerId,
          floorCount: form.floorCount,
          status: form.status,
        );
        if (!context.mounted) return;
        context.read<RoomCubit>().load();
      } else {
        await cubit.updateProperty(
          property.copyWith(
            name: form.name,
            address: form.address,
            floorCount: form.floorCount,
            status: form.status,
          ),
        );
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${property == null ? 'Đã thêm ${form.name}.' : 'Đã cập nhật ${form.name}.'}'
            '${form.hasUnstoredImage ? ' Ảnh chưa được lưu.' : ''}',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  Future<void> _deleteProperty(
    BuildContext context,
    PropertySummary summary,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: RoomPalette.of(context).surface,
        title: const Text('Xóa hoặc lưu trữ nhà trọ?'),
        content: Text(
          'RentFlow sẽ xóa ${summary.property.name} vĩnh viễn nếu chưa có dữ liệu phụ thuộc. '
          'Nếu đã có phòng hoặc lịch sử, nhà trọ sẽ được lưu trữ và không dùng cho nghiệp vụ mới. '
          'Hợp đồng đang hiệu lực, hóa đơn chưa thanh toán hoặc phân công Manager sẽ chặn thao tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: RoomPalette.of(context).red,
            ),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final action = await context.read<PropertyCubit>().deleteProperty(
        summary.property.id,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == PropertyRemovalAction.archived
                ? 'Đã lưu trữ nhà trọ; lịch sử được giữ nguyên.'
                : 'Đã xóa nhà trọ chưa phát sinh lịch sử.',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  void _showError(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
    );
  }
}

class _PropertyHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final userName = context.select<AuthCubit, String?>(
      (cubit) => cubit.currentUser?.displayName,
    );
    final topInset = MediaQuery.paddingOf(context).top;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final logoSize = compact ? 30.0 : 38.0;
    final horizontalInset = compact ? 12.0 : 19.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalInset,
        topInset + 7,
        compact ? 12 : 18,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              RentFlowLogo(size: logoSize),
              const Spacer(),
              _HeaderAction(
                label: 'Thông báo',
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.notifications),
                icon: Icons.notifications_none_rounded,
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Tài khoản',
                child: Material(
                  color: RoomPalette.of(context).blue,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.profile),
                    customBorder: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: Text(
                          userName == null || userName.isEmpty
                              ? 'O'
                              : userName.characters.first.toUpperCase(),
                          style: TextStyle(
                            color: RoomPalette.of(context).text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            'Quản lý nhà trọ',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: RoomPalette.of(context).text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Danh sách nhà trọ, tình trạng hoạt động và hiệu suất',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: RoomPalette.of(context).secondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _PropertySearchAndFilter extends StatelessWidget {
  const _PropertySearchAndFilter({required this.state});

  final PropertyLoaded state;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: _PropertySearchField()),
        const SizedBox(width: 9),
        Material(
          color: RoomPalette.of(context).surface,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            onTap: () => _showStatusFilter(context),
            borderRadius: BorderRadius.circular(13),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: state.statusFilter == null
                      ? RoomPalette.of(context).border
                      : RoomPalette.of(context).blue,
                ),
              ),
              child: Icon(
                Icons.tune_rounded,
                color: state.statusFilter == null
                    ? RoomPalette.of(context).secondary
                    : RoomPalette.of(context).blue,
                size: 21,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showStatusFilter(BuildContext context) async {
    var status = state.statusFilter;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: RoomPalette.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const RoomSectionTitle('Trạng thái nhà trọ'),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatusChoice(
                      label: 'Tất cả',
                      selected: status == null,
                      onTap: () => setState(() => status = null),
                    ),
                    _StatusChoice(
                      label: 'Đang hoạt động',
                      selected: status == PropertyStatus.active,
                      onTap: () =>
                          setState(() => status = PropertyStatus.active),
                    ),
                    _StatusChoice(
                      label: 'Ngừng hoạt động',
                      selected: status == PropertyStatus.inactive,
                      onTap: () =>
                          setState(() => status = PropertyStatus.inactive),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () {
                    context.read<PropertyCubit>().filterByStatus(status);
                    Navigator.pop(sheetContext);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: RoomPalette.of(context).blue,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Áp dụng bộ lọc'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PropertySearchField extends StatefulWidget {
  const _PropertySearchField();

  @override
  State<_PropertySearchField> createState() => _PropertySearchFieldState();
}

class _PropertySearchFieldState extends State<_PropertySearchField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final state = context.read<PropertyCubit>().state;
    _controller = TextEditingController(
      text: state is PropertyLoaded ? state.searchQuery : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<PropertyCubit, PropertyState>(
      listener: (context, state) {
        if (state is PropertyLoaded && _controller.text != state.searchQuery) {
          _controller.value = TextEditingValue(
            text: state.searchQuery,
            selection: TextSelection.collapsed(
              offset: state.searchQuery.length,
            ),
          );
        }
      },
      child: SizedBox(
        height: 48,
        child: TextField(
          controller: _controller,
          onChanged: context.read<PropertyCubit>().search,
          style: TextStyle(color: RoomPalette.of(context).text),
          decoration: InputDecoration(
            hintText: 'Tìm tên nhà trọ, địa chỉ...',
            hintStyle: TextStyle(
              color: RoomPalette.of(context).muted,
              fontSize: 13,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: RoomPalette.of(context).secondary,
              size: 21,
            ),
            filled: true,
            fillColor: RoomPalette.of(context).surface,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: RoomPalette.of(context).border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: RoomPalette.of(context).blue),
            ),
          ),
        ),
      ),
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({
    required this.summary,
    required this.roomSummary,
    required this.roomLoading,
    required this.submitting,
    required this.onEdit,
    required this.onDelete,
  });

  final PropertySummary summary;
  final PropertySummary? roomSummary;
  final bool roomLoading;
  final bool submitting;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final property = summary.property;
    return Container(
      decoration: BoxDecoration(
        color: RoomPalette.of(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RoomPalette.of(context).border),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(
                context,
              ).pushNamed(AppRoutes.houseDetails, arguments: property.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PropertyPhoto(
                      asset: property.photoAssets.firstOrNull ?? '',
                      width: 74,
                      height: 78,
                      borderRadius: 11,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final name = Text(
                                'Nhà trọ ${property.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: RoomPalette.of(context).text,
                                      fontWeight: FontWeight.w700,
                                    ),
                              );
                              final status = PropertyStatusBadge(
                                status: property.status,
                              );
                              if (constraints.maxWidth < 220) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    name,
                                    const SizedBox(height: 4),
                                    status,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: name),
                                  const SizedBox(width: 5),
                                  status,
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 15,
                                color: RoomPalette.of(context).secondary,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  property.address,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: RoomPalette.of(
                                          context,
                                        ).secondary,
                                      ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: RoomPalette.of(context).secondary,
                                size: 20,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (roomSummary case final rooms?)
                            Wrap(
                              spacing: 10,
                              runSpacing: 3,
                              children: [
                                _CompactCount(
                                  icon: Icons.bed_outlined,
                                  text: '${rooms.totalRooms} phòng',
                                ),
                                _CompactCount(
                                  icon: Icons.person_outline_rounded,
                                  text: '${rooms.occupiedRooms} thuê',
                                ),
                                _CompactCount(
                                  icon: Icons.meeting_room_outlined,
                                  text: '${rooms.vacantRooms} trống',
                                ),
                              ],
                            )
                          else
                            Text(
                              roomLoading
                                  ? 'Đang tải số phòng...'
                                  : 'Chưa tải được số phòng',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: RoomPalette.of(context).secondary,
                                  ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            enabled: !submitting,
            tooltip: 'Thao tác nhà trọ',
            onSelected: (action) {
              if (action == 'edit') onEdit();
              if (action == 'delete') onDelete();
            },
            color: RoomPalette.of(context).surfaceRaised,
            icon: Icon(
              Icons.more_vert_rounded,
              color: RoomPalette.of(context).secondary,
              size: 20,
            ),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Chỉnh sửa'),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline_rounded),
                  title: Text('Xóa nhà trọ'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactCount extends StatelessWidget {
  const _CompactCount({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: RoomPalette.of(context).secondary),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: RoomPalette.of(context).secondary,
          ),
        ),
      ],
    );
  }
}

class _StatusChoice extends StatelessWidget {
  const _StatusChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: RoomPalette.of(context).blue.withValues(alpha: .24),
      backgroundColor: RoomPalette.of(context).background,
      side: BorderSide(
        color: selected
            ? RoomPalette.of(context).blue
            : RoomPalette.of(context).border,
      ),
      labelStyle: TextStyle(
        color: selected
            ? RoomPalette.of(context).text
            : RoomPalette.of(context).secondary,
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.label,
    required this.onPressed,
    required this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        backgroundColor: RoomPalette.of(context).surface,
        foregroundColor: RoomPalette.of(context).text,
      ),
      icon: Icon(icon, size: 21),
    );
  }
}

class _PropertyLoadFailure extends StatelessWidget {
  const _PropertyLoadFailure({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.read<PropertyCubit>().load(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}
