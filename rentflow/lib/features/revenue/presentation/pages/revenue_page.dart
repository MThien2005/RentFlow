import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/revenue_report.dart';
import '../bloc/revenue_cubit.dart';
import '../widgets/revenue_widgets.dart';

class RevenuePage extends StatelessWidget {
  const RevenuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Quản lý doanh thu'),
      bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 4),
      body: BlocBuilder<RevenueCubit, RevenueState>(
        builder: (context, state) => switch (state) {
          RevenueLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          RevenueFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<RevenueCubit>().load(),
          ),
          RevenueLoaded() => _Body(state: state),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state});

  final RevenueLoaded state;

  Future<void> _pickRange(BuildContext context) async {
    final cubit = context.read<RevenueCubit>();
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (range != null) cubit.selectRange(range.start, range.end);
  }

  Future<void> _pickProperty(BuildContext context) async {
    final cubit = context.read<RevenueCubit>();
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
    final theme = Theme.of(context);
    final cubit = context.read<RevenueCubit>();
    final report = state.report;
    final change = report.changePercent;
    final sourceTotal = report.bySource.values.fold(0, (a, b) => a + b);
    final propertyTotal = report.byProperty.fold(0, (a, b) => a + b.amount);
    final sources = [
      (OwnerFeeType.rent, 'Tiền phòng', palette.blue),
      (OwnerFeeType.electricity, 'Tiền điện', palette.amber),
      (OwnerFeeType.water, 'Tiền nước', palette.cyan),
      (OwnerFeeType.service, 'Phí dịch vụ', palette.green),
      (OwnerFeeType.other, 'Khoản thu khác', palette.muted),
    ];
    return RefreshIndicator(
      color: palette.blue,
      backgroundColor: palette.surface,
      onRefresh: cubit.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (kind, label) in [
                          (RevenuePeriodKind.thisMonth, 'Tháng này'),
                          (RevenuePeriodKind.lastMonth, 'Tháng trước'),
                          (RevenuePeriodKind.thisYear, 'Năm nay'),
                          (RevenuePeriodKind.custom, 'Khoảng thời gian'),
                        ]) ...[
                          ChoiceChip(
                            label: Text(label),
                            selected: state.kind == kind,
                            onSelected: (_) => kind == RevenuePeriodKind.custom
                                ? _pickRange(context)
                                : cubit.selectKind(kind),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${formatDate(report.period.start)} – '
                          '${formatDate(report.period.end.subtract(const Duration(days: 1)))}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.secondary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _pickProperty(context),
                        icon: const Icon(Icons.filter_alt_outlined, size: 18),
                        label: Text(
                          state.propertyId == null
                              ? 'Tất cả nhà'
                              : state.directory.properties
                                    .firstWhere((p) => p.id == state.propertyId)
                                    .name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  RoomPanel(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Doanh thu thực thu',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: palette.secondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${formatVnd(report.collected)}đ',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: palette.text,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          change == null
                              ? 'Kỳ trước chưa có doanh thu để so sánh'
                              : '${change >= 0 ? '▲' : '▼'} '
                                    '${change.abs().toStringAsFixed(1)}% so với kỳ trước '
                                    '(${formatVnd(report.previousCollected)}đ)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: change == null
                                ? palette.muted
                                : change >= 0
                                ? palette.green
                                : palette.red,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Divider(height: 28),
                        Row(
                          children: [
                            Expanded(
                              child: _Stat(
                                label: 'Chưa thu',
                                value: '${formatVnd(report.uncollected)}đ',
                                color: palette.red,
                              ),
                            ),
                            Expanded(
                              child: _Stat(
                                label: 'Số hóa đơn',
                                value: '${report.invoiceCount}',
                                color: palette.text,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const RenterGroupTitle(
                    icon: Icons.bar_chart_rounded,
                    title: 'Biểu đồ doanh thu',
                  ),
                  RoomPanel(
                    padding: const EdgeInsets.all(16),
                    child: RevenueBarChart(points: report.monthly),
                  ),
                  const SizedBox(height: 20),
                  const RenterGroupTitle(
                    icon: Icons.pie_chart_outline_rounded,
                    title: 'Doanh thu theo nguồn',
                  ),
                  RoomPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        for (final (type, label, color) in sources)
                          if (type != OwnerFeeType.other ||
                              (report.bySource[type] ?? 0) > 0)
                            RevenueShareRow(
                              label: label,
                              amount: report.bySource[type] ?? 0,
                              total: sourceTotal,
                              color: color,
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const RenterGroupTitle(
                    icon: Icons.apartment_rounded,
                    title: 'Doanh thu theo nhà trọ',
                  ),
                  RoomPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        for (final item in report.byProperty)
                          RevenueShareRow(
                            label: item.label,
                            amount: item.amount,
                            total: propertyTotal,
                            color: palette.blue,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Chỉ hóa đơn đã thanh toán được tính là doanh thu thực thu.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
