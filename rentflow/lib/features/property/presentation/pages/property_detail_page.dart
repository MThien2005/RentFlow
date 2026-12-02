import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../room/presentation/bloc/room_cubit.dart';
import '../../../room/presentation/bloc/room_state.dart';
import '../../../room/presentation/widgets/room_editor_dialog.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/property_portfolio.dart';
import '../bloc/property_cubit.dart';
import '../bloc/property_state.dart';
import '../widgets/property_editor_dialog.dart';
import '../widgets/property_ui.dart';

class PropertyDetailPage extends StatefulWidget {
  const PropertyDetailPage({required this.propertyId, super.key});

  final String propertyId;

  @override
  State<PropertyDetailPage> createState() => _PropertyDetailPageState();
}

class _PropertyDetailPageState extends State<PropertyDetailPage> {
  late Future<PropertyDetail?> _detailFuture;
  var _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _detailFuture = context.read<PropertyCubit>().getPropertyDetail(
      widget.propertyId,
    );
  }

  void _reload() {
    setState(() {
      _detailFuture = context.read<PropertyCubit>().getPropertyDetail(
        widget.propertyId,
      );
    });
  }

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
          bottom: false,
          child: Column(
            children: [
              _PropertyDetailHeader(
                onBack: () => Navigator.of(context).maybePop(),
                onMenu: _showMenu,
              ),
              Expanded(
                child: FutureBuilder<PropertyDetail?>(
                  future: _detailFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return Center(
                        child: CircularProgressIndicator(
                          color: RoomPalette.of(context).blue,
                        ),
                      );
                    }
                    final detail = snapshot.data;
                    if (snapshot.hasError || detail == null) {
                      return _PropertyDetailError(
                        onBack: () => Navigator.of(context).maybePop(),
                        onRetry: _reload,
                      );
                    }
                    if (!detail.businessDataAvailable) {
                      final property = detail.summary.property;
                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _PropertyIdentity(detail: detail),
                            const SizedBox(height: 16),
                            RoomPanel(
                              child: Column(
                                children: [
                                  PropertyDetailLine(
                                    icon: Icons.notes_outlined,
                                    label: 'Mô tả',
                                    value: property.note?.isNotEmpty == true
                                        ? property.note!
                                        : 'Chưa cập nhật',
                                  ),
                                  PropertyDetailLine(
                                    icon: Icons.layers_outlined,
                                    label: 'Số tầng',
                                    value: property.floorCount == null
                                        ? 'Chưa cập nhật'
                                        : '${property.floorCount} tầng',
                                  ),
                                  PropertyDetailLine(
                                    icon: Icons.calendar_month_outlined,
                                    label: 'Ngày tạo',
                                    value: property.createdAt == null
                                        ? 'Chưa cập nhật'
                                        : formatDate(property.createdAt!),
                                  ),
                                  const PropertyDetailLine(
                                    icon: Icons.bed_outlined,
                                    label: 'Tổng số phòng',
                                    value: 'Chưa khả dụng',
                                    isLast: true,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            BlocBuilder<PropertyCubit, PropertyState>(
                              builder: (context, state) => FilledButton.icon(
                                onPressed:
                                    state is PropertyLoaded && state.submitting
                                    ? null
                                    : () => _editProperty(detail),
                                icon: const Icon(Icons.edit_outlined),
                                label: Text(
                                  state is PropertyLoaded && state.submitting
                                      ? 'Đang lưu...'
                                      : 'Chỉnh sửa nhà trọ',
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return _PropertyDetailContent(
                      detail: detail,
                      selectedTab: _selectedTab,
                      onTabSelected: (index) =>
                          setState(() => _selectedTab = index),
                      onEdit: () => _editProperty(detail),
                      onDelete: () => _deleteProperty(detail),
                      onManageRooms: () => _manageRooms(detail),
                      onAddRoom: () => _addRoom(detail),
                      onCreateContract: () => _createContract(detail),
                      onOpenRoom: _openRoom,
                      onOpenContract: _openContract,
                      onOpenInvoice: _openInvoice,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FutureBuilder<PropertyDetail?>(
              future: _detailFuture,
              builder: (context, snapshot) {
                if (snapshot.data?.businessDataAvailable != true) {
                  return const SizedBox.shrink();
                }
                return SizedBox(
                  height: 76,
                  child: _PropertyQuickActions(
                    onManageRooms: () async {
                      final detail = await _detailFuture;
                      if (detail != null) _manageRooms(detail);
                    },
                    onAddRoom: () async {
                      final detail = await _detailFuture;
                      if (detail != null) await _addRoom(detail);
                    },
                    onCreateContract: () async {
                      final detail = await _detailFuture;
                      if (detail != null) await _createContract(detail);
                    },
                  ),
                );
              },
            ),
            const OwnerBottomNavigation(selectedIndex: 1),
          ],
        ),
      ),
    );
  }

  Future<void> _showMenu() async {
    final state = context.read<PropertyCubit>().state;
    if (state is PropertyLoaded && state.submitting) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: RoomPalette.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.edit_outlined,
                color: RoomPalette.of(context).blue,
              ),
              title: const Text('Chỉnh sửa nhà trọ'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: RoomPalette.of(context).red,
              ),
              title: const Text('Xóa nhà trọ'),
              subtitle: const Text('Tạm thời chưa khả dụng'),
              enabled: false,
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    PropertyDetail? detail;
    try {
      detail = await _detailFuture;
    } catch (error) {
      if (mounted) _showMessage('Không thể tải nhà trọ: $error');
      return;
    }
    if (detail == null) return;
    if (action == 'edit') await _editProperty(detail);
    if (action == 'delete') await _deleteProperty(detail);
  }

  Future<void> _editProperty(PropertyDetail detail) async {
    final form = await showDialog<PropertyFormData>(
      context: context,
      builder: (_) => PropertyEditorDialog(property: detail.summary.property),
    );
    if (form == null || !mounted) return;
    await _runAction(
      () => context.read<PropertyCubit>().updateProperty(
        detail.summary.property.copyWith(
          name: form.name,
          address: form.address,
          floorCount: form.floorCount,
          status: form.status,
        ),
      ),
      'Đã cập nhật thông tin nhà trọ.',
    );
  }

  Future<void> _deleteProperty(PropertyDetail detail) async {
    final property = detail.summary.property;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: RoomPalette.of(context).surface,
        title: const Text('Xóa nhà trọ?'),
        content: Text(
          'Bạn có chắc muốn xóa ${property.name}? Nhà trọ chỉ xóa được '
          'khi không còn phòng liên kết.',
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
            child: const Text('Xóa nhà trọ'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<PropertyCubit>().deleteProperty(property.id);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    }
  }

  void _manageRooms(PropertyDetail detail) {
    Navigator.of(context).pushNamed(
      AppRoutes.rooms,
      arguments: RoomListRouteArguments(propertyId: detail.summary.property.id),
    );
  }

  Future<void> _addRoom(PropertyDetail detail) async {
    final roomCubit = context.read<RoomCubit>();
    final propertyCubit = context.read<PropertyCubit>();
    final roomState = roomCubit.state;
    if (roomState is! RoomLoaded) {
      _showMessage('Danh sách phòng đang tải. Vui lòng thử lại.');
      return;
    }
    final property = detail.summary.property;
    final form = await showDialog<RoomFormData>(
      context: context,
      builder: (_) => RoomEditorDialog(
        properties: [property],
        initialPropertyId: property.id,
      ),
    );
    if (form == null || !mounted) return;
    try {
      final room = await roomCubit.addRoom(
        code: form.code,
        propertyId: property.id,
        floor: form.floor,
        areaSqm: form.areaSqm,
        rentVnd: form.rentVnd,
        type: form.type,
      );
      await propertyCubit.load();
      if (!mounted) return;
      _reload();
      _showMessage('Đã thêm phòng ${room.code}.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> _createContract(PropertyDetail detail) async {
    final vacantRooms = detail.rooms
        .where((room) => room.status == RoomStatus.vacant)
        .toList();
    if (vacantRooms.isEmpty) {
      _showMessage('Nhà trọ này hiện không có phòng trống.');
      return;
    }
    final roomId = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: RoomPalette.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _VacantRoomPicker(
        rooms: vacantRooms,
        onSelect: (room) => Navigator.pop(sheetContext, room.id),
      ),
    );
    if (roomId == null || !mounted) return;
    await Navigator.of(context).pushNamed(
      AppRoutes.roomDetails,
      arguments: RoomDetailRouteArguments(
        roomId: roomId,
        openCreateTenancy: true,
      ),
    );
    if (!mounted) return;
    await context.read<PropertyCubit>().load();
    _reload();
  }

  void _openRoom(RoomRecord room) {
    Navigator.of(context).pushNamed(AppRoutes.roomDetails, arguments: room.id);
  }

  void _openContract(PropertyContractEntry entry) {
    _openRoomInTab(entry.room, 1);
  }

  void _openInvoice(PropertyInvoiceEntry entry) {
    _openRoomInTab(entry.room, 2);
  }

  void _openRoomInTab(RoomRecord room, int initialTab) {
    Navigator.of(context).pushNamed(
      AppRoutes.roomDetails,
      arguments: RoomDetailRouteArguments(
        roomId: room.id,
        initialTab: initialTab,
      ),
    );
  }

  Future<void> _runAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (!mounted) return;
      await context.read<PropertyCubit>().load();
      if (!mounted) return;
      _reload();
      _showMessage(successMessage);
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PropertyDetailContent extends StatelessWidget {
  const _PropertyDetailContent({
    required this.detail,
    required this.selectedTab,
    required this.onTabSelected,
    required this.onEdit,
    required this.onDelete,
    required this.onManageRooms,
    required this.onAddRoom,
    required this.onCreateContract,
    required this.onOpenRoom,
    required this.onOpenContract,
    required this.onOpenInvoice,
  });

  final PropertyDetail detail;
  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onManageRooms;
  final VoidCallback onAddRoom;
  final VoidCallback onCreateContract;
  final ValueChanged<RoomRecord> onOpenRoom;
  final ValueChanged<PropertyContractEntry> onOpenContract;
  final ValueChanged<PropertyInvoiceEntry> onOpenInvoice;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 7, 17, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PropertyGallery(property: detail.summary.property),
                const SizedBox(height: 10),
                _PropertyIdentity(detail: detail),
                const SizedBox(height: 14),
                _PropertyTabs(
                  selectedIndex: selectedTab,
                  onSelected: onTabSelected,
                ),
                const SizedBox(height: 10),
                switch (selectedTab) {
                  0 => _OverviewTab(detail: detail, onEdit: onEdit),
                  1 => _RoomsTab(detail: detail, onOpenRoom: onOpenRoom),
                  2 => _ContractsTab(
                    detail: detail,
                    onOpenContract: onOpenContract,
                  ),
                  _ => _RevenueTab(
                    detail: detail,
                    onOpenInvoice: onOpenInvoice,
                  ),
                },
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PropertyDetailHeader extends StatelessWidget {
  const _PropertyDetailHeader({required this.onBack, required this.onMenu});

  final VoidCallback onBack;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(4, topInset + 2, 8, 3),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Quay lại',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Text(
              'Chi tiết nhà trọ',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: RoomPalette.of(context).text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Thao tác khác',
            onPressed: onMenu,
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ],
      ),
    );
  }
}

class _PropertyGallery extends StatefulWidget {
  const _PropertyGallery({required this.property});

  final PropertyRecord property;

  @override
  State<_PropertyGallery> createState() => _PropertyGalleryState();
}

class _PropertyGalleryState extends State<_PropertyGallery> {
  late final PageController _controller;
  var _index = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.property.photoAssets;
    if (photos.isEmpty) {
      return SizedBox(
        height: 166,
        child: ColoredBox(
          color: RoomPalette.of(context).surfaceRaised,
          child: Icon(
            Icons.apartment_rounded,
            size: 44,
            color: RoomPalette.of(context).muted,
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: SizedBox(
        height: 166,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: photos.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) => Image.asset(
                photos[index],
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => ColoredBox(
                  color: RoomPalette.of(context).surfaceRaised,
                  child: Icon(
                    Icons.apartment_rounded,
                    size: 44,
                    color: RoomPalette.of(context).muted,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                tooltip: 'Phóng to ảnh',
                onPressed: () => _showFullScreen(context, photos[_index]),
                style: IconButton.styleFrom(
                  backgroundColor: RoomPalette.of(
                    context,
                  ).background.withValues(alpha: .78),
                  foregroundColor: RoomPalette.of(context).text,
                ),
                icon: const Icon(Icons.open_in_full_rounded, size: 18),
              ),
            ),
            if (photos.length > 1) ...[
              Positioned(
                left: 3,
                top: 0,
                bottom: 0,
                child: _GalleryArrow(
                  icon: Icons.chevron_left_rounded,
                  enabled: _index > 0,
                  onPressed: () => _controller.previousPage(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                  ),
                ),
              ),
              Positioned(
                right: 3,
                top: 0,
                bottom: 0,
                child: _GalleryArrow(
                  icon: Icons.chevron_right_rounded,
                  enabled: _index < photos.length - 1,
                  onPressed: () => _controller.nextPage(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                  ),
                ),
              ),
            ],
            Positioned(
              right: 9,
              bottom: 9,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: RoomPalette.of(
                    context,
                  ).background.withValues(alpha: .82),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Text(
                  '${_index + 1}/${photos.length}',
                  style: TextStyle(
                    color: RoomPalette.of(context).text,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFullScreen(BuildContext context, String asset) async {
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: RoomPalette.of(context).background,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Image.asset(asset, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + 8,
              right: 10,
              child: IconButton(
                tooltip: 'Đóng ảnh',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GalleryArrow extends StatelessWidget {
  const _GalleryArrow({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: IconButton(
        tooltip: icon == Icons.chevron_left_rounded
            ? 'Ảnh trước'
            : 'Ảnh tiếp theo',
        onPressed: enabled ? onPressed : null,
        style: IconButton.styleFrom(
          backgroundColor: RoomPalette.of(
            context,
          ).background.withValues(alpha: .65),
          foregroundColor: RoomPalette.of(context).text,
          disabledForegroundColor: RoomPalette.of(
            context,
          ).text.withValues(alpha: .45),
          minimumSize: const Size(40, 44),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _PropertyIdentity extends StatelessWidget {
  const _PropertyIdentity({required this.detail});

  final PropertyDetail detail;

  @override
  Widget build(BuildContext context) {
    final property = detail.summary.property;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.apartment_rounded,
              color: RoomPalette.of(context).blue,
              size: 24,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Nhà trọ ${property.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            PropertyStatusBadge(status: property.status),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Icon(
              Icons.location_on_outlined,
              color: RoomPalette.of(context).secondary,
              size: 16,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                property.address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: RoomPalette.of(context).secondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PropertyTabs extends StatelessWidget {
  const _PropertyTabs({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const labels = ['Tổng quan', 'Phòng', 'Hợp đồng', 'Doanh thu'];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: RoomPalette.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RoomPalette.of(context).border),
      ),
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++)
            Expanded(
              child: Semantics(
                button: true,
                selected: selectedIndex == index,
                child: InkWell(
                  onTap: () => onSelected(index),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    decoration: BoxDecoration(
                      color: selectedIndex == index
                          ? RoomPalette.of(context).blue
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Text(
                      labels[index],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: selectedIndex == index
                            ? RoomPalette.of(context).text
                            : RoomPalette.of(context).secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.detail, required this.onEdit});

  final PropertyDetail detail;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final summary = detail.summary;
    final property = summary.property;
    final growth = detail.revenueGrowthPercent;
    return Column(
      children: [
        RoomPanel(
          child: Column(
            children: [
              RoomSectionTitle(
                'Thông tin cơ bản',
                trailing: TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Chỉnh sửa'),
                  style: TextButton.styleFrom(
                    foregroundColor: RoomPalette.of(context).cyan,
                    minimumSize: const Size(44, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              PropertyDetailLine(
                icon: Icons.apartment_outlined,
                label: 'Tên nhà trọ',
                value: property.name,
              ),
              PropertyDetailLine(
                icon: Icons.layers_outlined,
                label: 'Số tầng',
                value: property.floorCount == null
                    ? 'Chưa cập nhật'
                    : '${property.floorCount} tầng',
              ),
              PropertyDetailLine(
                icon: Icons.bed_outlined,
                label: 'Tổng số phòng',
                value: '${summary.totalRooms} phòng',
              ),
              PropertyDetailLine(
                icon: Icons.calendar_month_outlined,
                label: 'Ngày tạo',
                value: property.createdAt == null
                    ? 'Chưa cập nhật'
                    : formatDate(property.createdAt!),
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        RoomPanel(
          child: Column(
            children: [
              const RoomSectionTitle('Tình trạng cho thuê'),
              const SizedBox(height: 12),
              Row(
                children: [
                  _OccupancyRing(
                    rate: summary.occupancyRate,
                    occupied: summary.occupiedRooms,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        _OccupancyLine(
                          color: RoomPalette.of(context).cyan,
                          label: 'Đang thuê',
                          value: '${summary.occupiedRooms} phòng',
                        ),
                        _OccupancyLine(
                          color: RoomPalette.of(context).blue,
                          label: 'Phòng trống',
                          value: '${summary.vacantRooms} phòng',
                        ),
                        _OccupancyLine(
                          color: RoomPalette.of(context).secondary,
                          label: 'Tổng cộng',
                          value: '${summary.totalRooms} phòng',
                          last: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        RoomPanel(
          child: Row(
            children: [
              Icon(
                Icons.layers_rounded,
                color: RoomPalette.of(context).blue,
                size: 20,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Doanh thu tháng này',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: RoomPalette.of(context).secondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${formatVnd(detail.currentMonthRevenueVnd)} đ',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: RoomPalette.of(context).text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (growth == null)
                Text(
                  'Chưa đủ dữ liệu',
                  style: TextStyle(
                    color: RoomPalette.of(context).secondary,
                    fontSize: 11,
                  ),
                )
              else
                _GrowthBadge(value: growth),
            ],
          ),
        ),
      ],
    );
  }
}

class _OccupancyRing extends StatelessWidget {
  const _OccupancyRing({required this.rate, required this.occupied});

  final double rate;
  final int occupied;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: CircularProgressIndicator(
              value: rate,
              strokeWidth: 7,
              backgroundColor: RoomPalette.of(
                context,
              ).blue.withValues(alpha: .28),
              color: RoomPalette.of(context).cyan,
              strokeCap: StrokeCap.round,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${(rate * 100).round()}%',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Lấp đầy',
                style: TextStyle(
                  color: RoomPalette.of(context).secondary,
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OccupancyLine extends StatelessWidget {
  const _OccupancyLine({
    required this.color,
    required this.label,
    required this.value,
    this.last = false,
  });

  final Color color;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: RoomPalette.of(context).border)),
      ),
      child: Row(
        children: [
          Icon(Icons.circle, color: color, size: 8),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: RoomPalette.of(context).secondary,
              ),
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: RoomPalette.of(context).text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _GrowthBadge extends StatelessWidget {
  const _GrowthBadge({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final positive = value >= 0;
    final color = positive
        ? RoomPalette.of(context).green
        : RoomPalette.of(context).red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        '${positive ? '+' : ''}${value.toStringAsFixed(1)}%',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _RoomsTab extends StatelessWidget {
  const _RoomsTab({required this.detail, required this.onOpenRoom});

  final PropertyDetail detail;
  final ValueChanged<RoomRecord> onOpenRoom;

  @override
  Widget build(BuildContext context) {
    if (detail.rooms.isEmpty) {
      return RoomPanel(
        child: Text(
          'Nhà trọ chưa có phòng.',
          textAlign: TextAlign.center,
          style: TextStyle(color: RoomPalette.of(context).secondary),
        ),
      );
    }
    return Column(
      children: [
        for (final room in detail.rooms)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: RoomPalette.of(context).surface,
              borderRadius: BorderRadius.circular(15),
              child: InkWell(
                onTap: () => onOpenRoom(room),
                borderRadius: BorderRadius.circular(15),
                child: RoomPanel(
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      RoomPhoto(
                        asset: room.photoAsset,
                        width: 62,
                        height: 62,
                        borderRadius: 10,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room.code,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: RoomPalette.of(context).text,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${room.floor == null ? 'Chưa cập nhật tầng' : 'Tầng ${room.floor}'} · ${room.areaSqm.toStringAsFixed(0)} m²',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: RoomPalette.of(context).secondary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      RoomStatusBadge(status: room.status),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: RoomPalette.of(context).secondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ContractsTab extends StatelessWidget {
  const _ContractsTab({required this.detail, required this.onOpenContract});

  final PropertyDetail detail;
  final ValueChanged<PropertyContractEntry> onOpenContract;

  @override
  Widget build(BuildContext context) {
    final entries = detail.contractEntries;
    if (entries.isEmpty) {
      return RoomPanel(
        child: Text(
          'Nhà trọ chưa có hợp đồng.',
          textAlign: TextAlign.center,
          style: TextStyle(color: RoomPalette.of(context).secondary),
        ),
      );
    }
    return Column(
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: RoomPalette.of(context).surface,
              borderRadius: BorderRadius.circular(15),
              child: InkWell(
                onTap: () => onOpenContract(entry),
                borderRadius: BorderRadius.circular(15),
                child: RoomPanel(
                  child: Row(
                    children: [
                      Icon(
                        Icons.description_outlined,
                        color: RoomPalette.of(context).blue,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.contract.id,
                              style: TextStyle(
                                color: RoomPalette.of(context).text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${entry.room.code} · ${entry.tenant?.fullName ?? 'Chưa có người thuê'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: RoomPalette.of(context).secondary,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              '${formatDate(entry.contract.startDate)} – '
                              '${formatDate(entry.contract.endDate)}',
                              style: TextStyle(
                                color: RoomPalette.of(context).muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${formatVnd(entry.contract.depositVnd)} đ cọc',
                        style: TextStyle(
                          color: RoomPalette.of(context).secondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _RevenueTab extends StatelessWidget {
  const _RevenueTab({required this.detail, required this.onOpenInvoice});

  final PropertyDetail detail;
  final ValueChanged<PropertyInvoiceEntry> onOpenInvoice;

  @override
  Widget build(BuildContext context) {
    final entries = detail.currentMonthInvoiceEntries;
    if (entries.isEmpty) {
      return RoomPanel(
        child: Text(
          'Tháng này chưa có hóa đơn được liên kết với nhà trọ.',
          textAlign: TextAlign.center,
          style: TextStyle(color: RoomPalette.of(context).secondary),
        ),
      );
    }
    return Column(
      children: [
        RoomPanel(
          child: Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                color: RoomPalette.of(context).cyan,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tổng hóa đơn tháng này',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: RoomPalette.of(context).secondary,
                  ),
                ),
              ),
              Text(
                '${formatVnd(detail.currentMonthRevenueVnd)} đ',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: RoomPalette.of(context).surface,
              borderRadius: BorderRadius.circular(15),
              child: InkWell(
                onTap: () => onOpenInvoice(entry),
                borderRadius: BorderRadius.circular(15),
                child: RoomPanel(
                  child: Row(
                    children: [
                      Icon(
                        Icons.receipt_long_outlined,
                        color: RoomPalette.of(context).blue,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.room.code,
                              style: TextStyle(
                                color: RoomPalette.of(context).text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              entry.invoice.id,
                              style: TextStyle(
                                color: RoomPalette.of(context).muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${formatVnd(entry.invoice.amountVnd)} đ',
                        style: TextStyle(
                          color: RoomPalette.of(context).text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PropertyQuickActions extends StatelessWidget {
  const _PropertyQuickActions({
    required this.onManageRooms,
    required this.onAddRoom,
    required this.onCreateContract,
  });

  final VoidCallback onManageRooms;
  final VoidCallback onAddRoom;
  final VoidCallback onCreateContract;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RoomPalette.of(context).background,
        border: Border(top: BorderSide(color: RoomPalette.of(context).border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          Expanded(
            flex: 11,
            child: _QuickAction(
              label: 'Quản lý phòng',
              icon: Icons.bed_rounded,
              primary: true,
              onPressed: onManageRooms,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 10,
            child: _QuickAction(
              label: 'Thêm phòng',
              icon: Icons.add_rounded,
              onPressed: onAddRoom,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 10,
            child: _QuickAction(
              label: 'Tạo hợp đồng',
              icon: Icons.description_outlined,
              onPressed: onCreateContract,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary
          ? RoomPalette.of(context).blue
          : RoomPalette.of(context).surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: primary
                  ? RoomPalette.of(context).blue
                  : RoomPalette.of(context).border,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: RoomPalette.of(context).text, size: 19),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: RoomPalette.of(context).text,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VacantRoomPicker extends StatelessWidget {
  const _VacantRoomPicker({required this.rooms, required this.onSelect});

  final List<RoomRecord> rooms;
  final ValueChanged<RoomRecord> onSelect;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const RoomSectionTitle('Chọn phòng trống để tạo hợp đồng'),
            const SizedBox(height: 10),
            for (final room in rooms)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Icon(
                  Icons.meeting_room_outlined,
                  color: RoomPalette.of(context).cyan,
                ),
                title: Text(room.code),
                subtitle: Text(
                  '${room.floor == null ? 'Chưa cập nhật tầng' : 'Tầng ${room.floor}'} · ${formatVnd(room.rentVnd)} đ/tháng',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onSelect(room),
              ),
          ],
        ),
      ),
    );
  }
}

class _PropertyDetailError extends StatelessWidget {
  const _PropertyDetailError({required this.onBack, required this.onRetry});

  final VoidCallback onBack;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.apartment_outlined,
              color: RoomPalette.of(context).muted,
            ),
            const SizedBox(height: 8),
            Text(
              'Không tìm thấy nhà trọ hoặc dữ liệu không khả dụng.',
              textAlign: TextAlign.center,
              style: TextStyle(color: RoomPalette.of(context).secondary),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Thử lại')),
            TextButton(onPressed: onBack, child: const Text('Quay lại')),
          ],
        ),
      ),
    );
  }
}
