import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../domain/entities/service_records.dart';
import '../bloc/service_cubit.dart';
import '../bloc/service_state.dart';
import '../widgets/service_info_card.dart';
import '../widgets/service_status_badge.dart';
import '../widgets/service_ui.dart';

class ServiceDetailPage extends StatelessWidget {
  const ServiceDetailPage({
    required this.serviceId,
    this.managerMode = false,
    super.key,
  });

  final String serviceId;
  final bool managerMode;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServiceCubit, ServiceState>(
      builder: (context, state) {
        final service = context.read<ServiceCubit>().serviceById(serviceId);
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Quay lại',
              onPressed: () => Navigator.of(context).maybePop<void>(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
            ),
            title: const Text('Chi tiết dịch vụ'),
            centerTitle: true,
            actions: [
              if (service != null)
                IconButton(
                  tooltip: 'Chỉnh sửa dịch vụ',
                  onPressed: () => Navigator.of(context).pushNamed<void>(
                    managerMode
                        ? AppRoutes.managerServiceEdit
                        : AppRoutes.serviceEdit,
                    arguments: service.id,
                  ),
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (service != null)
                PopupMenuButton<String>(
                  tooltip: 'Thao tác khác',
                  onSelected: (action) {
                    if (action == 'edit') {
                      Navigator.of(context).pushNamed<void>(
                        managerMode
                            ? AppRoutes.managerServiceEdit
                            : AppRoutes.serviceEdit,
                        arguments: service.id,
                      );
                    } else if (action == 'toggle') {
                      _changeServiceStatus(context, service);
                    } else if (action == 'remove') {
                      _removeService(context, service);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Chỉnh sửa dịch vụ'),
                    ),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(
                        service.status == ServiceStatus.active
                            ? 'Tạm dừng áp dụng'
                            : 'Khôi phục áp dụng',
                      ),
                    ),
                    if (!managerMode)
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('Xóa hoặc lưu trữ dịch vụ'),
                      ),
                  ],
                ),
            ],
          ),
          body: service == null
              ? _MissingService(isLoading: state.isLoading)
              : _ServiceDetails(service: service, state: state),
        );
      },
    );
  }
}

Future<void> _removeService(BuildContext context, ServiceItem service) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Xóa dịch vụ?'),
      content: const Text(
        'Dịch vụ chưa từng áp dụng sẽ được xóa. Nếu đã có phòng áp dụng hoặc hóa đơn sử dụng, RentFlow sẽ giữ lịch sử và ngừng áp dụng dịch vụ.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Tiếp tục'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    final action = await context.read<ServiceCubit>().removeService(service.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          action == 'DELETED'
              ? 'Đã xóa dịch vụ.'
              : 'Dịch vụ có lịch sử nên đã được lưu trữ và ngừng áp dụng.',
        ),
      ),
    );
    Navigator.of(context).pop();
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Không thể xử lý dịch vụ: $error')));
  }
}

Future<void> _changeServiceStatus(
  BuildContext context,
  ServiceItem service,
) async {
  final nextStatus = service.status == ServiceStatus.active
      ? ServiceStatus.paused
      : ServiceStatus.active;
  try {
    await context.read<ServiceCubit>().changeStatus(service.id, nextStatus);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${service.name}: ${nextStatus.label}.')),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Chưa thể cập nhật dịch vụ: $error')),
    );
  }
}

class _ServiceDetails extends StatelessWidget {
  const _ServiceDetails({required this.service, required this.state});

  final ServiceItem service;
  final ServiceState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final properties =
        state.catalog?.properties ?? const <ServicePropertyOption>[];
    final roomsCount = serviceAppliedRoomCount(service, properties);

    return SafeArea(
      top: false,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _OverviewCard(service: service),
                      const SizedBox(height: 23),
                      _SectionTitle('Thông tin chung'),
                      const SizedBox(height: 5),
                      _InfoGroup(
                        children: [
                          ServiceInfoCard(
                            label: 'Loại tính phí',
                            value: service.billingType.label,
                            icon: Icons.layers_outlined,
                          ),
                          ServiceInfoCard(
                            label: 'Đơn giá',
                            value: '${formatServicePrice(service.priceVnd)} đ',
                            icon: Icons.payments_outlined,
                          ),
                          ServiceInfoCard(
                            label: 'Đơn vị tính',
                            value: '/${service.unit}',
                            icon: Icons.straighten_rounded,
                          ),
                          if (service.description.isNotEmpty)
                            ServiceInfoCard(
                              label: 'Mô tả',
                              value: service.description,
                              icon: Icons.notes_rounded,
                            ),
                        ],
                      ),
                      const SizedBox(height: 23),
                      _SectionTitle('Phạm vi áp dụng'),
                      const SizedBox(height: 5),
                      _ScopeSummary(
                        service: service,
                        properties: properties,
                        roomCount: roomsCount,
                      ),
                      const SizedBox(height: 23),
                      _SectionTitle('Thống kê sử dụng'),
                      const SizedBox(height: 5),
                      _InfoGroup(
                        children: [
                          ServiceInfoCard(
                            label: 'Số phòng áp dụng',
                            value: '$roomsCount',
                            icon: Icons.apartment_rounded,
                          ),
                          ServiceInfoCard(
                            label: 'Đã tính trong hóa đơn',
                            value: service.invoicesCalculated == null
                                ? 'Chưa có dữ liệu'
                                : '${service.invoicesCalculated} hóa đơn',
                            icon: Icons.receipt_long_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 50,
                        child: service.status == ServiceStatus.active
                            ? OutlinedButton.icon(
                                onPressed: () =>
                                    _changeServiceStatus(context, service),
                                icon: const Icon(Icons.pause_circle_outline),
                                label: const Text('Tạm dừng áp dụng'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: colors.error,
                                  side: BorderSide(color: colors.error),
                                ),
                              )
                            : FilledButton.icon(
                                onPressed: () =>
                                    _changeServiceStatus(context, service),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('Khôi phục áp dụng'),
                              ),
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
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.service});

  final ServiceItem service;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final iconColor = ServiceVisuals.colorForName(service.name);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              ServiceVisuals.iconForName(service.name),
              color: iconColor,
              size: 25,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  service.billingType.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ServiceStatusBadge(status: service.status),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(context).textTheme.titleMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _InfoGroup extends StatelessWidget {
  const _InfoGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) Divider(height: 1, color: colors.outlineVariant),
            children[index],
          ],
        ],
      ),
    );
  }
}

class _ScopeSummary extends StatelessWidget {
  const _ScopeSummary({
    required this.service,
    required this.properties,
    required this.roomCount,
  });

  final ServiceItem service;
  final List<ServicePropertyOption> properties;
  final int roomCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final propertyMap = {for (final item in properties) item.id: item};
    final title = switch (service.scopeType) {
      ServiceScopeType.entireSystem => 'Toàn hệ thống',
      ServiceScopeType.selectedProperties =>
        service.propertyIds
            .map((id) => propertyMap[id]?.name)
            .whereType<String>()
            .join(', '),
      ServiceScopeType.selectedRooms => 'Phòng chỉ định',
    };
    final selectedRooms = [
      for (final property in properties)
        for (final room in property.rooms)
          if (service.roomIds.contains(room.id))
            '${property.name} · ${room.code}',
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 4, 13, 11),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          ServiceInfoCard(
            label: service.scopeType.label,
            value: '$roomCount phòng',
            icon: service.scopeType == ServiceScopeType.selectedRooms
                ? Icons.bed_outlined
                : Icons.layers_outlined,
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                title.isEmpty ? 'Chưa chọn nhà trọ' : title,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (service.scopeType == ServiceScopeType.selectedRooms &&
              selectedRooms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final room in selectedRooms)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(room),
                      backgroundColor: colors.surfaceContainerHighest,
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MissingService extends StatelessWidget {
  const _MissingService({required this.isLoading});

  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Không tìm thấy dịch vụ này.'),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Quay lại'),
          ),
        ],
      ),
    );
  }
}
