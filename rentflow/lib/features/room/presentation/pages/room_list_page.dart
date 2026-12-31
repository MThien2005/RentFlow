import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/presentation/widgets/rentflow_logo.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../domain/entities/room_records.dart';
import '../bloc/room_cubit.dart';
import '../bloc/room_state.dart';
import '../widgets/room_ui.dart';

class RoomListPage extends StatefulWidget {
  const RoomListPage({this.propertyId, this.vacantOnly = false, super.key});

  final String? propertyId;
  final bool vacantOnly;

  @override
  State<RoomListPage> createState() => _RoomListPageState();
}

class _RoomListPageState extends State<RoomListPage> {
  var _initialFiltersApplied = false;

  @override
  void initState() {
    super.initState();
    if (context.read<RoomCubit>().state is RoomLoaded) {
      _applyInitialFilters();
    }
    context.read<RoomCubit>().load();
  }

  void _applyInitialFilters() {
    if (_initialFiltersApplied) return;
    _initialFiltersApplied = true;
    final cubit = context.read<RoomCubit>();
    cubit.search('');
    cubit.filterByProperty(widget.propertyId);
    cubit.filterByStatus(widget.vacantOnly ? RoomStatus.vacant : null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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
          child: BlocListener<RoomCubit, RoomState>(
            listener: (context, state) {
              if (state is RoomLoaded) _applyInitialFilters();
            },
            child: BlocBuilder<RoomCubit, RoomState>(
              builder: (context, state) => switch (state) {
                RoomLoading() => Center(
                  child: CircularProgressIndicator(
                    color: RoomPalette.of(context).blue,
                  ),
                ),
                RoomFailure(:final message) => _LoadFailure(message: message),
                RoomLoaded(
                  :final inventory,
                  :final visibleRooms,
                  :final roomsInSelectedProperty,
                ) =>
                  _RoomListContent(
                    inventory: inventory,
                    visibleRooms: visibleRooms,
                    statisticsRooms: roomsInSelectedProperty,
                    propertyId: widget.propertyId,
                  ),
              },
            ),
          ),
        ),
        bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 2),
      ),
    );
  }
}

class _RoomListContent extends StatelessWidget {
  const _RoomListContent({
    required this.inventory,
    required this.visibleRooms,
    required this.statisticsRooms,
    required this.propertyId,
  });

  final RoomInventory inventory;
  final List<RoomRecord> visibleRooms;
  final List<RoomRecord> statisticsRooms;
  final String? propertyId;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: RoomPalette.of(context).blue,
      backgroundColor: RoomPalette.of(context).surface,
      onRefresh: () => context.read<RoomCubit>().load(),
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: _RoomsHeader(
              onNotifications: () =>
                  Navigator.of(context).pushNamed(AppRoutes.notifications),
              onProfile: () =>
                  Navigator.of(context).pushNamed(AppRoutes.profile),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SearchAndFilter(inventory: inventory),
                      const SizedBox(height: 15),
                      _RoomStats(
                        statistics: inventory.statisticsFor(statisticsRooms),
                        maintenanceCount: statisticsRooms
                            .where(
                              (room) => room.status == RoomStatus.maintenance,
                            )
                            .length,
                        businessDataAvailable: inventory.businessDataAvailable,
                      ),
                      const SizedBox(height: 23),
                      _RoomList(
                        inventory: inventory,
                        onAdd: () => _addRoom(context),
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

  Future<void> _addRoom(BuildContext context) async {
    final state = context.read<RoomCubit>().state;
    final selectedPropertyId =
        propertyId ?? (state is RoomLoaded ? state.propertyFilter : null);
    final properties = selectedPropertyId == null
        ? inventory.properties
        : inventory.properties
              .where((property) => property.id == selectedPropertyId)
              .toList();
    if (properties.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không tìm thấy nhà trọ đã chọn.')),
      );
      return;
    }
    await Navigator.of(
      context,
    ).pushNamed(AppRoutes.roomAdd, arguments: selectedPropertyId);
  }
}

class _RoomsHeader extends StatelessWidget {
  const _RoomsHeader({required this.onNotifications, required this.onProfile});

  final VoidCallback onNotifications;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, topInset + 7, 18, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const RentFlowLogo(size: 38),
              const Spacer(),
              _HeaderIconButton(
                label: 'Thông báo',
                onPressed: onNotifications,
                child: Icon(
                  Icons.notifications_none_rounded,
                  color: RoomPalette.of(context).text,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Tài khoản',
                child: Material(
                  color: RoomPalette.of(context).blue,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: onProfile,
                    customBorder: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: 44,
                      child: Icon(
                        Icons.person_rounded,
                        color: RoomPalette.of(context).text,
                        size: 27,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Quản lý phòng trọ',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: RoomPalette.of(context).text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Danh sách phòng, tình trạng thuê và thông tin liên quan',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: RoomPalette.of(context).secondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.label,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Material(
        color: RoomPalette.of(context).surfaceRaised,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox.square(dimension: 44, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _SearchAndFilter extends StatelessWidget {
  const _SearchAndFilter({required this.inventory});

  final RoomInventory inventory;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<RoomCubit>().state;
    final loaded = state is RoomLoaded ? state : null;
    final activeFilter =
        loaded?.propertyFilter != null || loaded?.statusFilter != null;

    return Column(
      children: [
        Row(
          children: [
            const Expanded(child: _RoomSearchField()),
            const SizedBox(width: 9),
            Material(
              color: RoomPalette.of(context).surface,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                onTap: () => _showFilters(context, loaded),
                borderRadius: BorderRadius.circular(13),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: activeFilter
                          ? RoomPalette.of(context).blue
                          : RoomPalette.of(context).border,
                    ),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    color: activeFilter
                        ? RoomPalette.of(context).blue
                        : RoomPalette.of(context).secondary,
                    size: 21,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (loaded?.hasFilters ?? false) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: context.read<RoomCubit>().clearFilters,
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text('Xóa bộ lọc'),
              style: TextButton.styleFrom(
                foregroundColor: RoomPalette.of(context).cyan,
                minimumSize: const Size(44, 36),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _showFilters(BuildContext context, RoomLoaded? loaded) async {
    if (loaded == null) return;
    var propertyId = loaded.propertyFilter;
    var status = loaded.statusFilter;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: RoomPalette.of(context).surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: RoomPalette.of(context).border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const RoomSectionTitle('Bộ lọc phòng'),
                const SizedBox(height: 16),
                Text(
                  'Nhà trọ',
                  style: TextStyle(color: RoomPalette.of(context).secondary),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: propertyId,
                  dropdownColor: RoomPalette.of(context).surfaceRaised,
                  decoration: _filterDecoration(context),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tất cả nhà trọ'),
                    ),
                    for (final property in inventory.properties)
                      DropdownMenuItem(
                        value: property.id,
                        child: Text(property.name),
                      ),
                  ],
                  onChanged: (value) => setSheetState(() => propertyId = value),
                ),
                const SizedBox(height: 16),
                Text(
                  'Trạng thái phòng',
                  style: TextStyle(color: RoomPalette.of(context).secondary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    _FilterChoice(
                      label: 'Tất cả',
                      selected: status == null,
                      onTap: () => setSheetState(() => status = null),
                    ),
                    _FilterChoice(
                      label: 'Đang thuê',
                      selected: status == RoomStatus.occupied,
                      onTap: () =>
                          setSheetState(() => status = RoomStatus.occupied),
                    ),
                    _FilterChoice(
                      label: 'Trống',
                      selected: status == RoomStatus.vacant,
                      onTap: () =>
                          setSheetState(() => status = RoomStatus.vacant),
                    ),
                  ],
                ),
                const SizedBox(height: 23),
                FilledButton(
                  onPressed: () {
                    final cubit = context.read<RoomCubit>();
                    cubit.filterByProperty(propertyId);
                    cubit.filterByStatus(status);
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

  InputDecoration _filterDecoration(BuildContext context) => InputDecoration(
    filled: true,
    fillColor: RoomPalette.of(context).background,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: RoomPalette.of(context).border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: RoomPalette.of(context).border),
    ),
  );
}

class _RoomSearchField extends StatefulWidget {
  const _RoomSearchField();

  @override
  State<_RoomSearchField> createState() => _RoomSearchFieldState();
}

class _RoomSearchFieldState extends State<_RoomSearchField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final state = context.read<RoomCubit>().state;
    _controller = TextEditingController(
      text: state is RoomLoaded ? state.searchQuery : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<RoomCubit, RoomState>(
      listener: (context, state) {
        if (state is RoomLoaded && _controller.text != state.searchQuery) {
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
          onChanged: context.read<RoomCubit>().search,
          style: TextStyle(color: RoomPalette.of(context).text),
          decoration: InputDecoration(
            hintText: 'Tìm theo mã phòng hoặc ghi chú...',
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

class _FilterChoice extends StatelessWidget {
  const _FilterChoice({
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

class _RoomStats extends StatelessWidget {
  const _RoomStats({
    required this.statistics,
    required this.maintenanceCount,
    required this.businessDataAvailable,
  });

  final RoomStatistics statistics;
  final int maintenanceCount;
  final bool businessDataAvailable;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _Metric(
        'Tổng phòng',
        statistics.totalRooms,
        Icons.bed_rounded,
        RoomPalette.of(context).blue,
      ),
      _Metric(
        'Đang thuê',
        statistics.occupiedRooms,
        Icons.groups_rounded,
        RoomPalette.of(context).green,
      ),
      _Metric(
        'Phòng trống',
        statistics.vacantRooms,
        Icons.bed_outlined,
        RoomPalette.of(context).amber,
      ),
      _Metric(
        'Bảo trì',
        maintenanceCount,
        Icons.build_rounded,
        RoomPalette.of(context).amber,
      ),
      if (businessDataAvailable)
        _Metric(
          'Yêu cầu sửa chữa',
          statistics.openRepairCount,
          Icons.warning_rounded,
          RoomPalette.of(context).red,
        ),
    ];

    return GridView.builder(
      itemCount: metrics.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        mainAxisExtent: 72,
      ),
      itemBuilder: (context, index) => _MetricTile(metric: metrics[index]),
    );
  }
}

class _Metric {
  const _Metric(this.label, this.value, this.icon, this.color);

  final String label;
  final int value;
  final IconData icon;
  final Color color;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric});

  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: RoomPalette.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RoomPalette.of(context).border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: metric.color.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(metric.icon, color: metric.color, size: 21),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${metric.value}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: RoomPalette.of(context).text,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  metric.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: RoomPalette.of(context).secondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomList extends StatelessWidget {
  const _RoomList({required this.inventory, required this.onAdd});

  final RoomInventory inventory;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<RoomCubit>().state;
    final loaded = state is RoomLoaded ? state : null;
    final rooms = loaded?.visibleRooms ?? inventory.rooms;
    final properties = {
      for (final property in inventory.properties) property.id: property,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Danh sách phòng (${rooms.length})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 19),
              label: const Text('Thêm phòng'),
              style: FilledButton.styleFrom(
                backgroundColor: RoomPalette.of(context).blue,
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        if (rooms.isEmpty)
          RoomPanel(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                loaded?.hasFilters == true
                    ? 'Không tìm thấy phòng phù hợp với bộ lọc.'
                    : inventory.properties.isEmpty
                    ? 'Hãy thêm nhà trọ trước khi thêm phòng.'
                    : 'Chưa có phòng trọ. Nhấn Thêm phòng để bắt đầu.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: RoomPalette.of(context).secondary,
                ),
              ),
            ),
          )
        else
          for (final room in rooms) ...[
            _RoomListTile(
              room: room,
              property: properties[room.propertyId]!,
              onTap: () => Navigator.of(
                context,
              ).pushNamed(AppRoutes.roomDetails, arguments: room.id),
              onEdit: () => _editRoom(context, room),
            ),
            const SizedBox(height: 9),
          ],
      ],
    );
  }

  Future<void> _editRoom(BuildContext context, RoomRecord room) async {
    await Navigator.of(context).pushNamed(
      AppRoutes.roomEdit,
      arguments: RoomFormRouteArguments(roomId: room.id),
    );
  }
}

class _RoomListTile extends StatelessWidget {
  const _RoomListTile({
    required this.room,
    required this.property,
    required this.onTap,
    required this.onEdit,
  });

  final RoomRecord room;
  final PropertyRecord property;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RoomPalette.of(context).surface,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          constraints: const BoxConstraints(minHeight: 91),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: RoomPalette.of(context).border),
          ),
          child: Row(
            children: [
              RoomPhoto(
                asset: room.photoAsset,
                width: 72,
                height: 72,
                borderRadius: 11,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      room.code,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: RoomPalette.of(context).text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${property.name}  ·  ${room.areaSqm} m²',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: RoomPalette.of(context).secondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      room.displayedRentVnd == null
                          ? room.displayedRentLabel
                          : '${room.displayedRentLabel}: ${formatVnd(room.displayedRentVnd!)} đ/tháng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: RoomPalette.of(context).secondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  RoomStatusBadge(status: room.status),
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: PopupMenuButton<String>(
                      tooltip: 'Thao tác phòng',
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: RoomPalette.of(context).secondary,
                        size: 21,
                      ),
                      color: RoomPalette.of(context).surfaceRaised,
                      onSelected: (value) {
                        if (value == 'edit') onEdit();
                        if (value == 'details') onTap();
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'details',
                          child: Text('Xem chi tiết'),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Text('Chỉnh sửa phòng'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, color: RoomPalette.of(context).red),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.read<RoomCubit>().load(),
            child: const Text('Tải lại'),
          ),
        ],
      ),
    ),
  );
}
