import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/vn_format.dart';
import '../../../manager/dashboard/domain/entities/manager_access.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/presentation/widgets/room_ui.dart' hide formatVnd;
import '../../../service/domain/entities/service_records.dart';
import '../../../service/presentation/pages/add_service_page.dart';
import '../../../service/presentation/widgets/service_ui.dart';
import '../bloc/invoice_creation_cubit.dart';
import '../../domain/entities/invoice_creation.dart';

class InvoiceCreationPage extends StatefulWidget {
  const InvoiceCreationPage({
    required this.propertyId,
    this.initialRoomId,
    required this.serviceAddRoute,
    this.access,
    super.key,
  });

  final String propertyId;
  final String? initialRoomId;
  final String serviceAddRoute;
  final ManagerAccess? access;

  @override
  State<InvoiceCreationPage> createState() => _InvoiceCreationPageState();
}

class _InvoiceCreationPageState extends State<InvoiceCreationPage> {
  final _quantities = <String, TextEditingController>{};
  final _selectedServiceIds = <String>{};
  String? _roomId;
  String? _highlightedServiceId;
  DateTime _period = DateTime(DateTime.now().year, DateTime.now().month);
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _roomId = widget.initialRoomId;
  }

  @override
  void dispose() {
    for (final controller in _quantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _addService() async {
    final service = await Navigator.of(context).pushNamed<ServiceItem>(
      widget.serviceAddRoute,
      arguments: AddServicePageArguments(
        initialRoomId: _roomId,
        returnServiceToCaller: true,
        allowedScopes: const [
          ServiceScopeType.selectedProperties,
          ServiceScopeType.selectedRooms,
        ],
      ),
    );
    if (!mounted || service == null) return;
    await context.read<InvoiceCreationCubit>().load(widget.propertyId);
    if (!mounted) return;
    setState(() => _highlightedServiceId = service.id);
  }

  Future<void> _pickPeriod() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _period,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Chọn kỳ thanh toán',
    );
    if (picked == null || !mounted) return;
    setState(() => _period = DateTime(picked.year, picked.month));
  }

  Future<void> _continue(InvoiceCreationCatalog catalog) async {
    if (_step == 0) {
      if (_roomId == null ||
          !catalog.rooms.any((room) => room.room.id == _roomId)) {
        _message('Vui lòng chọn phòng có hợp đồng.');
        return;
      }
      setState(() => _step = 1);
      return;
    }
    if (_step == 1) {
      for (final service in _selectedServices(catalog)) {
        if (service.billingType == ServiceBillingType.fixedPerRoom) continue;
        final quantity = int.tryParse(_quantities[service.id]?.text ?? '');
        if (quantity == null || quantity < 0) {
          _message('Nhập chỉ số hợp lệ cho ${service.name}.');
          return;
        }
      }
      setState(() => _step = 2);
      return;
    }
    await _save(catalog);
  }

  Future<void> _save(InvoiceCreationCatalog catalog) async {
    final roomId = _roomId;
    if (roomId == null) return;
    final quantities = <String, int>{};
    for (final service in _selectedServices(catalog)) {
      quantities[service.id] =
          service.billingType == ServiceBillingType.fixedPerRoom
          ? 1
          : int.parse(_quantities[service.id]!.text);
    }
    final invoice = await context.read<InvoiceCreationCubit>().save(
      InvoiceCreationRequest(
        roomId: roomId,
        billingPeriod:
            '${_period.month.toString().padLeft(2, '0')}/${_period.year}',
        dueDate: DateTime(_period.year, _period.month + 1, 5),
        serviceQuantities: quantities,
      ),
    );
    if (!mounted) return;
    if (invoice == null) {
      _message(
        context.read<InvoiceCreationCubit>().state.errorMessage ??
            'Không thể tạo hóa đơn.',
      );
      return;
    }
    Navigator.of(context).pop(true);
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  List<ServiceItem> _servicesForRoom(
    InvoiceCreationCatalog catalog,
    RoomRecord room,
  ) => catalog.services
      .where((service) => _appliesToRoom(service, room))
      .toList();

  List<ServiceItem> _selectedServices(InvoiceCreationCatalog catalog) => catalog
      .services
      .where((service) => _selectedServiceIds.contains(service.id))
      .toList();

  bool _appliesToRoom(ServiceItem service, RoomRecord room) =>
      switch (service.scopeType) {
        ServiceScopeType.entireSystem => true,
        ServiceScopeType.selectedProperties => service.propertyIds.contains(
          room.propertyId,
        ),
        ServiceScopeType.selectedRooms => service.roomIds.contains(room.id),
      };

  int _total(InvoiceCreationCatalog catalog) {
    final room = _selectedRoom(catalog);
    if (room == null) return 0;
    return room.room.rentVnd +
        _selectedServices(catalog).fold(0, (total, service) {
          final quantity =
              service.billingType == ServiceBillingType.fixedPerRoom
              ? 1
              : int.tryParse(_quantities[service.id]?.text ?? '') ?? 0;
          return total + service.priceVnd * quantity;
        });
  }

  RoomDetail? _selectedRoom(InvoiceCreationCatalog catalog) {
    for (final room in catalog.rooms) {
      if (room.room.id == _roomId) return room;
    }
    return null;
  }

  TextEditingController _quantityController(ServiceItem service) => _quantities
      .putIfAbsent(service.id, () => TextEditingController(text: '0'));

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final cubit = context.read<InvoiceCreationCubit>();
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        foregroundColor: palette.text,
        title: const Text('Tạo hóa đơn'),
        centerTitle: true,
      ),
      body: BlocBuilder<InvoiceCreationCubit, InvoiceCreationState>(
        builder: (context, state) {
          final catalog = state.catalog;
          if (catalog == null && state.isLoading) {
            return Center(
              child: CircularProgressIndicator(color: palette.blue),
            );
          }
          if (catalog == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.errorMessage ?? 'Chưa tải được dữ liệu hóa đơn.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.text),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => cubit.load(widget.propertyId),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }
          return Column(
            children: [
              _InvoiceSteps(current: _step, palette: palette),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                      children: [
                        if (_step == 0) _chooseServices(catalog, palette),
                        if (_step == 1) _enterQuantities(catalog, palette),
                        if (_step == 2) _review(catalog, palette),
                      ],
                    ),
                  ),
                ),
              ),
              _footer(catalog, palette, state.isSaving),
            ],
          );
        },
      ),
    );
  }

  Widget _chooseServices(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    final services = room == null
        ? const <ServiceItem>[]
        : _servicesForRoom(catalog, room.room);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _roomAndPeriod(catalog, palette),
        const SizedBox(height: 22),
        Row(
          children: [
            Icon(Icons.layers_outlined, color: palette.cyan),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Chọn dịch vụ áp dụng',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _roomId == null ? null : _addService,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Thêm dịch vụ'),
            ),
          ],
        ),
        Text(
          'Chỉ dịch vụ đang hoạt động và đã áp dụng cho phòng mới được tính.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 12),
        if (room == null)
          _emptyMessage('Chọn phòng để xem dịch vụ có thể áp dụng.', palette)
        else if (services.isEmpty)
          _emptyMessage(
            'Chưa có dịch vụ nào được áp dụng cho phòng này. Bạn có thể thêm dịch vụ và chọn phạm vi phòng trước khi lưu.',
            palette,
          )
        else
          for (final service in services) ...[
            _serviceTile(service, palette),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 8),
        RoomPanel(
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, color: palette.cyan),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dịch vụ chỉ được tính khi bạn chọn tại đây; danh mục dịch vụ không tự áp dụng vào hóa đơn.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.secondary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roomAndPeriod(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    return RoomPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _roomId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Phòng và người thuê',
              border: InputBorder.none,
            ),
            items: [
              for (final detail in catalog.rooms)
                DropdownMenuItem(
                  value: detail.room.id,
                  child: Text(
                    detail.room.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => setState(() {
              _roomId = value;
              _selectedServiceIds.clear();
              _highlightedServiceId = null;
            }),
          ),
          if (room != null) ...[
            const Divider(height: 12),
            Text(
              '${room.property.name} · ${formatVnd(room.room.rentVnd)} / tháng',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.secondary),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pickPeriod,
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(
              'Kỳ thanh toán: ${_period.month.toString().padLeft(2, '0')}/${_period.year}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _serviceTile(ServiceItem service, RoomPalette palette) {
    final selected = _selectedServiceIds.contains(service.id);
    final highlighted = service.id == _highlightedServiceId;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() {
          if (selected) {
            _selectedServiceIds.remove(service.id);
          } else {
            _selectedServiceIds.add(service.id);
            _highlightedServiceId = null;
            if (service.billingType != ServiceBillingType.fixedPerRoom) {
              _quantityController(service);
            }
          }
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlighted ? palette.cyan : palette.border,
              width: highlighted ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Checkbox.adaptive(
                value: selected,
                onChanged: (_) => setState(() {
                  if (selected) {
                    _selectedServiceIds.remove(service.id);
                  } else {
                    _selectedServiceIds.add(service.id);
                    _highlightedServiceId = null;
                    if (service.billingType !=
                        ServiceBillingType.fixedPerRoom) {
                      _quantityController(service);
                    }
                  }
                }),
              ),
              const SizedBox(width: 6),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ServiceVisuals.colorForName(
                    service.name,
                  ).withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Icon(
                    ServiceVisuals.iconForName(service.name),
                    color: ServiceVisuals.colorForName(service.name),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${service.billingType.label} · ${formatVnd(service.priceVnd)}/${service.unit}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.secondary),
                    ),
                    if (highlighted) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Vừa thêm · chưa chọn vào hóa đơn',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: palette.cyan,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.secondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _enterQuantities(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    if (room == null) return _emptyMessage('Chưa chọn phòng.', palette);
    final services = _selectedServices(catalog);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Chỉ số và chi phí',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '${room.room.code} · ${room.tenant?.fullName ?? ''} · kỳ ${_period.month.toString().padLeft(2, '0')}/${_period.year}',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 18),
        _chargeRow(
          title: 'Tiền thuê phòng',
          detail: '1 tháng',
          amount: room.room.rentVnd,
          palette: palette,
        ),
        for (final service in services) ...[
          const SizedBox(height: 10),
          if (service.billingType == ServiceBillingType.fixedPerRoom)
            _chargeRow(
              title: service.name,
              detail: 'Cố định · ${service.unit}',
              amount: service.priceVnd,
              palette: palette,
            )
          else
            _quantityRow(service, palette),
        ],
      ],
    );
  }

  Widget _quantityRow(ServiceItem service, RoomPalette palette) => RoomPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          service.name,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${formatVnd(service.priceVnd)} / ${service.unit}',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _quantityController(service),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Số lượng / tiêu thụ (${service.unit})',
            filled: true,
            fillColor: palette.surfaceRaised,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
  );

  Widget _review(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    if (room == null) return _emptyMessage('Chưa chọn phòng.', palette);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Xác nhận hóa đơn',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 14),
        RoomPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _reviewLine('Phòng', room.room.code, palette),
              _reviewLine('Người thuê', room.tenant?.fullName ?? '—', palette),
              _reviewLine('Hợp đồng', room.contract?.id ?? '—', palette),
              _reviewLine(
                'Kỳ thanh toán',
                '${_period.month.toString().padLeft(2, '0')}/${_period.year}',
                palette,
              ),
              _reviewLine(
                'Hạn thanh toán',
                '${DateTime(_period.year, _period.month + 1, 5).day.toString().padLeft(2, '0')}/${DateTime(_period.year, _period.month + 1, 5).month.toString().padLeft(2, '0')}/${DateTime(_period.year, _period.month + 1, 5).year}',
                palette,
              ),
              const Divider(height: 20),
              _reviewCharge('Tiền thuê phòng', room.room.rentVnd, palette),
              for (final service in _selectedServices(catalog))
                _reviewCharge(
                  service.name,
                  service.priceVnd *
                      (service.billingType == ServiceBillingType.fixedPerRoom
                          ? 1
                          : int.tryParse(_quantities[service.id]?.text ?? '') ??
                                0),
                  palette,
                ),
              const Divider(height: 20),
              _reviewCharge(
                'Tổng thanh toán',
                _total(catalog),
                palette,
                bold: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Hóa đơn sẽ được lưu vào dữ liệu demo. Dịch vụ chỉ được ghi nhận khi bạn đã chọn ở bước đầu.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.secondary),
        ),
      ],
    );
  }

  Widget _reviewLine(String label, String value, RoomPalette palette) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: TextStyle(color: palette.secondary)),
            ),
            Text(
              value,
              style: TextStyle(
                color: palette.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  Widget _reviewCharge(
    String label,
    int amount,
    RoomPalette palette, {
    bool bold = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: palette.text,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          '${formatVnd(amount)}đ',
          style: TextStyle(
            color: bold ? palette.cyan : palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  Widget _chargeRow({
    required String title,
    required String detail,
    required int amount,
    required RoomPalette palette,
  }) => RoomPanel(
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: palette.text)),
              const SizedBox(height: 3),
              Text(detail, style: TextStyle(color: palette.secondary)),
            ],
          ),
        ),
        Text(
          '${formatVnd(amount)}đ',
          style: TextStyle(color: palette.text, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget _footer(
    InvoiceCreationCatalog catalog,
    RoomPalette palette,
    bool saving,
  ) {
    final selectedCount = _selectedServiceIds.length;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border(top: BorderSide(color: palette.border)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Đã chọn: $selectedCount dịch vụ',
                        style: TextStyle(color: palette.text),
                      ),
                    ),
                    Text(
                      formatVnd(_total(catalog)),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: palette.cyan,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_step > 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: saving
                              ? null
                              : () => setState(() => _step -= 1),
                          child: const Text('Quay lại'),
                        ),
                      ),
                      const SizedBox(width: 9),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: saving ? null : () => _continue(catalog),
                        icon: saving
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                _step == 2
                                    ? Icons.check_rounded
                                    : Icons.arrow_forward_rounded,
                              ),
                        label: Text(
                          saving
                              ? 'Đang lưu...'
                              : _step == 2
                              ? 'Tạo hóa đơn'
                              : 'Tiếp tục',
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyMessage(String text, RoomPalette palette) => RoomPanel(
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
    ),
  );
}

class _InvoiceSteps extends StatelessWidget {
  const _InvoiceSteps({required this.current, required this.palette});

  final int current;
  final RoomPalette palette;

  @override
  Widget build(BuildContext context) {
    const labels = ['Dịch vụ', 'Chi phí', 'Xác nhận'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++) ...[
            if (index > 0)
              Expanded(
                child: Container(
                  height: 2,
                  color: index <= current ? palette.blue : palette.border,
                ),
              ),
            Column(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: index <= current
                      ? palette.blue
                      : palette.surfaceRaised,
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: index <= current ? Colors.white : palette.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 76,
                  child: Text(
                    labels[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: index == current ? palette.text : palette.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
