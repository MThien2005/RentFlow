import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../domain/entities/room_records.dart';
import '../bloc/room_cubit.dart';
import '../widgets/room_ui.dart';

class RoomDetailPage extends StatefulWidget {
  const RoomDetailPage({
    required this.roomId,
    this.openCreateTenancy = false,
    this.initialTab = 0,
    super.key,
  });

  final String roomId;
  final bool openCreateTenancy;
  final int initialTab;

  @override
  State<RoomDetailPage> createState() => _RoomDetailPageState();
}

class _RoomDetailPageState extends State<RoomDetailPage> {
  late Future<RoomDetail?> _detailFuture;
  late int _selectedTab;
  var _autoCreateTenancyStarted = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _detailFuture = context.read<RoomCubit>().getRoomDetail(widget.roomId);
  }

  void _reload() {
    setState(() {
      _detailFuture = context.read<RoomCubit>().getRoomDetail(widget.roomId);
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
          bottom: false,
          child: Column(
            children: [
              _DetailHeader(onMenu: _showMenu),
              Expanded(
                child: FutureBuilder<RoomDetail?>(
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
                      return _DetailError(
                        onBack: () => Navigator.of(context).maybePop(),
                      );
                    }
                    if (widget.openCreateTenancy &&
                        !_autoCreateTenancyStarted) {
                      _autoCreateTenancyStarted = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _createTenancy(detail);
                      });
                    }
                    return _DetailContent(
                      detail: detail,
                      selectedTab: _selectedTab,
                      onTabSelected: (index) =>
                          setState(() => _selectedTab = index),
                      onEdit: () => _editRoom(detail),
                      onCreateTenancy: () => _createTenancy(detail),
                      onOpenTenant: () => _showTenantDetails(detail),
                      onOpenContract: () => _showContractDetails(detail),
                      onOpenInvoice: _showInvoiceDetails,
                      onUpdateStatus: () => _openStatus(detail),
                      onDelete: () => _showDeletePlaceholder(detail),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: SizedBox(
            height: 82,
            child: _QuickActions(
              onRecordUtilities: _recordUtilities,
              onCreateInvoice: _createInvoice,
              onCreateRepair: _createRepair,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showMenu() async {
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
              title: const Text('Chỉnh sửa phòng'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: Icon(
                Icons.person_add_alt_1_rounded,
                color: RoomPalette.of(context).cyan,
              ),
              title: const Text('Thêm người thuê / tạo hợp đồng'),
              onTap: () => Navigator.pop(sheetContext, 'tenant'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final detail = await _detailFuture;
    if (detail == null) return;
    if (action == 'edit') await _editRoom(detail);
    if (action == 'tenant') await _createTenancy(detail);
  }

  Future<void> _editRoom(RoomDetail detail) async {
    await Navigator.of(context).pushNamed(
      AppRoutes.roomEdit,
      arguments: RoomFormRouteArguments(roomId: detail.room.id),
    );
  }

  Future<void> _openStatus(RoomDetail detail) async {
    await Navigator.of(context).pushNamed(
      AppRoutes.roomStatus,
      arguments: RoomFormRouteArguments(roomId: detail.room.id),
    );
  }

  Future<void> _createTenancy(RoomDetail detail) async {
    if (detail.room.status == RoomStatus.occupied) {
      _showMessage('Phòng này đã có người thuê.');
      return;
    }
    final tenant = await showDialog<_TenantDraft>(
      context: context,
      builder: (_) => const _TenantDialog(),
    );
    if (tenant == null || !mounted) return;
    await _runAction(
      () => context.read<RoomCubit>().createTenancy(
        roomId: detail.room.id,
        fullName: tenant.name,
        phone: tenant.phone,
        depositVnd: tenant.depositVnd,
      ),
      'Đã thêm người thuê và tạo hợp đồng.',
    );
  }

  Future<void> _recordUtilities() async {
    final draft = await showDialog<_UtilityDraft>(
      context: context,
      builder: (_) => const _UtilityDialog(),
    );
    if (draft == null || !mounted) return;
    await _runAction(
      () => context.read<RoomCubit>().addUtilityReading(
        roomId: widget.roomId,
        electricityKwh: draft.electricityKwh,
        waterM3: draft.waterM3,
        note: draft.note,
      ),
      'Đã lưu chỉ số điện nước.',
    );
  }

  Future<void> _createInvoice() async {
    final confirmed = await _confirm(
      title: 'Tạo hóa đơn phòng?',
      message: 'Hóa đơn tiền thuê sẽ được thêm vào dữ liệu phòng này.',
      confirmLabel: 'Tạo hóa đơn',
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      () => context.read<RoomCubit>().createInvoice(widget.roomId),
      'Đã tạo hóa đơn cho phòng.',
    );
  }

  Future<void> _createRepair() async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) => const _RepairDialog(),
    );
    if (title == null || !mounted) return;
    await _runAction(
      () => context.read<RoomCubit>().createRepairRequest(
        roomId: widget.roomId,
        title: title,
      ),
      'Đã tạo yêu cầu sửa chữa.',
    );
  }

  Future<void> _runAction(
    Future<Object?> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (!mounted) return;
      _reload();
      _showMessage(successMessage);
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: RoomPalette.of(context).surface,
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: FilledButton.styleFrom(
                  backgroundColor: RoomPalette.of(context).blue,
                ),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showTenantDetails(RoomDetail detail) {
    final tenant = detail.tenant;
    if (tenant == null) return;
    _showRecordSheet(
      title: 'Thông tin người thuê',
      children: [
        _SheetLine(label: 'Họ và tên', value: tenant.fullName),
        _SheetLine(label: 'Số điện thoại', value: tenant.phone),
        _SheetLine(label: 'Mã phòng', value: detail.room.code),
        _SheetLine(label: 'Nhà trọ', value: detail.property.name),
      ],
    );
  }

  void _showContractDetails(RoomDetail detail) {
    final contract = detail.contract;
    if (contract == null) return;
    _showRecordSheet(
      title: 'Hợp đồng ${contract.id}',
      children: [
        _SheetLine(label: 'Người thuê', value: detail.tenant?.fullName ?? '—'),
        _SheetLine(
          label: 'Ngày bắt đầu',
          value: formatDate(contract.startDate),
        ),
        _SheetLine(label: 'Ngày kết thúc', value: formatDate(contract.endDate)),
        _SheetLine(
          label: 'Tiền cọc',
          value: '${formatVnd(contract.depositVnd)} đ',
        ),
      ],
    );
  }

  void _showInvoiceDetails(InvoiceRecord invoice) {
    _showRecordSheet(
      title: 'Hóa đơn ${invoice.id}',
      children: [
        _SheetLine(label: 'Kỳ thanh toán', value: invoice.billingPeriod),
        _SheetLine(label: 'Mã hợp đồng', value: invoice.contractId),
        _SheetLine(
          label: 'Số tiền',
          value: '${formatVnd(invoice.amountVnd)} đ',
        ),
        _SheetLine(label: 'Hạn thanh toán', value: formatDate(invoice.dueDate)),
        _SheetLine(
          label: 'Trạng thái',
          value: invoice.status == InvoiceStatus.paid
              ? 'Đã thanh toán'
              : 'Chưa thanh toán',
        ),
      ],
    );
  }

  void _showRecordSheet({
    required String title,
    required List<Widget> children,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: RoomPalette.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ...children,
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('Đóng'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showDeletePlaceholder(RoomDetail detail) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: RoomPalette.of(context).surface,
        title: const Text('Xóa phòng'),
        content: Text(
          'Giao diện mẫu: phòng ${detail.room.code} chưa được xóa khỏi dữ liệu.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: FilledButton.styleFrom(
              backgroundColor: RoomPalette.of(context).blue,
            ),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.onMenu});

  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Quay lại',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 19,
              color: RoomPalette.of(context).text,
            ),
          ),
          Expanded(
            child: Text(
              'Chi tiết phòng',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: RoomPalette.of(context).text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Thao tác khác',
            onPressed: onMenu,
            icon: Icon(Icons.more_horiz, color: RoomPalette.of(context).text),
          ),
        ],
      ),
    );
  }
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({
    required this.detail,
    required this.selectedTab,
    required this.onTabSelected,
    required this.onEdit,
    required this.onCreateTenancy,
    required this.onOpenTenant,
    required this.onOpenContract,
    required this.onOpenInvoice,
    required this.onUpdateStatus,
    required this.onDelete,
  });

  final RoomDetail detail;
  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onEdit;
  final VoidCallback onCreateTenancy;
  final VoidCallback onOpenTenant;
  final VoidCallback onOpenContract;
  final ValueChanged<InvoiceRecord> onOpenInvoice;
  final VoidCallback onUpdateStatus;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RoomGallery(asset: detail.room.photoAsset),
                    const SizedBox(height: 13),
                    _RoomOverview(detail: detail),
                    const SizedBox(height: 13),
                    _DetailTabs(
                      selectedIndex: selectedTab,
                      onSelected: onTabSelected,
                    ),
                    const SizedBox(height: 12),
                    switch (selectedTab) {
                      0 => _RoomInformationTab(
                        detail: detail,
                        onEdit: onEdit,
                        onCreateTenancy: onCreateTenancy,
                        onOpenTenant: onOpenTenant,
                        onOpenContract: onOpenContract,
                        onUpdateStatus: onUpdateStatus,
                        onDelete: onDelete,
                      ),
                      _ => _RoomHistoryTab(detail: detail),
                    },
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

class _RoomGallery extends StatelessWidget {
  const _RoomGallery({required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  child: Image.asset(asset, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 8,
                right: 12,
                child: IconButton.filledTonal(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            SizedBox(
              width: double.infinity,
              height: 156,
              child: Image.asset(
                asset,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => ColoredBox(
                  color: RoomPalette.of(context).surface,
                  child: Icon(
                    Icons.bedroom_parent_outlined,
                    color: RoomPalette.of(context).muted,
                    size: 42,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton.filledTonal(
                tooltip: 'Phóng to ảnh',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => Dialog.fullscreen(
                    backgroundColor: Colors.black,
                    child: Stack(
                      children: [
                        Center(
                          child: InteractiveViewer(
                            child: Image.asset(asset, fit: BoxFit.contain),
                          ),
                        ),
                        Positioned(
                          top: MediaQuery.paddingOf(context).top + 8,
                          right: 12,
                          child: IconButton.filledTonal(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                icon: const Icon(Icons.fullscreen_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: RoomPalette.of(
                    context,
                  ).background.withValues(alpha: .8),
                ),
              ),
            ),
            Positioned(
              left: 8,
              top: 0,
              bottom: 0,
              child: _GalleryArrow(
                icon: Icons.chevron_left_rounded,
                enabled: false,
                onPressed: () {},
              ),
            ),
            Positioned(
              right: 8,
              top: 0,
              bottom: 0,
              child: _GalleryArrow(
                icon: Icons.chevron_right_rounded,
                enabled: false,
                onPressed: () {},
              ),
            ),
            Positioned(
              right: 12,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: RoomPalette.of(
                    context,
                  ).background.withValues(alpha: .82),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '1/1',
                  style: TextStyle(
                    color: RoomPalette.of(context).text,
                    fontSize: 12,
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
      child: IconButton.filledTonal(
        onPressed: enabled ? onPressed : null,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          backgroundColor: RoomPalette.of(
            context,
          ).background.withValues(alpha: .68),
          foregroundColor: RoomPalette.of(context).text,
          disabledForegroundColor: RoomPalette.of(
            context,
          ).text.withValues(alpha: .8),
          minimumSize: const Size(36, 36),
        ),
      ),
    );
  }
}

class _RoomOverview extends StatelessWidget {
  const _RoomOverview({required this.detail});

  final RoomDetail detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Icon(
              Icons.bed_rounded,
              color: RoomPalette.of(context).blue,
              size: 26,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'Phòng ${detail.room.code}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            RoomStatusBadge(status: detail.room.status),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _OverviewItem(
                icon: Icons.apartment_rounded,
                value: detail.property.name,
              ),
            ),
            Expanded(
              child: _OverviewItem(
                icon: Icons.layers_rounded,
                value: 'Tầng ${detail.room.floor}',
              ),
            ),
            Expanded(
              child: _OverviewItem(
                icon: Icons.open_in_full_rounded,
                value: '${detail.room.areaSqm.toStringAsFixed(0)} m²',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OverviewItem extends StatelessWidget {
  const _OverviewItem({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: RoomPalette.of(context).muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: RoomPalette.of(context).secondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailTabs extends StatelessWidget {
  const _DetailTabs({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  static const labels = ['Thông tin', 'Lịch sử'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: RoomPalette.of(context).surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: RoomPalette.of(context).border),
      ),
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++)
            Expanded(
              child: InkWell(
                onTap: () => onSelected(index),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: selectedIndex == index
                        ? RoomPalette.of(context).blue
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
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

class _RoomInformationTab extends StatelessWidget {
  const _RoomInformationTab({
    required this.detail,
    required this.onEdit,
    required this.onCreateTenancy,
    required this.onOpenTenant,
    required this.onOpenContract,
    required this.onUpdateStatus,
    required this.onDelete,
  });

  final RoomDetail detail;
  final VoidCallback onEdit;
  final VoidCallback onCreateTenancy;
  final VoidCallback onOpenTenant;
  final VoidCallback onOpenContract;
  final VoidCallback onUpdateStatus;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RoomPanel(
          child: Column(
            children: [
              RoomSectionTitle(
                'Thông tin phòng',
                trailing: TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Chỉnh sửa'),
                  style: TextButton.styleFrom(
                    foregroundColor: RoomPalette.of(context).cyan,
                    minimumSize: const Size(44, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onUpdateStatus,
                  icon: const Icon(Icons.sync_alt_rounded, size: 18),
                  label: const Text('Cập nhật trạng thái'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: RoomPalette.of(context).cyan,
                    side: BorderSide(color: RoomPalette.of(context).border),
                    minimumSize: const Size.fromHeight(46),
                  ),
                ),
              ),
              _DetailLine(
                icon: Icons.payments_outlined,
                label: 'Giá thuê cơ bản',
                value: '${formatVnd(detail.room.rentVnd)} đ/tháng',
              ),
              _DetailLine(
                icon: Icons.description_outlined,
                label: 'Trạng thái',
                valueWidget: RoomStatusBadge(status: detail.room.status),
              ),
              const _DetailLine(
                icon: Icons.notes_rounded,
                label: 'Ghi chú',
                value: 'Phòng rộng, có cửa sổ',
              ),
              const _DetailLine(
                icon: Icons.calendar_month_outlined,
                label: 'Ngày tạo',
                value: '17/11/2026',
              ),
              const _DetailLine(
                icon: Icons.update_rounded,
                label: 'Ngày cập nhật',
                value: '17/11/2026',
                isLast: true,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Chỉnh sửa'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: RoomPalette.of(context).cyan,
                        side: BorderSide(color: RoomPalette.of(context).border),
                        minimumSize: const Size.fromHeight(46),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: const Text('Xóa phòng'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: RoomPalette.of(context).red,
                        side: BorderSide(color: RoomPalette.of(context).border),
                        minimumSize: const Size.fromHeight(46),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 11),
        _TenantPanel(
          detail: detail,
          onOpenTenant: onOpenTenant,
          onCreateTenancy: onCreateTenancy,
        ),
        const SizedBox(height: 11),
        _CurrentContractPanel(
          detail: detail,
          onOpenContract: onOpenContract,
          onCreateTenancy: onCreateTenancy,
        ),
      ],
    );
  }
}

class _TenantPanel extends StatelessWidget {
  const _TenantPanel({
    required this.detail,
    required this.onOpenTenant,
    required this.onCreateTenancy,
  });

  final RoomDetail detail;
  final VoidCallback onOpenTenant;
  final VoidCallback onCreateTenancy;

  @override
  Widget build(BuildContext context) {
    final tenant = detail.tenant;
    return RoomPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoomSectionTitle(
            'Người thuê',
            trailing: Icon(
              Icons.person_rounded,
              color: RoomPalette.of(context).blue,
              size: 21,
            ),
          ),
          const SizedBox(height: 8),
          if (tenant == null)
            _EmptyRecord(
              title: 'Chưa có người thuê',
              actionLabel: 'Thêm người thuê / tạo hợp đồng',
              icon: Icons.person_add_alt_1_rounded,
              onPressed: onCreateTenancy,
            )
          else
            Material(
              color: RoomPalette.of(context).surfaceRaised,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                onTap: onOpenTenant,
                borderRadius: BorderRadius.circular(13),
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: RoomPalette.of(context).blue,
                        child: Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tenant.fullName,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: RoomPalette.of(context).text,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              tenant.phone,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: RoomPalette.of(context).secondary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: RoomPalette.of(context).secondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CurrentContractPanel extends StatelessWidget {
  const _CurrentContractPanel({
    required this.detail,
    required this.onOpenContract,
    required this.onCreateTenancy,
  });

  final RoomDetail detail;
  final VoidCallback onOpenContract;
  final VoidCallback onCreateTenancy;

  @override
  Widget build(BuildContext context) {
    final contract = detail.contract;
    return RoomPanel(
      child: Column(
        children: [
          RoomSectionTitle(
            'Hợp đồng hiện tại',
            trailing: Icon(
              Icons.description_rounded,
              color: RoomPalette.of(context).blue,
              size: 21,
            ),
          ),
          const SizedBox(height: 5),
          if (contract == null)
            _EmptyRecord(
              title: 'Chưa có hợp đồng',
              actionLabel: detail.room.status == RoomStatus.vacant
                  ? 'Tạo hợp đồng'
                  : 'Chưa có hợp đồng liên kết',
              icon: Icons.note_add_outlined,
              onPressed: detail.room.status == RoomStatus.vacant
                  ? onCreateTenancy
                  : null,
            )
          else ...[
            _DetailLine(
              icon: Icons.groups_2_outlined,
              label: 'Mã hợp đồng',
              value: contract.id,
              onTap: onOpenContract,
            ),
            _DetailLine(
              icon: Icons.calendar_month_outlined,
              label: 'Ngày bắt đầu',
              value: formatDate(contract.startDate),
            ),
            _DetailLine(
              icon: Icons.event_outlined,
              label: 'Ngày kết thúc',
              value: formatDate(contract.endDate),
              isLast: true,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                margin: const EdgeInsets.only(top: 5),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: RoomPalette.of(context).green.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  contract.daysRemaining < 0
                      ? 'Đã hết hạn'
                      : 'Còn ${contract.daysRemaining} ngày',
                  style: TextStyle(
                    color: RoomPalette.of(context).green,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RoomHistoryTab extends StatelessWidget {
  const _RoomHistoryTab({required this.detail});

  final RoomDetail detail;

  @override
  Widget build(BuildContext context) {
    return RoomPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RoomSectionTitle('Lịch sử phòng'),
          const SizedBox(height: 10),
          const _EmptyRecord(
            title: 'Chưa có lịch sử thay đổi',
            actionLabel: 'Dữ liệu lịch sử sẽ hiển thị sau khi kết nối dữ liệu',
            icon: Icons.history_rounded,
          ),
          const SizedBox(height: 8),
          Text(
            'Phòng ${detail.room.code}',
            style: TextStyle(
              color: RoomPalette.of(context).secondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.icon,
    required this.label,
    this.value,
    this.valueWidget,
    this.onTap,
    this.isLast = false,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? valueWidget;
  final VoidCallback? onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: RoomPalette.of(context).secondary, size: 17),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: RoomPalette.of(context).secondary,
              ),
            ),
          ),
          if (valueWidget != null)
            valueWidget!
          else
            Flexible(
              child: Text(
                value ?? '—',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: RoomPalette.of(context).text,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          if (onTap != null) ...[
            const SizedBox(width: 3),
            Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: RoomPalette.of(context).muted,
            ),
          ],
        ],
      ),
    );
    return Column(
      children: [
        if (onTap == null) content else InkWell(onTap: onTap, child: content),
        if (!isLast)
          Divider(height: 1, color: RoomPalette.of(context).border, indent: 27),
      ],
    );
  }
}

class _EmptyRecord extends StatelessWidget {
  const _EmptyRecord({
    required this.title,
    required this.actionLabel,
    required this.icon,
    this.onPressed,
  });

  final String title;
  final String actionLabel;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: RoomPalette.of(context).muted, size: 28),
        const SizedBox(height: 7),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: RoomPalette.of(context).text,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        if (onPressed == null)
          Text(
            actionLabel,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: RoomPalette.of(context).muted,
              fontSize: 12,
            ),
          )
        else
          TextButton(
            onPressed: onPressed,
            child: Text(actionLabel, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onRecordUtilities,
    required this.onCreateInvoice,
    required this.onCreateRepair,
  });

  final VoidCallback onRecordUtilities;
  final VoidCallback onCreateInvoice;
  final VoidCallback onCreateRepair;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: RoomPalette.of(context).background,
        border: Border(top: BorderSide(color: RoomPalette.of(context).border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _QuickActionButton(
              icon: Icons.bolt_rounded,
              label: 'Ghi chỉ số',
              primary: true,
              onTap: onRecordUtilities,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _QuickActionButton(
              icon: Icons.description_outlined,
              label: 'Tạo hóa đơn',
              onTap: onCreateInvoice,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _QuickActionButton(
              icon: Icons.build_outlined,
              label: 'Tạo yêu cầu',
              onTap: onCreateRepair,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final foreground = primary
        ? RoomPalette.of(context).text
        : RoomPalette.of(context).secondary;
    return Material(
      color: primary
          ? RoomPalette.of(context).blue
          : RoomPalette.of(context).surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: primary
                ? null
                : Border.all(color: RoomPalette.of(context).border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: foreground, size: 19),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 11,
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

class _TenantDraft {
  const _TenantDraft(this.name, this.phone, this.depositVnd);

  final String name;
  final String phone;
  final int depositVnd;
}

class _TenantDialog extends StatefulWidget {
  const _TenantDialog();

  @override
  State<_TenantDialog> createState() => _TenantDialogState();
}

class _TenantDialogState extends State<_TenantDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _depositController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _depositController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: RoomPalette.of(context).surface,
    title: const Text('Tạo hợp đồng mới'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dialogField(context, _nameController, 'Họ và tên'),
          const SizedBox(height: 12),
          _dialogField(
            context,
            _phoneController,
            'Số điện thoại',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          _dialogField(
            context,
            _depositController,
            'Tiền cọc (đ)',
            keyboardType: TextInputType.number,
            minimumValue: 0,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (!(_formKey.currentState?.validate() ?? false)) return;
          Navigator.pop(
            context,
            _TenantDraft(
              _nameController.text.trim(),
              _phoneController.text.trim(),
              int.parse(_depositController.text.trim()),
            ),
          );
        },
        style: FilledButton.styleFrom(
          backgroundColor: RoomPalette.of(context).blue,
        ),
        child: const Text('Tạo hợp đồng'),
      ),
    ],
  );
}

class _UtilityDraft {
  const _UtilityDraft(this.electricityKwh, this.waterM3, this.note);

  final int electricityKwh;
  final int waterM3;
  final String note;
}

class _UtilityDialog extends StatefulWidget {
  const _UtilityDialog();

  @override
  State<_UtilityDialog> createState() => _UtilityDialogState();
}

class _UtilityDialogState extends State<_UtilityDialog> {
  final _formKey = GlobalKey<FormState>();
  final _electricityController = TextEditingController();
  final _waterController = TextEditingController();
  final _noteController = TextEditingController(text: 'Kỳ hiện tại');

  @override
  void dispose() {
    _electricityController.dispose();
    _waterController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: RoomPalette.of(context).surface,
    title: const Text('Ghi chỉ số điện nước'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dialogField(
            context,
            _electricityController,
            'Điện (kWh)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          _dialogField(
            context,
            _waterController,
            'Nước (m³)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          _dialogField(context, _noteController, 'Ghi chú'),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (!(_formKey.currentState?.validate() ?? false)) return;
          Navigator.pop(
            context,
            _UtilityDraft(
              int.parse(_electricityController.text),
              int.parse(_waterController.text),
              _noteController.text.trim(),
            ),
          );
        },
        style: FilledButton.styleFrom(
          backgroundColor: RoomPalette.of(context).blue,
        ),
        child: const Text('Lưu chỉ số'),
      ),
    ],
  );
}

class _RepairDialog extends StatefulWidget {
  const _RepairDialog();

  @override
  State<_RepairDialog> createState() => _RepairDialogState();
}

class _RepairDialogState extends State<_RepairDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: RoomPalette.of(context).surface,
    title: const Text('Yêu cầu sửa chữa'),
    content: _dialogField(context, _controller, 'Mô tả sự cố'),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          final title = _controller.text.trim();
          if (title.isNotEmpty) Navigator.pop(context, title);
        },
        style: FilledButton.styleFrom(
          backgroundColor: RoomPalette.of(context).blue,
        ),
        child: const Text('Gửi yêu cầu'),
      ),
    ],
  );
}

Widget _dialogField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  TextInputType keyboardType = TextInputType.text,
  int? minimumValue,
}) {
  return TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    style: TextStyle(color: RoomPalette.of(context).text),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: RoomPalette.of(context).muted),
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
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: RoomPalette.of(context).blue),
      ),
    ),
    validator: (value) {
      if (value == null || value.trim().isEmpty) {
        return 'Vui lòng nhập $label.';
      }
      if (keyboardType == TextInputType.number) {
        final number = int.tryParse(value.trim());
        if (number == null) return 'Vui lòng nhập số nguyên hợp lệ.';
        if (minimumValue != null && number < minimumValue) {
          return 'Giá trị không được nhỏ hơn $minimumValue.';
        }
      }
      return null;
    },
  );
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, color: RoomPalette.of(context).red),
          const SizedBox(height: 10),
          Text(
            'Không tìm thấy thông tin phòng.',
            style: TextStyle(color: RoomPalette.of(context).text),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: onBack, child: const Text('Quay lại')),
        ],
      ),
    ),
  );
}

class _SheetLine extends StatelessWidget {
  const _SheetLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: RoomPalette.of(context).muted),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: RoomPalette.of(context).text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
