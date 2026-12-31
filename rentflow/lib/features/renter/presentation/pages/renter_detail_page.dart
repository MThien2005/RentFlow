import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/renter_records.dart';
import '../bloc/renter_detail_cubit.dart';
import '../widgets/renter_widgets.dart';

class RenterDetailPage extends StatefulWidget {
  const RenterDetailPage({
    required this.renterId,
    this.canEdit = true,
    this.canRemoveProfile = false,
    super.key,
  });

  final String renterId;
  final bool canEdit;
  final bool canRemoveProfile;

  @override
  State<RenterDetailPage> createState() => _RenterDetailPageState();
}

class _RenterDetailPageState extends State<RenterDetailPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  bool _removing = false;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).pushNamed(
      AppRoutes.renterForm,
      arguments: RenterFormRouteArguments(renterId: widget.renterId),
    );
    if (saved == true && mounted) {
      context.read<RenterDetailCubit>().load(widget.renterId);
    }
  }

  Future<void> _removeOrArchive() async {
    if (_removing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa hoặc lưu trữ hồ sơ?'),
        content: const Text(
          'Hồ sơ chưa từng được dùng mới có thể xóa vĩnh viễn. Hồ sơ có lịch sử sẽ được lưu trữ. Hợp đồng đang hiệu lực, hóa đơn còn dư, yêu cầu sửa chữa đang mở hoặc lời mời đang xử lý sẽ chặn thao tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removing = true);
    try {
      final action = await context
          .read<RenterDetailCubit>()
          .removeOrArchive(widget.renterId);
      if (!mounted) return;
      Navigator.of(context).pop(action);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Không thể xử lý hồ sơ: $error')));
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = context.watch<RenterDetailCubit>().state;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: Text(
          'Chi tiết người thuê',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (state is RenterDetailLoaded && widget.canEdit)
            IconButton(
              tooltip: 'Chỉnh sửa',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _edit,
            ),
          if (state is RenterDetailLoaded &&
              widget.canRemoveProfile &&
              state.detail.profile.status != RenterStatus.archived)
            IconButton(
              tooltip: 'Xóa hoặc lưu trữ hồ sơ',
              onPressed: _removing ? null : _removeOrArchive,
              icon: _removing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      bottomNavigationBar: state is RenterDetailLoaded
          ? AnimatedBuilder(
              animation: _tabs,
              builder: (context, _) => _tabs.index == 0
                  ? const _ContactBar()
                  : const SizedBox.shrink(),
            )
          : null,
      body: switch (state) {
        RenterDetailLoading() => Center(
          child: CircularProgressIndicator(color: palette.blue),
        ),
        RenterDetailFailure(:final message) => RenterMessage(
          icon: Icons.error_outline_rounded,
          title: message,
          actionLabel: 'Thử lại',
          onAction: () =>
              context.read<RenterDetailCubit>().load(widget.renterId),
        ),
        RenterDetailLoaded(:final detail) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
              child: _Header(profile: detail.profile),
            ),
            TabBar(
              controller: _tabs,
              labelColor: palette.blue,
              unselectedLabelColor: palette.secondary,
              indicatorColor: palette.blue,
              dividerColor: palette.border,
              labelStyle: const TextStyle(fontWeight: FontWeight.w800),
              tabs: const [
                Tab(text: 'Thông tin'),
                Tab(text: 'Hợp đồng'),
                Tab(text: 'Thanh toán'),
                Tab(text: 'Lịch sử'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _scroll(_InfoTab(profile: detail.profile)),
                  _scroll(_ContractTab(profile: detail.profile)),
                  _scroll(_PaymentTab(detail: detail)),
                  _scroll(_HistoryTab(entries: detail.history)),
                ],
              ),
            ),
          ],
        ),
      },
    );
  }

  Widget _scroll(Widget child) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: child,
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.profile});

  final RenterProfile profile;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
        gradient: LinearGradient(
          colors: [
            palette.blue.withValues(alpha: .2),
            palette.cyan.withValues(alpha: .07),
          ],
        ),
      ),
      child: Row(
        children: [
          RenterAvatar(name: profile.fullName, size: 70),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                RenterStatusBadge(status: profile.status),
                const SizedBox(height: 6),
                Text(
                  profile.roomLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.secondary,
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

class _InfoTab extends StatelessWidget {
  const _InfoTab({required this.profile});

  final RenterProfile profile;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final contract = profile.contract;
    final remaining = contract?.daysRemaining;
    final left =
        profile.status == RenterStatus.left ||
        profile.status == RenterStatus.archived;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RenterGroupTitle(
          icon: Icons.person_outline_rounded,
          title: 'Thông tin cá nhân',
        ),
        RenterInfoGroup(
          rows: [
            RenterInfoRow(
              icon: Icons.badge_outlined,
              label: 'Họ và tên',
              value: profile.fullName,
            ),
            RenterInfoRow(
              icon: Icons.cake_outlined,
              label: 'Ngày sinh',
              value: profile.birthDate == null
                  ? 'Chưa cập nhật'
                  : '${formatDate(profile.birthDate!)} (${profile.age} tuổi)',
            ),
            RenterInfoRow(
              icon: Icons.wc_rounded,
              label: 'Giới tính',
              value: renterGenderLabel(profile.gender),
            ),
            RenterInfoRow(
              icon: Icons.credit_card_outlined,
              label: 'CCCD',
              value: profile.nationalId.isEmpty
                  ? 'Chưa cập nhật'
                  : profile.nationalId,
            ),
            RenterInfoRow(
              icon: Icons.location_on_outlined,
              label: 'Quê quán',
              value: profile.hometown.isEmpty
                  ? 'Chưa cập nhật'
                  : profile.hometown,
            ),
            RenterInfoRow(
              icon: Icons.phone_outlined,
              label: 'Số điện thoại',
              value: profile.phone.isEmpty ? 'Chưa cập nhật' : profile.phone,
            ),
            RenterInfoRow(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: profile.email.isEmpty ? 'Chưa cập nhật' : profile.email,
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
              value: profile.roomCode.isEmpty
                  ? 'Chưa cập nhật'
                  : profile.roomCode,
            ),
            RenterInfoRow(
              icon: Icons.apartment_rounded,
              label: 'Nhà trọ',
              value: profile.propertyName.isEmpty
                  ? 'Chưa cập nhật'
                  : profile.propertyName,
            ),
            RenterInfoRow(
              icon: Icons.login_rounded,
              label: 'Ngày vào ở',
              value: profile.moveInDate == null
                  ? 'Chưa cập nhật'
                  : formatDate(profile.moveInDate!),
            ),
            if (contract != null)
              RenterInfoRow(
                icon: Icons.event_available_outlined,
                label: left ? 'Ngày rời đi' : 'Dự kiến hết hạn',
                value: formatDate(contract.endDate),
                suffix: left || remaining == null
                    ? null
                    : remaining >= 0
                    ? '(còn $remaining ngày)'
                    : '(quá hạn ${-remaining} ngày)',
                suffixColor: remaining != null && remaining <= 45
                    ? palette.amber
                    : palette.green,
              ),
          ],
        ),
      ],
    );
  }
}

class _ContactBar extends StatelessWidget {
  const _ContactBar();

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showRenterPlaceholder(context, 'Nhắn tin'),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Nhắn tin'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.text,
                    side: BorderSide(color: palette.border),
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showRenterPlaceholder(context, 'Gọi điện'),
                  icon: const Icon(Icons.call_outlined),
                  label: const Text('Gọi điện'),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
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

class _ContractTab extends StatelessWidget {
  const _ContractTab({required this.profile});

  final RenterProfile profile;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    final contract = profile.contract;
    if (contract == null) {
      return const RenterMessage(
        icon: Icons.description_outlined,
        title: 'Người thuê này chưa có hợp đồng.',
      );
    }
    final active = contract.state == RenterContractState.active;
    final stateColor = active ? palette.green : palette.red;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RenterGroupTitle(
          icon: Icons.description_outlined,
          title: 'Hợp đồng thuê',
        ),
        RoomPanel(
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.blue.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.description_outlined, color: palette.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          contract.id,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: palette.text,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: stateColor.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            active ? 'Đang hiệu lực' : 'Đã kết thúc',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: stateColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Thời hạn: ${formatDate(contract.startDate)} – ${formatDate(contract.endDate)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        RenterInfoGroup(
          rows: [
            RenterInfoRow(
              icon: Icons.event_outlined,
              label: 'Ngày ký',
              value: formatDate(contract.signedAt),
            ),
            RenterInfoRow(
              icon: Icons.payments_outlined,
              label: 'Giá thuê',
              value: '${formatVnd(contract.monthlyRentVnd)} đ/tháng',
            ),
            RenterInfoRow(
              icon: Icons.layers_outlined,
              label: 'Đặt cọc',
              value: '${formatVnd(contract.depositVnd)} đ',
            ),
            RenterInfoRow(
              icon: Icons.attach_file_rounded,
              label: 'Tệp hợp đồng',
              value: 'Xem hợp đồng (PDF)',
              valueColor: palette.blue,
              onTap: () => showRenterPlaceholder(context, 'Xem hợp đồng PDF'),
            ),
          ],
        ),
        if (active) ...[
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => showRenterPlaceholder(context, 'Gia hạn hợp đồng'),
            icon: const Icon(Icons.description_outlined),
            label: const Text('Gia hạn hợp đồng'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.blue,
              side: BorderSide(color: palette.blue),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () =>
                showRenterPlaceholder(context, 'Chấm dứt hợp đồng'),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Chấm dứt hợp đồng'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.red,
              side: BorderSide(color: palette.red),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PaymentTab extends StatelessWidget {
  const _PaymentTab({required this.detail});

  final RenterDetail detail;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    if (detail.invoices.isEmpty) {
      return const RenterMessage(
        icon: Icons.receipt_long_outlined,
        title: 'Chưa có hóa đơn nào.',
      );
    }
    Widget total(String label, int amount, Color color) => Expanded(
      child: RoomPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.secondary,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${formatVnd(amount)} đ',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            total('Đã thanh toán', detail.paidTotalVnd, palette.green),
            const SizedBox(width: 10),
            total('Chưa thanh toán', detail.unpaidTotalVnd, palette.amber),
          ],
        ),
        const SizedBox(height: 20),
        const RenterGroupTitle(
          icon: Icons.receipt_long_outlined,
          title: 'Hóa đơn',
        ),
        for (final invoice in detail.invoices) ...[
          RoomPanel(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hóa đơn ${invoice.billingPeriod}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: palette.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Hạn: ${formatDate(invoice.dueDate)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${formatVnd(invoice.amountVnd)} đ',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: palette.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      invoice.paid ? 'Đã thanh toán' : 'Chưa thanh toán',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: invoice.paid ? palette.green : palette.amber,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.entries});

  final List<RenterHistoryEntry> entries;

  IconData _icon(RenterHistoryKind kind) => switch (kind) {
    RenterHistoryKind.contract => Icons.description_outlined,
    RenterHistoryKind.moveIn => Icons.login_rounded,
    RenterHistoryKind.payment => Icons.check_circle_outline_rounded,
    RenterHistoryKind.overdue => Icons.schedule_rounded,
    RenterHistoryKind.moveOut => Icons.logout_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    if (entries.isEmpty) {
      return const RenterMessage(
        icon: Icons.history_rounded,
        title: 'Chưa có lịch sử hoạt động.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RenterGroupTitle(icon: Icons.history_rounded, title: 'Lịch sử'),
        for (final entry in entries) ...[
          RoomPanel(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(_icon(entry.kind), color: palette.blue, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: palette.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (entry.description != null || entry.amountVnd != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            entry.description ??
                                '${formatVnd(entry.amountVnd!)} đ',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.secondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatDate(entry.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
