import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../../bill/domain/entities/invoice_creation.dart';
import '../../../contract/domain/repositories/owner_contract_repository.dart';
import '../../../contract/presentation/bloc/owner_contract_create_cubit.dart';
import '../../../contract/presentation/widgets/owner_contract_create_dialog.dart';
import '../../../../core/utils/vn_format.dart'
    show VndInputFormatter, parseVndAmount;
import '../../domain/entities/room_records.dart';
import '../../domain/repositories/room_repository.dart';
import '../bloc/room_cubit.dart';
import '../bloc/room_state.dart';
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

class _RoomDetailPageState extends State<RoomDetailPage>
    with WidgetsBindingObserver {
  late Future<RoomDetail?> _detailFuture;
  late int _selectedTab;
  var _autoCreateTenancyStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedTab = widget.initialTab;
    _detailFuture = context.read<RoomCubit>().getRoomDetail(widget.roomId);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _reload();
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
                        onRetry: _reload,
                        message: snapshot.hasError
                            ? 'Không thể tải thông tin phòng: ${snapshot.error}'
                            : 'Không tìm thấy thông tin phòng.',
                      );
                    }
                    if (widget.openCreateTenancy &&
                        detail.canCreateTenancy &&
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
                      onDelete: () => _removeRoom(detail),
                      onDeleteReading: (readingId) =>
                          _deleteUtilityReading(detail, readingId),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: FutureBuilder<RoomDetail?>(
          future: _detailFuture,
          builder: (context, snapshot) {
            final detail = snapshot.data;
            if (snapshot.connectionState != ConnectionState.done ||
                snapshot.hasError ||
                detail == null) {
              return const SizedBox.shrink();
            }

            return SafeArea(
              top: false,
              child: SizedBox(
                height: 82,
                child: _QuickActions(
                  onRecordUtilities: detail.utilityReadingsAvailable
                      ? () => _recordUtilities(detail)
                      : null,
                  onCreateInvoice: () {
                    if (detail.canCreateInvoice) {
                      _createInvoice();
                    } else {
                      _showMessage(
                        detail.invoiceEligibilityReason ??
                            'Phòng chưa đủ điều kiện tạo hóa đơn.',
                      );
                    }
                  },
                  showCreateTenancy: detail.canCreateTenancy,
                  onCreateTenancy: detail.canCreateTenancy
                      ? () => _createTenancy(detail)
                      : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showMenu() async {
    RoomDetail? snapshot;
    try {
      snapshot = await _detailFuture;
    } catch (error) {
      if (mounted) _showMessage('Không thể tải thông tin phòng: $error');
      return;
    }
    if (!mounted || snapshot == null) return;
    final detail = snapshot;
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
            if (detail.canCreateTenancy)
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
    if (action == 'edit') await _editRoom(detail);
    if (action == 'tenant') await _createTenancy(detail);
  }

  Future<void> _editRoom(RoomDetail detail) async {
    final updated = await Navigator.of(context).pushNamed(
      AppRoutes.roomEdit,
      arguments: RoomFormRouteArguments(roomId: detail.room.id),
    );
    if (mounted && updated == true) _reload();
  }

  Future<void> _openStatus(RoomDetail detail) async {
    final updated = await Navigator.of(context).pushNamed(
      AppRoutes.roomStatus,
      arguments: RoomFormRouteArguments(roomId: detail.room.id),
    );
    if (mounted && updated == true) _reload();
  }

  Future<void> _createTenancy(RoomDetail detail) async {
    if (!detail.canCreateTenancy) {
      _showMessage('Không thể tạo hợp đồng khi dữ liệu phòng chưa nhất quán.');
      return;
    }
    if (!detail.businessDataAvailable) {
      final roomCubit = context.read<RoomCubit>();
      if (roomCubit.state is! RoomLoaded) await roomCubit.load();
      if (!mounted) return;
      final state = roomCubit.state;
      if (state is RoomFailure) {
        _showMessage(state.message);
        return;
      }
      if (state is! RoomLoaded ||
          !state.inventory.rooms.any(
            (room) =>
                room.id == detail.room.id && room.status == RoomStatus.vacant,
          )) {
        _showMessage('Phòng này không còn trống. Vui lòng tải lại.');
        return;
      }
      final repository = context.read<OwnerContractRepository>();
      final id = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => BlocProvider(
          create: (_) => OwnerContractCreateCubit(repository),
          child: OwnerContractCreateDialog(
            inventory: state.inventory,
            initialRoom: detail.room,
          ),
        ),
      );
      if (!mounted || id == null) return;
      await roomCubit.load();
      if (!mounted) return;
      _reload();
      _showMessage('Đã tạo hợp đồng.');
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

  Future<void> _recordUtilities(RoomDetail detail) async {
    final now = DateTime.now();
    final periodStart = DateTime(now.year, now.month);
    final draft = await showDialog<_UtilityDraft>(
      context: context,
      builder: (_) => _UtilityDialog(
        readings: detail.utilityReadings,
        initialPeriodStart: periodStart,
      ),
    );
    if (draft == null || !mounted) return;
    await _runAction(
      () => context.read<RoomCubit>().addUtilityReading(
        roomId: widget.roomId,
        electricityKwh: draft.electricityKwh,
        waterM3: draft.waterM3,
        note: draft.note,
        initialElectricityPreviousReading:
            draft.initialElectricityPreviousReading,
        initialWaterPreviousReading: draft.initialWaterPreviousReading,
        periodStart: draft.periodStart,
      ),
      'Đã xác nhận và lưu chỉ số điện nước.',
    );
  }

  Future<void> _createInvoice() async {
    final detail = await _detailFuture;
    if (!mounted || detail == null) return;
    final created = await Navigator.of(context).pushNamed<String>(
      AppRoutes.billCreate,
      arguments: InvoiceCreationRouteArguments(
        propertyId: detail.room.propertyId,
        roomId: detail.room.id,
      ),
    );
    if (!mounted || created == null) return;
    _reload();
    _showMessage('Đã tạo hóa đơn.');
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

  Future<void> _deleteUtilityReading(
    RoomDetail detail,
    String readingId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa chỉ số chưa sử dụng?'),
        content: const Text(
          'Chỉ số chỉ được xóa nếu chưa nằm trong hóa đơn, chưa có điều chỉnh và chưa được kỳ sau sử dụng. Lịch sử thao tác sẽ được lưu lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kiểm tra và xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runAction(
      () => context.read<RoomCubit>().deleteUtilityReading(
        propertyId: detail.property.id,
        readingId: readingId,
      ),
      'Đã xóa chỉ số chưa sử dụng.',
    );
  }

  Future<void> _showTenantDetails(RoomDetail detail) async {
    final tenant = detail.tenant;
    if (tenant == null) return;
    await Navigator.of(
      context,
    ).pushNamed(AppRoutes.renterDetails, arguments: tenant.id);
    if (mounted) _reload();
  }

  Future<void> _showContractDetails(RoomDetail detail) async {
    final contract = detail.contract;
    if (contract == null) return;
    if (detail.tenancyDataAvailable) {
      await Navigator.of(
        context,
      ).pushNamed(AppRoutes.contractDetails, arguments: contract.id);
      if (mounted) _reload();
      return;
    }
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

  Future<void> _removeRoom(RoomDetail detail) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: RoomPalette.of(context).surface,
        title: const Text('Xóa hoặc lưu trữ phòng?'),
        content: Text(
          'Phòng ${detail.room.code} chỉ bị xóa vĩnh viễn khi chưa có hợp đồng, hóa đơn, chỉ số, dịch vụ áp dụng hoặc yêu cầu sửa chữa. Nếu có lịch sử, phòng được lưu trữ. Hợp đồng đang hiệu lực hoặc hóa đơn chưa thanh toán sẽ chặn thao tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                final action = await context.read<RoomCubit>().removeRoom(
                  detail.room.id,
                  archive: false,
                );
                if (!mounted) return;
                Navigator.of(context).pop();
                _showMessage(
                  action == RoomRemovalAction.archived
                      ? 'Đã lưu trữ phòng; lịch sử được giữ nguyên.'
                      : 'Đã xóa phòng chưa phát sinh lịch sử.',
                );
              } catch (error) {
                if (mounted) {
                  _showMessage(
                    error.toString().replaceFirst('Bad state: ', ''),
                  );
                }
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: RoomPalette.of(context).red,
            ),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
  }
}

String _linkLabel(TenantLinkState state) => switch (state) {
  TenantLinkState.linked => 'Đã liên kết RentFlow',
  TenantLinkState.pending => 'Chờ chủ nhà phê duyệt',
  TenantLinkState.unknown => 'Chưa liên kết (chưa xác định tài khoản)',
};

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
    required this.onDeleteReading,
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
  final ValueChanged<String> onDeleteReading;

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
                      _ => _RoomHistoryTab(
                        detail: detail,
                        onDeleteReading: onDeleteReading,
                      ),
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
      onTap: asset.isEmpty
          ? null
          : () => showDialog<void>(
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
                        if (asset.isNotEmpty)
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
            if (asset.isNotEmpty)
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
            if (asset.isNotEmpty)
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
            if (asset.isNotEmpty)
              Positioned(
                right: 12,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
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
                value: detail.room.floor == null
                    ? 'Chưa cập nhật tầng'
                    : 'Tầng ${detail.room.floor}',
              ),
            ),
            Expanded(
              child: _OverviewItem(
                icon: Icons.open_in_full_rounded,
                value: '${detail.room.areaSqm} m²',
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
              _DetailLine(
                icon: Icons.notes_rounded,
                label: 'Ghi chú',
                value: detail.room.note.isEmpty
                    ? 'Chưa có ghi chú'
                    : detail.room.note,
                isLast: true,
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final palette = RoomPalette.of(context);
                  final deleteButton = OutlinedButton.icon(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text(
                      'Xóa hoặc lưu trữ phòng',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.red,
                      side: BorderSide(color: palette.border),
                      minimumSize: const Size.fromHeight(46),
                    ),
                  );
                  return SizedBox(
                    width: constraints.maxWidth,
                    child: deleteButton,
                  );
                },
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
          if (detail.tenancyInconsistent)
            const _EmptyRecord(
              title: 'Dữ liệu phòng và hợp đồng chưa nhất quán',
              actionLabel: 'Vui lòng kiểm tra lại dữ liệu.',
              icon: Icons.warning_amber_rounded,
            )
          else if (!detail.businessDataAvailable &&
              !detail.tenancyDataAvailable)
            const _EmptyRecord(
              title: 'Dữ liệu người thuê chưa được kết nối',
              actionLabel: 'Thông tin sẽ hiển thị sau khi kết nối.',
              icon: Icons.person_outline_rounded,
            )
          else if (tenant == null)
            _EmptyRecord(
              title: 'Chưa có người thuê',
              actionLabel: 'Thêm người thuê / tạo hợp đồng',
              icon: Icons.person_add_alt_1_rounded,
              onPressed: detail.canCreateTenancy ? onCreateTenancy : null,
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
                            if (detail.tenancyDataAvailable) ...[
                              if (tenant.email?.isNotEmpty == true)
                                Text(
                                  tenant.email!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: RoomPalette.of(
                                          context,
                                        ).secondary,
                                      ),
                                ),
                              Text(
                                'Đang thuê · ${_linkLabel(tenant.linkState)}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: RoomPalette.of(context).secondary,
                                    ),
                              ),
                            ],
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
          if (detail.tenancyInconsistent)
            const _EmptyRecord(
              title: 'Dữ liệu phòng và hợp đồng chưa nhất quán',
              actionLabel: 'Vui lòng kiểm tra lại dữ liệu.',
              icon: Icons.warning_amber_rounded,
            )
          else if (!detail.businessDataAvailable &&
              !detail.tenancyDataAvailable)
            const _EmptyRecord(
              title: 'Dữ liệu hợp đồng chưa được kết nối',
              actionLabel: 'Thông tin sẽ hiển thị sau khi kết nối.',
              icon: Icons.description_outlined,
            )
          else if (contract == null)
            _EmptyRecord(
              title: 'Chưa có hợp đồng',
              actionLabel: detail.canCreateTenancy
                  ? 'Tạo hợp đồng'
                  : 'Chưa có hợp đồng liên kết',
              icon: Icons.note_add_outlined,
              onPressed: detail.canCreateTenancy ? onCreateTenancy : null,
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
            ),
            if (detail.tenancyDataAvailable) ...[
              const _DetailLine(
                icon: Icons.verified_outlined,
                label: 'Trạng thái',
                value: 'Đang hiệu lực',
              ),
              _DetailLine(
                icon: Icons.payments_outlined,
                label: 'Giá thuê hợp đồng',
                value: '${formatVnd(contract.monthlyRentVnd!)} đ/tháng',
              ),
              _DetailLine(
                icon: Icons.account_balance_wallet_outlined,
                label: 'Tiền đặt cọc',
                value: '${formatVnd(contract.depositVnd)} đ',
                isLast: true,
              ),
              TextButton(
                onPressed: onOpenContract,
                child: const Text('Xem chi tiết hợp đồng'),
              ),
            ],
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
  const _RoomHistoryTab({required this.detail, required this.onDeleteReading});

  final RoomDetail detail;
  final ValueChanged<String> onDeleteReading;

  @override
  Widget build(BuildContext context) {
    return RoomPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RoomSectionTitle('Lịch sử phòng'),
          const SizedBox(height: 10),
          if (detail.utilityReadings.isEmpty)
            const _EmptyRecord(
              title: 'Chưa có lịch sử chỉ số điện nước',
              actionLabel: 'Chỉ số đã xác nhận sẽ hiển thị tại đây',
              icon: Icons.history_rounded,
            )
          else
            for (final reading in detail.utilityReadings)
              _UtilityHistoryCard(
                reading: reading,
                onDeleteReading: onDeleteReading,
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

class _UtilityHistoryCard extends StatelessWidget {
  const _UtilityHistoryCard({
    required this.reading,
    required this.onDeleteReading,
  });

  final UtilityReadingRecord reading;
  final ValueChanged<String> onDeleteReading;

  @override
  Widget build(BuildContext context) {
    String meterValue({
      required int? previous,
      required int? current,
      required int? consumed,
      required String unit,
    }) {
      if (current == null) return 'Chưa ghi nhận';
      final before = previous == null ? '—' : '$previous';
      final usage = consumed == null ? '' : ' · Tiêu thụ $consumed $unit';
      return '$before → $current $unit$usage';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RoomPalette.of(context).background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RoomPalette.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Kỳ ${reading.billingPeriod ?? '${reading.recordedAt.month.toString().padLeft(2, '0')}/${reading.recordedAt.year}'}',
                  style: TextStyle(
                    color: RoomPalette.of(context).text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                'Đã xác nhận',
                style: TextStyle(
                  color: RoomPalette.of(context).cyan,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          _SheetLine(
            label: 'Điện',
            value: meterValue(
              previous: reading.electricityPreviousReading,
              current: reading.electricityKwh,
              consumed: reading.electricityConsumption,
              unit: 'kWh',
            ),
          ),
          if (reading.electricityReadingId != null ||
              reading.waterReadingId != null)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 4,
                children: [
                  if (reading.electricityReadingId != null)
                    TextButton.icon(
                      onPressed: () =>
                          onDeleteReading(reading.electricityReadingId!),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Xóa điện'),
                    ),
                  if (reading.waterReadingId != null)
                    TextButton.icon(
                      onPressed: () => onDeleteReading(reading.waterReadingId!),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Xóa nước'),
                    ),
                ],
              ),
            ),
          _SheetLine(
            label: 'Nước',
            value: meterValue(
              previous: reading.waterPreviousReading,
              current: reading.waterM3,
              consumed: reading.waterConsumption,
              unit: 'm³',
            ),
          ),
          if (reading.note.isNotEmpty)
            Text(
              reading.note,
              style: TextStyle(
                color: RoomPalette.of(context).muted,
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
    required this.showCreateTenancy,
    this.onCreateTenancy,
  });

  final VoidCallback? onRecordUtilities;
  final VoidCallback? onCreateInvoice;
  final bool showCreateTenancy;
  final VoidCallback? onCreateTenancy;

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
          if (showCreateTenancy) ...[
            const SizedBox(width: 8),
            Expanded(
              child: _QuickActionButton(
                icon: Icons.person_add_alt_1_rounded,
                label: 'Tạo hợp đồng',
                onTap: onCreateTenancy,
              ),
            ),
          ],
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
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final foreground = onTap == null
        ? RoomPalette.of(context).muted
        : primary
        ? RoomPalette.of(context).text
        : RoomPalette.of(context).secondary;
    return Material(
      color: primary && onTap != null
          ? RoomPalette.of(context).blue
          : RoomPalette.of(context).surface,
      borderRadius: BorderRadius.circular(13),
      child: Tooltip(
        message: onTap == null ? 'Chức năng chưa được kết nối.' : '',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: primary && onTap != null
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
            currency: true,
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
              parseVndAmount(_depositController.text)!,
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
  const _UtilityDraft({
    required this.electricityKwh,
    required this.waterM3,
    required this.note,
    required this.periodStart,
    this.initialElectricityPreviousReading,
    this.initialWaterPreviousReading,
  });

  final int electricityKwh;
  final int waterM3;
  final String note;
  final DateTime periodStart;
  final int? initialElectricityPreviousReading;
  final int? initialWaterPreviousReading;
}

class _UtilityDialog extends StatefulWidget {
  const _UtilityDialog({
    required this.readings,
    required this.initialPeriodStart,
  });

  final List<UtilityReadingRecord> readings;
  final DateTime initialPeriodStart;

  @override
  State<_UtilityDialog> createState() => _UtilityDialogState();
}

class _UtilityDialogState extends State<_UtilityDialog> {
  final _formKey = GlobalKey<FormState>();
  final _electricityController = TextEditingController();
  final _waterController = TextEditingController();
  final _previousElectricityController = TextEditingController();
  final _previousWaterController = TextEditingController();
  final _noteController = TextEditingController(text: 'Kỳ hiện tại');
  bool _enterConsumption = false;
  late DateTime _periodStart;

  String get _billingPeriod =>
      '${_periodStart.month.toString().padLeft(2, '0')}/${_periodStart.year}';

  UtilityReadingRecord? _latestBefore(
    int? Function(UtilityReadingRecord) value,
  ) {
    final eligible =
        widget.readings
            .where(
              (reading) =>
                  reading.effectivePeriodStart.isBefore(_periodStart) &&
                  value(reading) != null,
            )
            .toList()
          ..sort(
            (left, right) =>
                right.effectivePeriodStart.compareTo(left.effectivePeriodStart),
          );
    return eligible.isEmpty ? null : eligible.first;
  }

  int? get _previousElectricity =>
      _latestBefore((reading) => reading.electricityKwh)?.electricityKwh;

  int? get _previousWater =>
      _latestBefore((reading) => reading.waterM3)?.waterM3;

  bool get _periodAlreadyRecorded => widget.readings.any(
    (reading) => reading.effectivePeriodStart.isAtSameMomentAs(_periodStart),
  );

  bool get _periodIsNotLatest => widget.readings.any(
    (reading) => !reading.effectivePeriodStart.isBefore(_periodStart),
  );

  String? get _periodError {
    if (_periodAlreadyRecorded) return 'Kỳ $_billingPeriod đã có chỉ số.';
    if (_periodIsNotLatest) {
      return 'Chỉ có thể ghi kỳ sau kỳ gần nhất đã xác nhận.';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _periodStart = DateTime(
      widget.initialPeriodStart.year,
      widget.initialPeriodStart.month,
    );
    _syncPreviousReadings();
  }

  void _syncPreviousReadings() {
    final electricity = _previousElectricity;
    final water = _previousWater;
    if (electricity == null) {
      _previousElectricityController.clear();
    } else {
      _previousElectricityController.text = '$electricity';
    }
    if (water == null) {
      _previousWaterController.clear();
    } else {
      _previousWaterController.text = '$water';
    }
  }

  Future<void> _selectPeriod() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _periodStart,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
      helpText: 'Chọn kỳ ghi chỉ số',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _periodStart = DateTime(selected.year, selected.month);
      _syncPreviousReadings();
    });
  }

  @override
  void dispose() {
    _electricityController.dispose();
    _waterController.dispose();
    _previousElectricityController.dispose();
    _previousWaterController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: RoomPalette.of(context).surface,
    title: const Text('Ghi chỉ số điện nước'),
    content: Form(
      key: _formKey,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.55,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _selectPeriod,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text('Kỳ ghi nhận: $_billingPeriod'),
                  style: TextButton.styleFrom(
                    foregroundColor: RoomPalette.of(context).blue,
                  ),
                ),
              ),
              if (_periodError case final error?)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      error,
                      style: TextStyle(color: RoomPalette.of(context).red),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.speed_outlined),
                    label: Text('Chỉ số công tơ'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.bolt_outlined),
                    label: Text('Số đã dùng'),
                  ),
                ],
                selected: {_enterConsumption},
                onSelectionChanged: (selection) =>
                    setState(() => _enterConsumption = selection.single),
              ),
              const SizedBox(height: 12),
              if (_previousElectricity == null)
                _dialogField(
                  context,
                  _previousElectricityController,
                  'Chỉ số điện bàn giao (kWh)',
                  keyboardType: TextInputType.number,
                  minimumValue: 0,
                )
              else
                _dialogField(
                  context,
                  _previousElectricityController,
                  'Chỉ số điện kỳ trước (kWh)',
                  keyboardType: TextInputType.number,
                  minimumValue: 0,
                  readOnly: true,
                ),
              const SizedBox(height: 12),
              _dialogField(
                context,
                _electricityController,
                _enterConsumption
                    ? 'Điện đã dùng trong kỳ (kWh)'
                    : 'Chỉ số điện hiện tại (kWh)',
                keyboardType: TextInputType.number,
                minimumValue: 0,
                validator: (value) => _enterConsumption
                    ? _validateConsumption(
                        value,
                        _previousElectricity ??
                            int.tryParse(_previousElectricityController.text),
                        'điện',
                      )
                    : _validateCurrent(
                        value,
                        _previousElectricity ??
                            int.tryParse(_previousElectricityController.text),
                        'điện',
                      ),
              ),
              const SizedBox(height: 12),
              if (_previousWater == null)
                _dialogField(
                  context,
                  _previousWaterController,
                  'Chỉ số nước bàn giao (m³)',
                  keyboardType: TextInputType.number,
                  minimumValue: 0,
                )
              else
                _dialogField(
                  context,
                  _previousWaterController,
                  'Chỉ số nước kỳ trước (m³)',
                  keyboardType: TextInputType.number,
                  minimumValue: 0,
                  readOnly: true,
                ),
              const SizedBox(height: 12),
              _dialogField(
                context,
                _waterController,
                _enterConsumption
                    ? 'Nước đã dùng trong kỳ (m³)'
                    : 'Chỉ số nước hiện tại (m³)',
                keyboardType: TextInputType.number,
                minimumValue: 0,
                validator: (value) => _enterConsumption
                    ? _validateConsumption(
                        value,
                        _previousWater ??
                            int.tryParse(_previousWaterController.text),
                        'nước',
                      )
                    : _validateCurrent(
                        value,
                        _previousWater ??
                            int.tryParse(_previousWaterController.text),
                        'nước',
                      ),
              ),
              const SizedBox(height: 12),
              _dialogField(context, _noteController, 'Ghi chú'),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _periodError != null
            ? null
            : () {
                if (!(_formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(
                  context,
                  _UtilityDraft(
                    electricityKwh: _storedReading(
                      _electricityController.text,
                      _previousElectricity ??
                          int.parse(_previousElectricityController.text),
                    ),
                    waterM3: _storedReading(
                      _waterController.text,
                      _previousWater ??
                          int.parse(_previousWaterController.text),
                    ),
                    note: _noteController.text.trim(),
                    periodStart: _periodStart,
                    initialElectricityPreviousReading:
                        _previousElectricity == null
                        ? int.parse(_previousElectricityController.text)
                        : null,
                    initialWaterPreviousReading: _previousWater == null
                        ? int.parse(_previousWaterController.text)
                        : null,
                  ),
                );
              },
        style: FilledButton.styleFrom(
          backgroundColor: RoomPalette.of(context).blue,
        ),
        child: const Text('Xác nhận chỉ số'),
      ),
    ],
  );

  String? _validateCurrent(String? value, int? previous, String meter) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập chỉ số $meter.';
    }
    final current = int.tryParse(value.trim());
    if (current == null || current < 0) {
      return 'Vui lòng nhập số nguyên không âm.';
    }
    if (previous == null) return 'Vui lòng nhập chỉ số bàn giao.';
    if (current < previous) {
      return 'Chỉ số mới không được nhỏ hơn chỉ số kỳ trước.';
    }
    return null;
  }

  String? _validateConsumption(String? value, int? previous, String meter) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập lượng $meter đã dùng.';
    }
    final quantity = int.tryParse(value.trim());
    if (quantity == null || quantity < 0 || previous == null) {
      return 'Vui lòng nhập số nguyên không âm và chỉ số bàn giao.';
    }
    if (quantity > 9000000000000000 - previous) {
      return 'Lượng dùng vượt giới hạn cho phép.';
    }
    return null;
  }

  int _storedReading(String value, int previous) {
    final entered = int.parse(value.trim());
    return _enterConsumption ? previous + entered : entered;
  }
}

Widget _dialogField(
  BuildContext context,
  TextEditingController controller,
  String label, {
  TextInputType keyboardType = TextInputType.text,
  int? minimumValue,
  bool currency = false,
  bool readOnly = false,
  String? Function(String?)? validator,
}) {
  return TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    readOnly: readOnly,
    inputFormatters: currency ? const [VndInputFormatter()] : null,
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
    validator:
        validator ??
        (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Vui lòng nhập $label.';
          }
          if (keyboardType == TextInputType.number) {
            final number = currency
                ? parseVndAmount(value)
                : int.tryParse(value.trim());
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
  const _DetailError({
    required this.onBack,
    required this.onRetry,
    required this.message,
  });

  final VoidCallback onBack;
  final VoidCallback onRetry;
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
          Text(message, style: TextStyle(color: RoomPalette.of(context).text)),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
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
