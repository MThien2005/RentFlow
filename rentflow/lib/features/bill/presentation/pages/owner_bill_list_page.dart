import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/invoice_creation.dart';
import '../../domain/entities/owner_invoice.dart';
import '../bloc/owner_bill_list_cubit.dart';
import '../widgets/owner_bill_widgets.dart';

class OwnerBillListPage extends StatefulWidget {
  const OwnerBillListPage({
    this.bottomNavigationBar = const OwnerBottomNavigation(selectedIndex: 4),
    this.detailRoute = AppRoutes.billDetails,
    this.createRoute,
    super.key,
  });

  final Widget bottomNavigationBar;
  final String detailRoute;
  final String? createRoute;

  @override
  State<OwnerBillListPage> createState() => _OwnerBillListPageState();
}

class _OwnerBillListPageState extends State<OwnerBillListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickProperty(OwnerBillListLoaded state) async {
    final cubit = context.read<OwnerBillListCubit>();
    final selected = await showOwnerPropertyPicker(
      context,
      properties: state.directory.properties,
      selectedId: state.propertyId,
    );
    if (selected != null) {
      cubit.filterByProperty(selected.isEmpty ? null : selected);
    }
  }

  Future<void> _open(String invoiceId) async {
    final cubit = context.read<OwnerBillListCubit>();
    final deleted = await Navigator.of(
      context,
    ).pushNamed(widget.detailRoute, arguments: invoiceId);
    if (!mounted) return;
    cubit.load();
    if (deleted == true) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Đã xóa hóa đơn.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Danh sách hóa đơn'),
      bottomNavigationBar: widget.bottomNavigationBar,
      floatingActionButton: widget.createRoute == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _createInvoice(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tạo hóa đơn'),
            ),
      body: BlocBuilder<OwnerBillListCubit, OwnerBillListState>(
        builder: (context, state) => switch (state) {
          OwnerBillListLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerBillListFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerBillListCubit>().load(),
          ),
          OwnerBillListLoaded() => _content(context, state, palette),
        },
      ),
    );
  }

  Future<void> _createInvoice(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final cubit = context.read<OwnerBillListCubit>();
    final current = cubit.state;
    if (current is! OwnerBillListLoaded ||
        current.directory.properties.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Chưa có nhà trọ để lập hóa đơn.')),
      );
      return;
    }
    var propertyId = current.propertyId;
    if (propertyId == null && current.directory.properties.length == 1) {
      propertyId = current.directory.properties.single.id;
    }
    if (propertyId == null) {
      final selected = await showOwnerPropertyPicker(
        context,
        properties: current.directory.properties,
        selectedId: null,
      );
      if (!mounted || selected == null || selected.isEmpty) return;
      propertyId = selected;
    }
    final result = await navigator.pushNamed<String>(
      widget.createRoute!,
      arguments: InvoiceCreationRouteArguments(propertyId: propertyId),
    );
    if (!mounted || result == null) return;
    await cubit.load();
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Đã tạo hóa đơn.')));
  }

  Widget _content(
    BuildContext context,
    OwnerBillListLoaded state,
    RoomPalette palette,
  ) {
    final cubit = context.read<OwnerBillListCubit>();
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
                    hint: 'Tìm mã hóa đơn, người thuê, phòng...',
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
                  const SizedBox(height: 12),
                  OwnerFilterChips<OwnerBillFilter>(
                    selected: state.filter,
                    onSelected: cubit.setFilter,
                    options: const [
                      (OwnerBillFilter.all, 'Tất cả'),
                      (OwnerBillFilter.paid, 'Đã thanh toán'),
                      (OwnerBillFilter.unpaid, 'Chưa thanh toán'),
                      (OwnerBillFilter.overdue, 'Quá hạn'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: RenterMessage(
                        icon: Icons.receipt_long_outlined,
                        title: state.directory.invoices.isEmpty
                            ? 'Chưa có hóa đơn.'
                            : 'Không tìm thấy hóa đơn phù hợp.',
                      ),
                    )
                  else
                    for (final invoice in visible) ...[
                      OwnerListTile(
                        leading: const OwnerIconTile(
                          icon: Icons.description_outlined,
                        ),
                        title: invoice.code,
                        lines: [
                          ownerPeriodRange(invoice),
                          '${invoice.tenantName} • ${invoice.roomCode}',
                        ],
                        trailing: _Trailing(invoice: invoice, now: now),
                        onTap: () => _open(invoice.id),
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

class _Trailing extends StatelessWidget {
  const _Trailing({required this.invoice, required this.now});

  final OwnerInvoice invoice;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = invoice.stateAt(now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatVnd(invoice.total),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 6),
        OwnerPill(
          label: ownerInvoiceStateLabel(state),
          color: ownerInvoiceStateColor(palette, state),
        ),
      ],
    );
  }
}
