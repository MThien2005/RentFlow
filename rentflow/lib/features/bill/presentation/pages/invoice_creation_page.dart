import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';
import '../../../../app/router/app_routes.dart';

import '../../../../core/utils/vn_format.dart';
import '../../../../core/network/firebase_environment.dart';
import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../manager/dashboard/domain/entities/manager_access.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/presentation/widgets/room_ui.dart'
    hide formatDate, formatVnd;
import '../../../service/domain/entities/service_records.dart';
import '../../../service/presentation/pages/add_service_page.dart';
import '../../../service/presentation/widgets/service_ui.dart';
import '../bloc/invoice_creation_cubit.dart';
import '../../domain/entities/invoice_creation.dart';
import '../../domain/services/invoice_money_calculator.dart';
import '../../domain/services/invoice_rent_calculator.dart';
import '../../../utility/domain/entities/utility_rate.dart';
import '../../../utility/presentation/bloc/utility_rate_cubit.dart';

class InvoiceCreationPage extends StatefulWidget {
  const InvoiceCreationPage({
    required this.propertyId,
    this.initialRoomId,
    this.access,
    this.finalSettlementContractId,
    this.finalSettlementTenantId,
    this.finalSettlementMoveOutDate,
    this.finalSettlementSourceInvoiceId,
    this.finalSettlementSourceInvoiceTotal,
    this.finalSettlementSourceInvoicePaid,
    this.finalSettlementSourceInvoiceRemaining,
    super.key,
  });

  final String propertyId;
  final String? initialRoomId;
  final ManagerAccess? access;
  final String? finalSettlementContractId;
  final String? finalSettlementTenantId;
  final DateTime? finalSettlementMoveOutDate;
  final String? finalSettlementSourceInvoiceId;
  final int? finalSettlementSourceInvoiceTotal;
  final int? finalSettlementSourceInvoicePaid;
  final int? finalSettlementSourceInvoiceRemaining;

  @override
  State<InvoiceCreationPage> createState() => _InvoiceCreationPageState();
}

class _InvoiceCreationPageState extends State<InvoiceCreationPage> {
  final _quantities = <String, TextEditingController>{};
  final _electricityUsage = TextEditingController();
  final _waterUsage = TextEditingController();
  final _electricityPrevious = TextEditingController();
  final _waterPrevious = TextEditingController();
  final _electricityPersonCount = TextEditingController();
  final _waterPersonCount = TextEditingController();
  final _electricityUtilityPrice = TextEditingController();
  final _waterUtilityPrice = TextEditingController();
  // Hydrate meter controllers once per room/period. An empty controller after
  // that point is an intentional in-progress edit and must stay empty.
  final _initializedMeterFields = <String>{};
  final _selectedServiceIds = <String>{};
  final List<InvoiceManualCharge> _manualCharges = [];
  final Map<String, ServiceItem> _servicesCreatedInWizard = {};
  String? _roomId;
  DateTime _period = DateTime(DateTime.now().year, DateTime.now().month);
  int _step = 0;
  bool _savingUtilityReading = false;
  bool _settlementNoDuplicateConfirmed = false;
  InvoiceElectricityBillingMode _electricityMode =
      InvoiceElectricityBillingMode.byKwh;
  InvoiceWaterBillingMode _waterMode = InvoiceWaterBillingMode.byM3;
  static const _calculator = InvoiceMoneyCalculator();
  static const _rentCalculator = InvoiceRentCalculator();
  RentCalculationMethod? _selectedRentMethod;

  bool _canRecordUtilityReadings() =>
      widget.access == null ||
      widget.access!.canForProperty(
        ManagerPermission.utilityReadings,
        widget.propertyId,
      );

  bool get _isSupplementalSettlement =>
      widget.finalSettlementContractId != null &&
      widget.finalSettlementSourceInvoiceId != null;

  List<String> _visibleCatalogWarnings(InvoiceCreationCatalog catalog) =>
      catalog.warnings
          .where(
            (warning) =>
                !(warning.startsWith('Tiền thuê phòng ') &&
                    warning.contains('ngày thuê trong kỳ')),
          )
          .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _roomId = widget.initialRoomId;
    if (widget.finalSettlementMoveOutDate case final DateTime moveOutDate) {
      _period = DateTime(moveOutDate.year, moveOutDate.month);
    }
  }

  @override
  void dispose() {
    for (final controller in _quantities.values) {
      controller.dispose();
    }
    _electricityUsage.dispose();
    _waterUsage.dispose();
    _electricityPrevious.dispose();
    _waterPrevious.dispose();
    _electricityPersonCount.dispose();
    _waterPersonCount.dispose();
    _electricityUtilityPrice.dispose();
    _waterUtilityPrice.dispose();
    super.dispose();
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
    final period = DateTime(picked.year, picked.month);
    setState(() {
      _period = period;
      _selectedRentMethod = null;
      _selectedServiceIds.clear();
      _electricityUsage.clear();
      _waterUsage.clear();
      _electricityPrevious.clear();
      _waterPrevious.clear();
      _electricityUtilityPrice.clear();
      _waterUtilityPrice.clear();
      _initializedMeterFields.clear();
    });
    await context.read<InvoiceCreationCubit>().load(
      widget.propertyId,
      periodStart: period,
    );
  }

  Future<void> _continue(InvoiceCreationCatalog catalog) async {
    if (FirebaseEnvironment.useEmulators && kDebugMode) {
      debugPrint('[invoice-issue] callback step=$_step room=$_roomId');
    }
    if (_step == 0) {
      final room = _selectedRoom(catalog);
      if (room == null) {
        _message('Vui lòng chọn phòng có hợp đồng.');
        return;
      }
      if (_rentCalculation(room) == null) {
        _message('Hợp đồng không có thời gian thuê hợp lệ trong kỳ này.');
        return;
      }
      setState(() => _step = 1);
      return;
    }
    if (_step == 1) {
      final room = _selectedRoom(catalog);
      if (room != null) {
        final meterValidation = _meterValidationMessage();
        if (meterValidation != null) {
          _message(meterValidation);
          return;
        }
        final needsMeterWrite =
            (_electricityMode == InvoiceElectricityBillingMode.byKwh &&
                _meterDraftNeedsWrite(
                  catalog,
                  room,
                  InvoiceChargeType.electricity,
                )) ||
            (_waterMode == InvoiceWaterBillingMode.byM3 &&
                _meterDraftNeedsWrite(catalog, room, InvoiceChargeType.water));
        if (!_canRecordUtilityReadings() && needsMeterWrite) {
          _message(
            'Chưa có chỉ số điện nước đã xác nhận cho kỳ này. Cần Owner hoặc Manager có quyền ghi chỉ số.',
          );
          return;
        }
        if (_electricityMode == InvoiceElectricityBillingMode.byKwh &&
            catalog.utilityRatesByRoomId[room.room.id]?[InvoiceChargeType
                    .electricity] ==
                null) {
          _message('Nhập đơn giá điện trước khi tiếp tục.');
          return;
        }
        if (_waterMode == InvoiceWaterBillingMode.byM3 &&
            catalog.utilityRatesByRoomId[room.room.id]?[InvoiceChargeType
                    .water] ==
                null) {
          _message('Nhập đơn giá nước trước khi tiếp tục.');
          return;
        }
        if (_electricityMode != InvoiceElectricityBillingMode.byKwh &&
                _validPositivePrice(_electricityUtilityPrice) == null ||
            _waterMode != InvoiceWaterBillingMode.byM3 &&
                _validPositivePrice(_waterUtilityPrice) == null) {
          _message('Nhập đơn giá điện/nước để tiếp tục.');
          return;
        }
      }
      if (_electricityMode == InvoiceElectricityBillingMode.byPerson &&
          ((int.tryParse(_electricityPersonCount.text.trim()) ?? 0) < 1)) {
        _message('Số người tính tiền điện phải từ 1 trở lên.');
        return;
      }
      if (_waterMode == InvoiceWaterBillingMode.byPerson &&
          ((int.tryParse(_waterPersonCount.text.trim()) ?? 0) < 1)) {
        _message('Số người tính tiền nước phải từ 1 trở lên.');
        return;
      }
      setState(() => _step = 2);
      return;
    }
    if (_step == 2) {
      for (final service in _selectedServices(catalog)) {
        if (service.billingType == ServiceBillingType.fixedPerRoom) continue;
        final quantity = int.tryParse(_quantities[service.id]?.text ?? '');
        if (quantity == null || quantity < 0) {
          _message('Nhập chỉ số hợp lệ cho ${service.name}.');
          return;
        }
      }
      final room = _selectedRoom(catalog);
      if (room != null) {
        final lineCount =
            3 + _selectedServices(catalog).length + _manualCharges.length;
        if (lineCount > 7) {
          _message(
            'Hóa đơn hỗ trợ tối đa 7 khoản để bảo toàn kiểm tra Security Rules.',
          );
          return;
        }
      }
      setState(() => _step = 3);
      return;
    }
    await _save(catalog);
  }

  Future<void> _save(InvoiceCreationCatalog catalog) async {
    if (FirebaseEnvironment.useEmulators && kDebugMode) {
      debugPrint('[invoice-issue] validation passed; preparing request');
    }
    final roomId = _roomId;
    if (roomId == null) return;
    final room = _selectedRoom(catalog);
    if (room == null) return;
    final meterValidation = _meterValidationMessage();
    if (meterValidation != null) {
      _message(meterValidation);
      return;
    }
    // Draft meter values stay local while the owner moves through the wizard.
    // Persist them only as part of the final issue action, immediately before
    // the invoice repository reloads and validates the authoritative catalog.
    final needsMeterWrite =
        _meterDraftNeedsWrite(catalog, room, InvoiceChargeType.electricity) ||
        _meterDraftNeedsWrite(catalog, room, InvoiceChargeType.water);
    if (needsMeterWrite) {
      if (!_canRecordUtilityReadings()) {
        _message(
          'Chỉ số điện nước chưa được xác nhận. Manager cần được Owner cấp quyền ghi chỉ số để tiếp tục.',
        );
        return;
      }
      final saved = await _saveUtilityReading(catalog, room);
      if (!saved || !mounted) return;
    }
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
        electricityMode: _electricityMode,
        waterMode: _waterMode,
        electricityPersonCount: int.tryParse(
          _electricityPersonCount.text.trim(),
        ),
        waterPersonCount: int.tryParse(_waterPersonCount.text.trim()),
        electricityUnitPrice:
            _electricityMode == InvoiceElectricityBillingMode.byKwh
            ? null
            : _validPositivePrice(_electricityUtilityPrice),
        waterUnitPrice: _waterMode == InvoiceWaterBillingMode.byM3
            ? null
            : _validPositivePrice(_waterUtilityPrice),
        rentCalculationMethod: _rentMethod(room),
        propertyId: widget.propertyId,
        manualCharges: List.unmodifiable(_manualCharges),
        finalSettlementContractId: widget.finalSettlementContractId,
        finalSettlementTenantId: widget.finalSettlementTenantId,
        finalSettlementMoveOutDate: widget.finalSettlementMoveOutDate,
        finalSettlementSourceInvoiceId: widget.finalSettlementSourceInvoiceId,
        finalSettlementNoDuplicateConfirmed: _settlementNoDuplicateConfirmed,
      ),
    );
    if (!mounted) return;
    if (invoice == null) {
      if (FirebaseEnvironment.useEmulators && kDebugMode) {
        debugPrint('[invoice-issue] UI received failed/null save result');
      }
      _message(
        context.read<InvoiceCreationCubit>().state.errorMessage ??
            'Không thể tạo hóa đơn.',
      );
      return;
    }
    if (FirebaseEnvironment.useEmulators && kDebugMode) {
      debugPrint(
        '[invoice-issue] UI received committed invoice id=${invoice.id}',
      );
    }
    Navigator.of(context).pop(invoice.id);
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  int? _validPositivePrice(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());
    return value != null && value > 0 && value <= 1000000000 ? value : null;
  }

  List<ServiceItem> _servicesForRoom(
    InvoiceCreationCatalog catalog,
    RoomRecord room,
  ) {
    final prices = catalog.servicePricesByRoomId[room.id] ?? const {};
    return [
      ...catalog.services
          .where((service) => prices.containsKey(service.id))
          .where((service) => !_isUtilityService(service))
          .map(
            (service) =>
                service.copyWith(priceVnd: prices[service.id]!.unitPrice),
          ),
      ..._servicesCreatedInWizard.values.where(
        (service) => !_isUtilityService(service),
      ),
    ];
  }

  List<ServiceItem> _selectedServices(InvoiceCreationCatalog catalog) {
    final room = _selectedRoom(catalog);
    if (room == null) return const [];
    return _servicesForRoom(
      catalog,
      room.room,
    ).where((service) => _selectedServiceIds.contains(service.id)).toList();
  }

  InvoiceRentCalculation? _rentCalculation(
    RoomDetail room, {
    RentCalculationMethod? method,
  }) {
    final contract = room.contract;
    if (contract == null) return null;
    try {
      return _rentCalculator.calculate(
        monthlyRent: contract.monthlyRentVnd ?? room.room.rentVnd,
        contractStart: contract.startDate,
        contractEnd: contract.endDate,
        period: _period,
        method: method ?? _rentMethod(room),
        contractEndOverride: widget.finalSettlementMoveOutDate,
      );
    } on FormatException {
      return null;
    }
  }

  RentCalculationMethod _rentMethod(RoomDetail room) =>
      _selectedRentMethod ??
      _rentCalculator.suggestedMethod(
        contractStart: room.contract!.startDate,
        contractEnd: room.contract!.endDate,
        period: _period,
        contractEndOverride: widget.finalSettlementMoveOutDate,
      );

  int _rent(RoomDetail room) => _rentCalculation(room)?.amount ?? 0;

  String _rentLabel(RoomDetail room) {
    final calculation = _rentCalculation(room);
    if (calculation == null) return 'Tiền thuê phòng';
    return calculation.method == RentCalculationMethod.actualDays
        ? 'Tiền thuê phòng · ${calculation.daysCharged}/${calculation.daysInPeriod} ngày'
        : 'Tiền thuê phòng · Trọn tháng';
  }

  String _rentCardDetail(RoomDetail room) {
    final calculation = _rentCalculation(room);
    if (calculation == null) return 'Không có thời gian thuê hợp lệ';
    final range =
        '${formatDate(calculation.activeStart)}–${formatDate(calculation.activeEnd)}';
    if (calculation.method == RentCalculationMethod.fullMonth) {
      return 'Trọn tháng · $range · ${formatVnd(calculation.monthlyRent)}/tháng';
    }
    return '$range · ${formatVnd(calculation.monthlyRent)} × ${calculation.daysCharged} ÷ ${calculation.daysInPeriod}';
  }

  int _serviceQuantity(ServiceItem service) =>
      service.billingType == ServiceBillingType.fixedPerRoom
      ? 1
      : int.tryParse(_quantities[service.id]?.text ?? '') ?? 0;

  int _lineAmount(int quantity, int unitPrice) {
    try {
      return _calculator.lineAmount(quantity: quantity, unitPrice: unitPrice);
    } on FormatException {
      return 0;
    }
  }

  int _total(InvoiceCreationCatalog catalog) {
    if (_isSupplementalSettlement) {
      final positive = _manualCharges
          .where((charge) => charge.kind == InvoiceManualChargeKind.surcharge)
          .fold<int>(0, (sum, charge) => sum + charge.amountVnd);
      final discounts = _manualCharges
          .where((charge) => charge.kind == InvoiceManualChargeKind.discount)
          .fold<int>(0, (sum, charge) => sum + charge.amountVnd);
      return positive - discounts;
    }
    final room = _selectedRoom(catalog);
    if (room == null) return 0;
    try {
      final positive = _calculator.total([
        _rent(room),
        _utilityAmount(catalog, room, InvoiceChargeType.electricity),
        _utilityAmount(catalog, room, InvoiceChargeType.water),
        for (final service in _selectedServices(catalog))
          _lineAmount(_serviceQuantity(service), service.priceVnd),
        for (final charge in _manualCharges.where(
          (item) => item.kind == InvoiceManualChargeKind.surcharge,
        ))
          charge.amountVnd,
      ]);
      final discount = _manualCharges
          .where((item) => item.kind == InvoiceManualChargeKind.discount)
          .fold<int>(0, (sum, item) => sum + item.amountVnd);
      return positive - discount;
    } on FormatException {
      return 0;
    }
  }

  int _stepTotal(InvoiceCreationCatalog catalog) {
    if (_isSupplementalSettlement) return _total(catalog);
    final room = _selectedRoom(catalog);
    if (room == null) return 0;
    if (_step == 0) return _rent(room);
    if (_step == 1) {
      return _calculator.total([
        _rent(room),
        _utilityAmount(catalog, room, InvoiceChargeType.electricity),
        _utilityAmount(catalog, room, InvoiceChargeType.water),
      ]);
    }
    return _total(catalog);
  }

  bool _stepTotalIsValid(InvoiceCreationCatalog catalog) {
    final room = _selectedRoom(catalog);
    final regularInvoiceAlreadyExists =
        !_isSupplementalSettlement &&
        room != null &&
        catalog.roomsWithIssuedInvoices.contains(room.room.id);
    return !regularInvoiceAlreadyExists &&
        (_step < 1 ||
            _isSupplementalSettlement ||
            _meterValidationMessage() == null) &&
        (_step < 2 || _total(catalog) >= 0);
  }

  String? _meterValidationMessage() {
    for (final entry in [
      (
        type: InvoiceChargeType.electricity,
        mode: _electricityMode == InvoiceElectricityBillingMode.byKwh,
        previous: _electricityPrevious,
        current: _electricityUsage,
        label: 'điện',
      ),
      (
        type: InvoiceChargeType.water,
        mode: _waterMode == InvoiceWaterBillingMode.byM3,
        previous: _waterPrevious,
        current: _waterUsage,
        label: 'nước',
      ),
    ]) {
      if (!entry.mode) continue;
      final previous = int.tryParse(entry.previous.text.trim());
      final current = int.tryParse(entry.current.text.trim());
      if (entry.previous.text.trim().isEmpty || previous == null) {
        return 'Vui lòng nhập chỉ số kỳ trước của ${entry.label}.';
      }
      if (entry.current.text.trim().isEmpty || current == null) {
        return 'Vui lòng nhập chỉ số kỳ này.';
      }
      if (previous < 0 || current < 0) {
        return 'Chỉ số ${entry.label} không được âm.';
      }
      if (current < previous) {
        return 'Chỉ số mới không được nhỏ hơn chỉ số cũ.';
      }
    }
    return null;
  }

  String? _previousMeterFieldError(TextEditingController previous) =>
      previous.text.trim().isEmpty || int.tryParse(previous.text.trim()) == null
      ? 'Vui lòng nhập chỉ số kỳ trước.'
      : null;

  String? _currentMeterFieldError(
    TextEditingController previous,
    TextEditingController current,
  ) {
    final currentValue = int.tryParse(current.text.trim());
    if (current.text.trim().isEmpty || currentValue == null) {
      return 'Vui lòng nhập chỉ số kỳ này.';
    }
    final previousValue = int.tryParse(previous.text.trim());
    if (previousValue != null && currentValue < previousValue) {
      return 'Chỉ số mới không được nhỏ hơn chỉ số cũ.';
    }
    return null;
  }

  InvoiceUtilityCharge? _meterCharge(
    InvoiceCreationCatalog catalog,
    String roomId,
    InvoiceChargeType type,
  ) => (catalog.utilityChargesByRoomId[roomId] ?? const [])
      .where((charge) => charge.type == type)
      .firstOrNull;

  bool _meterDraftNeedsWrite(
    InvoiceCreationCatalog catalog,
    RoomDetail room,
    InvoiceChargeType type,
  ) {
    final isMeterMode = type == InvoiceChargeType.electricity
        ? _electricityMode == InvoiceElectricityBillingMode.byKwh
        : _waterMode == InvoiceWaterBillingMode.byM3;
    if (!isMeterMode) return false;
    final existing = _meterCharge(catalog, room.room.id, type);
    if (existing == null) return true;
    final previousController = type == InvoiceChargeType.electricity
        ? _electricityPrevious
        : _waterPrevious;
    final currentController = type == InvoiceChargeType.electricity
        ? _electricityUsage
        : _waterUsage;
    final previous = int.tryParse(previousController.text.trim());
    final current = int.tryParse(currentController.text.trim());
    if (previous == null || current == null) return true;
    return previous != existing.previousReading ||
        current != existing.currentReading;
  }

  int _utilityAmount(
    InvoiceCreationCatalog catalog,
    RoomDetail room,
    InvoiceChargeType type,
  ) {
    final meterMode = type == InvoiceChargeType.electricity
        ? _electricityMode == InvoiceElectricityBillingMode.byKwh
        : _waterMode == InvoiceWaterBillingMode.byM3;
    if (meterMode) {
      final existing =
          (catalog.utilityChargesByRoomId[room.room.id] ?? const [])
              .where((charge) => charge.type == type)
              .firstOrNull;
      final rate = catalog.utilityRatesByRoomId[room.room.id]?[type];
      if (rate == null) return existing?.amount ?? 0;
      return _lineAmount(_meterQuantity(type) ?? 0, rate.unitPrice);
    }
    final price = catalog.utilityServicePricesByRoomId[room.room.id]?[type];
    final directPrice = _validPositivePrice(
      type == InvoiceChargeType.electricity
          ? _electricityUtilityPrice
          : _waterUtilityPrice,
    );
    final effectivePrice = directPrice ?? price?.unitPrice;
    if (effectivePrice == null) return 0;
    final personMode = type == InvoiceChargeType.electricity
        ? _electricityMode == InvoiceElectricityBillingMode.byPerson
        : _waterMode == InvoiceWaterBillingMode.byPerson;
    final people =
        int.tryParse(
          (type == InvoiceChargeType.electricity
                  ? _electricityPersonCount
                  : _waterPersonCount)
              .text
              .trim(),
        ) ??
        room.contract?.occupantCount ??
        1;
    return _lineAmount(personMode ? people : 1, effectivePrice);
  }

  int? _previousReading(
    InvoiceCreationCatalog catalog,
    String roomId,
    InvoiceChargeType type,
  ) => catalog.utilityPreviousReadingsByRoomId[roomId]?[type];

  int? _meterQuantity(InvoiceChargeType type) {
    final current = int.tryParse(
      (type == InvoiceChargeType.electricity ? _electricityUsage : _waterUsage)
          .text
          .trim(),
    );
    final previous = int.tryParse(
      (type == InvoiceChargeType.electricity
              ? _electricityPrevious
              : _waterPrevious)
          .text
          .trim(),
    );
    if (current == null || previous == null || current < previous) return null;
    return current - previous;
  }

  RoomDetail? _selectedRoom(InvoiceCreationCatalog catalog) {
    for (final room in catalog.rooms) {
      if (room.room.id == _roomId) return room;
    }
    return null;
  }

  bool _isUtilityService(ServiceItem service) {
    final name = service.name.trim().toLowerCase();
    final isUtilityName =
        name.contains('điện') ||
        name.contains('electricity') ||
        name.contains('nước') ||
        name.contains('water');
    final unit = service.unit.trim().toLowerCase();
    return isUtilityName &&
        (const {
              'kwh',
              'm3',
              'm³',
              'người',
              'nguoi',
              'person',
              'people',
            }.contains(unit) ||
            service.billingType == ServiceBillingType.fixedPerRoom);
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
                      onPressed: () =>
                          cubit.load(widget.propertyId, periodStart: _period),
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
                    child: RefreshIndicator(
                      onRefresh: () async {
                        _selectedServiceIds.clear();
                        await cubit.load(
                          widget.propertyId,
                          periodStart: _period,
                        );
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                        children: [
                          if (_isSupplementalSettlement) ...[
                            _supplementalSettlementNotice(palette),
                            const SizedBox(height: 10),
                          ],
                          if (_step == 0) _generalInfo(catalog, palette),
                          if (_step == 1) _enterQuantities(catalog, palette),
                          if (_step == 2) _chooseServices(catalog, palette),
                          if (_step == 3) _review(catalog, palette),
                        ],
                      ),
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
    final warnings = _visibleCatalogWarnings(catalog);
    final services = room == null
        ? const <ServiceItem>[]
        : _servicesForRoom(catalog, room.room);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(
          _isSupplementalSettlement
              ? 'Khoản phát sinh cuối kỳ'
              : 'Chọn dịch vụ áp dụng',
          _isSupplementalSettlement
              ? 'Chỉ nhập phụ phí hoặc giảm giá phát sinh; dịch vụ định kỳ đã được loại khỏi hóa đơn bổ sung.'
              : 'Chọn dịch vụ định kỳ hoặc thêm khoản chỉ áp dụng cho hóa đơn này.',
          _isSupplementalSettlement
              ? Icons.add_card_outlined
              : Icons.layers_outlined,
          palette,
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: const ValueKey('invoice_add_charge_button'),
            onPressed: _openAddChargeMenu,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Thêm khoản thu/giảm giá'),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                room == null
                    ? 'Chưa chọn phòng'
                    : '${room.property.name} · ${room.room.code}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.secondary),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${_period.month.toString().padLeft(2, '0')}/${_period.year}',
              style: TextStyle(
                color: palette.cyan,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_isSupplementalSettlement)
          _emptyMessage(
            'Không sao chép tiền thuê, điện nước hoặc dịch vụ định kỳ từ hóa đơn nguồn. Dùng nút phía trên để nhập khoản phát sinh cuối kỳ.',
            palette,
          )
        else if (room == null)
          _emptyMessage('Chọn phòng để xem dịch vụ có thể áp dụng.', palette)
        else if (services.isEmpty)
          _emptyMessage(
            'Không có dịch vụ đã tạo nào đang hoạt động và áp dụng được cho phòng này.',
            palette,
          )
        else
          for (final service in services) ...[
            _serviceTile(service, palette),
            if (_selectedServiceIds.contains(service.id) &&
                service.billingType != ServiceBillingType.fixedPerRoom) ...[
              const SizedBox(height: 8),
              _quantityRow(service, palette),
            ],
            const SizedBox(height: 10),
          ],
        for (final charge in _manualCharges) ...[
          const SizedBox(height: 8),
          _manualChargeTile(charge, palette),
        ],
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 8),
          RoomPanel(
            child: Text(
              warnings.join('\n'),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.secondary),
            ),
          ),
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

  Future<void> _openAddChargeMenu() async {
    final selection = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.autorenew_rounded),
              title: const Text('Dịch vụ định kỳ'),
              subtitle: Text(
                widget.access == null ||
                        widget.access!.canForProperty(
                          ManagerPermission.services,
                          widget.propertyId,
                        )
                    ? 'Tạo dịch vụ và áp dụng cho phòng này'
                    : 'Cần quyền Quản lý dịch vụ',
              ),
              enabled:
                  widget.access == null ||
                  widget.access!.canForProperty(
                    ManagerPermission.services,
                    widget.propertyId,
                  ),
              onTap: () => Navigator.pop(context, 'recurring'),
            ),
            ListTile(
              leading: const Icon(Icons.add_card_outlined),
              title: const Text('Phụ phí phát sinh'),
              subtitle: const Text('Chỉ áp dụng cho hóa đơn hiện tại'),
              onTap: () => Navigator.pop(context, 'surcharge'),
            ),
            if (widget.access == null)
              ListTile(
                leading: const Icon(Icons.discount_outlined),
                title: const Text('Giảm giá'),
                subtitle: const Text('Chỉ áp dụng cho hóa đơn hiện tại'),
                onTap: () => Navigator.pop(context, 'discount'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || selection == null) return;
    if (selection == 'recurring') {
      await _createRecurringService();
    } else {
      await _editManualCharge(
        kind: selection == 'discount'
            ? InvoiceManualChargeKind.discount
            : InvoiceManualChargeKind.surcharge,
      );
    }
  }

  Future<void> _createRecurringService() async {
    final roomId = _roomId;
    if (roomId == null) {
      _message('Chọn phòng trước khi tạo dịch vụ định kỳ.');
      return;
    }
    final keepForFuture = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lưu dịch vụ định kỳ?'),
        content: const Text(
          'Dịch vụ sẽ được lưu trong Services và áp dụng cho phòng này để có thể chọn ở các kỳ sau.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lưu dịch vụ'),
          ),
        ],
      ),
    );
    if (keepForFuture != true || !mounted) return;
    final route = widget.access == null
        ? AppRoutes.serviceAdd
        : AppRoutes.managerServiceAdd;
    final created = await Navigator.of(context).pushNamed<ServiceItem?>(
      route,
      arguments: AddServicePageArguments(
        initialRoomId: roomId,
        returnServiceToCaller: true,
        allowedScopes: const [ServiceScopeType.selectedRooms],
      ),
    );
    if (!mounted || created == null) return;
    setState(() {
      _servicesCreatedInWizard[created.id] = created;
      _selectedServiceIds.add(created.id);
      if (created.billingType != ServiceBillingType.fixedPerRoom) {
        _quantityController(created);
      }
    });
  }

  Future<void> _editManualCharge({
    required InvoiceManualChargeKind kind,
    InvoiceManualCharge? existing,
  }) async {
    final result = await showDialog<InvoiceManualCharge?>(
      context: context,
      builder: (_) => _ManualChargeDialog(kind: kind, existing: existing),
    );
    if (!mounted || result == null) return;
    setState(() {
      final index = _manualCharges.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _manualCharges.add(result);
      } else {
        _manualCharges[index] = result;
      }
    });
  }

  Widget _manualChargeTile(InvoiceManualCharge charge, RoomPalette palette) {
    final isDiscount = charge.kind == InvoiceManualChargeKind.discount;
    return RoomPanel(
      child: Row(
        children: [
          Icon(
            isDiscount ? Icons.discount_outlined : Icons.add_card_outlined,
            color: isDiscount ? palette.green : palette.blue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${isDiscount ? 'Giảm giá' : 'Phụ phí'} · ${charge.name}',
                  style: TextStyle(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${isDiscount ? '−' : '+'}${formatVnd(charge.amountVnd)} · hóa đơn hiện tại',
                  style: TextStyle(color: palette.secondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sửa khoản tiền',
            onPressed: () =>
                _editManualCharge(kind: charge.kind, existing: charge),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Xóa khoản tiền',
            onPressed: () => setState(
              () => _manualCharges.removeWhere((item) => item.id == charge.id),
            ),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeading(
    String title,
    String subtitle,
    IconData icon,
    RoomPalette palette,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(icon, color: palette.cyan),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: palette.secondary),
      ),
    ],
  );

  Widget _generalInfo(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    if (room != null && _waterPersonCount.text.isEmpty) {
      _waterPersonCount.text = '${room.contract?.occupantCount ?? 1}';
    }
    if (room != null && _electricityPersonCount.text.isEmpty) {
      _electricityPersonCount.text = '${room.contract?.occupantCount ?? 1}';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (room == null) ...[
          _roomAndPeriod(catalog, palette),
          const SizedBox(height: 12),
          _emptyMessage('Chọn phòng có hợp đồng để xem tiền thuê.', palette),
        ] else ...[
          _rentCalculationCard(room, palette),
          const SizedBox(height: 12),
          _invoiceRoomInfoCard(catalog, room, palette),
        ],
        if (catalog.warnings.isNotEmpty) ...[
          const SizedBox(height: 10),
          RoomPanel(
            child: Text(
              _visibleCatalogWarnings(catalog).join('\n'),
              style: TextStyle(color: palette.red),
            ),
          ),
        ],
      ],
    );
  }

  Widget _invoiceRoomInfoCard(
    InvoiceCreationCatalog catalog,
    RoomDetail room,
    RoomPalette palette,
  ) => RoomPanel(
    child: Column(
      children: [
        _previewMetaRow(
          Icons.apartment_outlined,
          'Nhà trọ',
          room.property.name,
          palette,
        ),
        Row(
          children: [
            Icon(Icons.bed_outlined, size: 18, color: palette.secondary),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Phòng', style: TextStyle(color: palette.secondary)),
            ),
            const SizedBox(width: 10),
            SizedBox(width: 190, child: _roomDropdown(catalog, palette)),
          ],
        ),
        _previewMetaRow(
          Icons.person_outline_rounded,
          'Người thuê',
          room.tenant?.fullName ?? '—',
          palette,
        ),
        _previewMetaRow(
          Icons.payments_outlined,
          'Giá thuê theo hợp đồng',
          formatVnd(room.contract?.monthlyRentVnd ?? room.room.rentVnd),
          palette,
        ),
      ],
    ),
  );

  Widget _rentCalculationCard(RoomDetail room, RoomPalette palette) {
    final calculation = _rentCalculation(room);
    final monthlyRent = room.contract?.monthlyRentVnd ?? room.room.rentVnd;
    return RoomPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _previewIcon(Icons.home_outlined, palette.cyan),
              const SizedBox(width: 10),
              Container(width: 1, height: 30, color: palette.border),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Tiền thuê phòng',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _previewMetaRow(
            Icons.storage_outlined,
            'Giá thuê gốc theo hợp đồng',
            '${formatVnd(monthlyRent)}/tháng',
            palette,
          ),
          Divider(height: 12, color: palette.border),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _pickPeriod,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.calendar_month_outlined, color: palette.secondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kỳ thanh toán',
                      style: TextStyle(color: palette.secondary),
                    ),
                  ),
                  Text(
                    '${_period.month.toString().padLeft(2, '0')}/${_period.year}',
                    style: TextStyle(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.edit_calendar_outlined,
                    size: 18,
                    color: palette.blue,
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 12, color: palette.border),
          const SizedBox(height: 4),
          _previewMetaRow(
            Icons.calculate_outlined,
            'Phương thức tính tiền thuê',
            '',
            palette,
          ),
          DropdownButtonFormField<RentCalculationMethod>(
            initialValue: _rentMethod(room),
            isExpanded: true,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: palette.blue.withValues(alpha: .8),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: palette.blue, width: 1.5),
              ),
            ),
            items: [
              for (final method in RentCalculationMethod.values)
                DropdownMenuItem(value: method, child: Text(method.label)),
            ],
            onChanged: (method) {
              if (method != null) {
                setState(() => _selectedRentMethod = method);
              }
            },
          ),
          if (calculation == null) ...[
            const SizedBox(height: 8),
            Text(
              'Hợp đồng không có thời gian thuê hợp lệ trong kỳ này.',
              style: TextStyle(color: palette.red),
            ),
          ] else ...[
            Divider(height: 18, color: palette.border),
            _previewMetaRow(
              Icons.date_range_outlined,
              'Thời gian thuê thực tế',
              '${formatDate(calculation.activeStart)} – ${formatDate(calculation.activeEnd)}',
              palette,
            ),
            Divider(height: 12, color: palette.border),
            _previewMetaRow(
              Icons.date_range_outlined,
              'Số ngày tính tiền',
              calculation.method == RentCalculationMethod.fullMonth
                  ? 'Trọn tháng (${calculation.daysInPeriod} ngày trong tháng)'
                  : '${calculation.daysCharged}/${calculation.daysInPeriod} ngày',
              palette,
            ),
            Divider(height: 12, color: palette.border),
            _previewMetaRow(
              Icons.functions_rounded,
              'Công thức',
              calculation.method == RentCalculationMethod.fullMonth
                  ? 'Giá thuê tháng theo hợp đồng'
                  : '${formatVnd(calculation.monthlyRent)} × ${calculation.daysCharged} ÷ ${calculation.daysInPeriod}',
              palette,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: palette.blue.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: palette.text,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Thành tiền thuê',
                      style: TextStyle(
                        color: palette.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(width: 1, height: 28, color: palette.border),
                  const SizedBox(width: 12),
                  Text(
                    formatVnd(calculation.amount),
                    style: TextStyle(
                      color: palette.cyan,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _roomAndPeriod(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    return RoomPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _roomDropdown(catalog, palette),
          if (room != null) ...[
            const Divider(height: 12),
            Text(
              '${room.property.name} · ${room.tenant?.fullName ?? 'Chưa rõ người thuê'} · ${formatVnd(room.contract?.monthlyRentVnd ?? room.room.rentVnd)} / tháng',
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
            if (service.billingType != ServiceBillingType.fixedPerRoom) {
              _quantityController(service);
            }
          }
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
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
    final warnings = _visibleCatalogWarnings(catalog);
    final room = _selectedRoom(catalog);
    if (room == null) return _emptyMessage('Chưa chọn phòng.', palette);
    final rates = catalog.utilityRatesByRoomId[room.room.id] ?? const {};
    final servicePrices =
        catalog.utilityServicePricesByRoomId[room.room.id] ?? const {};
    final readings = catalog.utilityChargesByRoomId[room.room.id] ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(
          'Điện nước',
          'Chọn cách tính riêng cho hóa đơn này. Số tiền được cập nhật ngay khi nhập.',
          Icons.electric_meter_outlined,
          palette,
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
          title: _rentLabel(room),
          detail: _rentCardDetail(room),
          amount: _rent(room),
          palette: palette,
        ),
        const SizedBox(height: 12),
        _utilityModeCard(
          catalog: catalog,
          room: room,
          type: InvoiceChargeType.electricity,
          palette: palette,
          selectedMode: _electricityMode,
          modes: InvoiceElectricityBillingMode.values,
          onModeChanged: (value) {
            if (value is InvoiceElectricityBillingMode) {
              setState(() {
                _electricityMode = value;
                if (value == InvoiceElectricityBillingMode.byPerson &&
                    _electricityUtilityPrice.text.isEmpty) {
                  final saved = servicePrices[InvoiceChargeType.electricity];
                  if (saved != null) {
                    _electricityUtilityPrice.text = '${saved.unitPrice}';
                  }
                }
              });
            }
          },
          controller: _electricityUsage,
          previousController: _electricityPrevious,
          peopleController: _electricityPersonCount,
          previousReading:
              readings
                  .where((c) => c.type == InvoiceChargeType.electricity)
                  .firstOrNull
                  ?.previousReading ??
              _previousReading(
                catalog,
                room.room.id,
                InvoiceChargeType.electricity,
              ),
          rate: rates[InvoiceChargeType.electricity],
          price: servicePrices[InvoiceChargeType.electricity],
          currentCharge: readings
              .where((c) => c.type == InvoiceChargeType.electricity)
              .firstOrNull,
          canEditReadings:
              _canRecordUtilityReadings() &&
              !catalog.roomsWithIssuedInvoices.contains(room.room.id),
          hasIssuedInvoice: catalog.roomsWithIssuedInvoices.contains(
            room.room.id,
          ),
          accent: const Color(0xFFFFC94A),
        ),
        const SizedBox(height: 12),
        _utilityModeCard(
          catalog: catalog,
          room: room,
          type: InvoiceChargeType.water,
          palette: palette,
          selectedMode: _waterMode,
          modes: InvoiceWaterBillingMode.values,
          onModeChanged: (value) {
            if (value is InvoiceWaterBillingMode) {
              setState(() {
                _waterMode = value;
                if (value != InvoiceWaterBillingMode.byM3 &&
                    _waterUtilityPrice.text.isEmpty) {
                  final saved = servicePrices[InvoiceChargeType.water];
                  if (saved != null) {
                    _waterUtilityPrice.text = '${saved.unitPrice}';
                  }
                }
              });
            }
          },
          controller: _waterUsage,
          previousController: _waterPrevious,
          peopleController: _waterPersonCount,
          previousReading:
              readings
                  .where((c) => c.type == InvoiceChargeType.water)
                  .firstOrNull
                  ?.previousReading ??
              _previousReading(catalog, room.room.id, InvoiceChargeType.water),
          rate: rates[InvoiceChargeType.water],
          price: servicePrices[InvoiceChargeType.water],
          currentCharge: readings
              .where((c) => c.type == InvoiceChargeType.water)
              .firstOrNull,
          canEditReadings:
              _canRecordUtilityReadings() &&
              !catalog.roomsWithIssuedInvoices.contains(room.room.id),
          hasIssuedInvoice: catalog.roomsWithIssuedInvoices.contains(
            room.room.id,
          ),
          accent: palette.cyan,
        ),
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 10),
          RoomPanel(
            child: Text(
              warnings.join('\n'),
              style: TextStyle(color: palette.secondary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _roomDropdown(InvoiceCreationCatalog catalog, RoomPalette palette) =>
      DropdownButtonFormField<String>(
        initialValue: catalog.rooms.any((detail) => detail.room.id == _roomId)
            ? _roomId
            : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Phòng và người thuê',
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 7,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide(color: palette.border),
          ),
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
          _selectedRentMethod = null;
          _selectedServiceIds.clear();
          _electricityUsage.clear();
          _waterUsage.clear();
          _electricityPrevious.clear();
          _waterPrevious.clear();
          _initializedMeterFields.clear();
          final selected = catalog.rooms
              .where((detail) => detail.room.id == value)
              .firstOrNull;
          _waterPersonCount.text = '${selected?.contract?.occupantCount ?? 1}';
          _electricityPersonCount.text =
              '${selected?.contract?.occupantCount ?? 1}';
        }),
      );

  Widget _utilityModeCard({
    required InvoiceCreationCatalog catalog,
    required RoomDetail room,
    required InvoiceChargeType type,
    required RoomPalette palette,
    required Object selectedMode,
    required List<Object> modes,
    required ValueChanged<Object> onModeChanged,
    required TextEditingController controller,
    required TextEditingController previousController,
    required TextEditingController peopleController,
    required int? previousReading,
    required InvoiceUtilityRate? rate,
    required InvoiceUtilityServicePrice? price,
    required InvoiceUtilityCharge? currentCharge,
    required bool canEditReadings,
    required bool hasIssuedInvoice,
    required Color accent,
  }) {
    final isElectricity = type == InvoiceChargeType.electricity;
    final title = isElectricity ? 'Tiền điện' : 'Tiền nước';
    final unit = isElectricity ? 'kWh' : 'm³';
    final isMeter = isElectricity
        ? selectedMode == InvoiceElectricityBillingMode.byKwh
        : selectedMode == InvoiceWaterBillingMode.byM3;
    final isPerson =
        selectedMode == InvoiceElectricityBillingMode.byPerson ||
        selectedMode == InvoiceWaterBillingMode.byPerson;
    final roomMeterKey = '${room.room.id}:${_period.year}-${_period.month}';
    final previousKey = '$roomMeterKey:${type.name}:previous';
    final currentKey = '$roomMeterKey:${type.name}:current';
    if (_initializedMeterFields.add(previousKey)) {
      final initial = currentCharge?.previousReading ?? previousReading;
      if (previousController.text.isEmpty && initial != null) {
        previousController.text = '$initial';
      }
    }
    if (_initializedMeterFields.add(currentKey)) {
      if (controller.text.isEmpty && currentCharge != null) {
        controller.text = '${currentCharge.currentReading}';
      }
    }
    final current = int.tryParse(controller.text.trim());
    final previous = int.tryParse(previousController.text.trim());
    final previousError = _previousMeterFieldError(previousController);
    final currentError = _currentMeterFieldError(
      previousController,
      controller,
    );
    final quantity = current != null && previous != null && current >= previous
        ? current - previous
        : null;
    final unitPrice = isMeter ? rate?.unitPrice : price?.unitPrice;
    final directPriceController = isElectricity
        ? _electricityUtilityPrice
        : _waterUtilityPrice;
    if (!isMeter && directPriceController.text.isEmpty && price != null) {
      directPriceController.text = '${price.unitPrice}';
    }
    final enteredPrice = _validPositivePrice(directPriceController);
    final amountPrice = isMeter ? unitPrice : enteredPrice;
    final amount = (amountPrice == null || (isMeter && quantity == null)
        ? 0
        : _lineAmount(
            isPerson
                ? (int.tryParse(peopleController.text) ?? 1)
                : isMeter
                ? quantity ?? 0
                : 1,
            amountPrice,
          ));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isElectricity ? Icons.bolt_rounded : Icons.water_drop_outlined,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                isMeter && quantity == null
                    ? '—'
                    : isMeter || enteredPrice != null
                    ? formatVnd(amount)
                    : 'Nhập đơn giá',
                style: TextStyle(color: accent, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<Object>(
            initialValue: selectedMode,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Phương thức tính'),
            items: [
              for (final mode in modes)
                DropdownMenuItem<Object>(
                  value: mode,
                  child: Text(
                    mode is InvoiceElectricityBillingMode
                        ? mode.label
                        : (mode as InvoiceWaterBillingMode).label,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) onModeChanged(value);
            },
          ),
          const SizedBox(height: 10),
          if (isMeter) ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: ValueKey('$type-previous-reading'),
                        controller: previousController,
                        enabled: canEditReadings,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: previousReading == null
                              ? 'Chỉ số ban đầu'
                              : 'Chỉ số kỳ trước',
                          hintText: 'Chưa nhập',
                          suffixText: unit,
                          errorText: canEditReadings ? previousError : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: ValueKey('$type-current-reading'),
                    controller: controller,
                    enabled: canEditReadings,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Chỉ số kỳ này',
                      suffixText: unit,
                      errorText: canEditReadings ? currentError : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  child: Text(
                    quantity == null
                        ? 'Tiêu thụ: — $unit'
                        : 'Tiêu thụ: $quantity $unit',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (rate != null)
                  Text(
                    '${formatVnd(rate.unitPrice)}/$unit',
                    style: TextStyle(color: palette.secondary),
                  ),
                if (widget.access == null)
                  IconButton(
                    tooltip: 'Cập nhật đơn giá',
                    onPressed: () => _configureUtilityRate(
                      isElectricity
                          ? UtilityType.electricity
                          : UtilityType.water,
                    ),
                    icon: Icon(Icons.edit_outlined, color: palette.blue),
                  ),
                if (widget.access == null && rate != null)
                  IconButton(
                    tooltip: 'Xóa hoặc kết thúc đơn giá',
                    onPressed: () => _removeUtilityRate(rate),
                    icon: Icon(Icons.delete_outline, color: palette.red),
                  ),
              ],
            ),
            if (rate == null)
              Text(
                'Chưa có đơn giá $title trong kỳ.',
                style: TextStyle(color: palette.secondary),
              ),
            if (currentCharge != null)
              Text(
                hasIssuedInvoice
                    ? 'Hóa đơn kỳ này đã phát hành; chỉ số đã khóa.'
                    : canEditReadings
                    ? 'Có thể chỉnh chỉ số trước khi phát hành hóa đơn.'
                    : 'Chỉ số đã xác nhận. Tài khoản hiện tại chỉ được sử dụng số đã lưu.',
                style: TextStyle(color: palette.secondary),
              ),
          ] else if (isPerson) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: peopleController,
                    readOnly: room.contract?.occupantCount != null,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Số người',
                      helperText: room.contract?.occupantCount == null
                          ? 'Nhập số người.'
                          : 'Theo hợp đồng.',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: directPriceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Đơn giá (đ/người/tháng)',
                      hintText: 'Nhập đơn giá',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (enteredPrice != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${peopleController.text} người × ${formatVnd(enteredPrice)} = ${formatVnd(amount)}',
                  style: TextStyle(color: palette.secondary),
                ),
              ),
          ] else ...[
            TextField(
              controller: directPriceController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Mức phí cố định (đ/phòng/tháng)',
                hintText: 'Nhập mức phí',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (isMeter && unitPrice == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Chưa có đơn giá công tơ cho kỳ này. Hãy nhập đơn giá công tơ trước khi ghi nhận chỉ số.',
                style: TextStyle(color: palette.secondary),
              ),
            ),
        ],
      ),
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
            labelText: _serviceQuantityLabel(service),
            filled: true,
            fillColor: palette.surfaceRaised,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            'Thành tiền: ${formatVnd(_lineAmount(_serviceQuantity(service), service.priceVnd))}',
            style: TextStyle(color: palette.cyan, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  Future<void> _configureUtilityRate(UtilityType type) async {
    final invoiceCubit = context.read<InvoiceCreationCubit>();
    final utilityRateCubit = context.read<UtilityRateCubit>();
    final catalog = invoiceCubit.state.catalog;
    final room = catalog == null ? null : _selectedRoom(catalog);
    final existing = room == null
        ? null
        : catalog!
              .utilityRatesByRoomId[room.room.id]?[type ==
                      UtilityType.electricity
                  ? InvoiceChargeType.electricity
                  : InvoiceChargeType.water]
              ?.unitPrice;
    final saved = await showDialog<UtilityRate>(
      context: context,
      builder: (_) => _UtilityRateInputDialog(
        type: type,
        initialPrice: existing,
        onSave: (price) async {
          final saved = await utilityRateCubit.updateRate(
            propertyId: widget.propertyId,
            type: type,
            unitPrice: price,
          );
          if (saved == null) {
            throw StateError(
              utilityRateCubit.state.errorMessage ??
                  'Không thể lưu đơn giá ${type.label.toLowerCase()}.',
            );
          }
          invoiceCubit.applyUtilityRate(
            propertyId: widget.propertyId,
            rate: InvoiceUtilityRate(
              id: saved.id,
              type: type == UtilityType.electricity
                  ? InvoiceChargeType.electricity
                  : InvoiceChargeType.water,
              utilityType: type,
              unit: type.unit,
              unitPrice: saved.unitPrice,
            ),
          );
          return saved;
        },
      ),
    );
    if (!mounted || saved == null) return;
    _message('Đã lưu đơn giá ${type.label.toLowerCase()}.');
  }

  Future<void> _removeUtilityRate(InvoiceUtilityRate rate) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa hoặc kết thúc đơn giá?'),
        content: const Text(
          'Nếu đơn giá chưa được sử dụng, Backend sẽ xóa và khôi phục lịch đơn giá an toàn. Nếu đã được hóa đơn hoặc chỉ số sử dụng, đơn giá sẽ được giữ làm lịch sử và kết thúc hiệu lực.',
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
    if (confirmed != true || !mounted) return;
    final utilityType = rate.type == InvoiceChargeType.electricity
        ? UtilityType.electricity
        : UtilityType.water;
    final action = await context.read<UtilityRateCubit>().removeRate(
      propertyId: widget.propertyId,
      rateId: rate.id,
    );
    if (!mounted) return;
    if (action == null) {
      final message =
          context.read<UtilityRateCubit>().state.errorMessage ??
          'Không thể xử lý đơn giá.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    if (action == 'DELETED') {
      context.read<InvoiceCreationCubit>().clearUtilityRate(
        propertyId: widget.propertyId,
        type: rate.type,
      );
      if (utilityType == UtilityType.electricity) {
        _electricityUtilityPrice.clear();
      } else {
        _waterUtilityPrice.clear();
      }
    }
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          action == 'DELETED'
              ? 'Đã xóa đơn giá chưa sử dụng.'
              : 'Đơn giá có lịch sử nên đã được giữ lại và kết thúc hiệu lực.',
        ),
      ),
    );
  }

  Future<bool> _saveUtilityReading(
    InvoiceCreationCatalog catalog,
    RoomDetail room,
  ) async {
    if (_savingUtilityReading) return false;
    final rates = catalog.utilityRatesByRoomId[room.room.id] ?? const {};
    final electricityCharge = _meterCharge(
      catalog,
      room.room.id,
      InvoiceChargeType.electricity,
    );
    final waterCharge = _meterCharge(
      catalog,
      room.room.id,
      InvoiceChargeType.water,
    );
    final recordElectricity = _meterDraftNeedsWrite(
      catalog,
      room,
      InvoiceChargeType.electricity,
    );
    final recordWater = _meterDraftNeedsWrite(
      catalog,
      room,
      InvoiceChargeType.water,
    );
    if ((recordElectricity &&
            electricityCharge == null &&
            !rates.containsKey(InvoiceChargeType.electricity)) ||
        (recordWater &&
            waterCharge == null &&
            !rates.containsKey(InvoiceChargeType.water))) {
      _message('Hãy thiết lập đơn giá cho công tơ đang dùng trong phòng.');
      return false;
    }
    final electricityCurrent = recordElectricity
        ? (int.tryParse(_electricityUsage.text.trim()) ??
              electricityCharge?.currentReading)
        : 0;
    final waterCurrent = recordWater
        ? (int.tryParse(_waterUsage.text.trim()) ?? waterCharge?.currentReading)
        : 0;
    if ((recordElectricity && electricityCurrent == null) ||
        (recordWater && waterCurrent == null)) {
      _message('Nhập chỉ số công tơ hiện tại hợp lệ.');
      return false;
    }
    setState(() => _savingUtilityReading = true);
    try {
      final previousElectricity = recordElectricity
          ? (int.tryParse(_electricityPrevious.text.trim()) ??
                electricityCharge?.previousReading ??
                catalog.utilityPreviousReadingsByRoomId[room
                    .room
                    .id]?[InvoiceChargeType.electricity])
          : null;
      final previousWater = recordWater
          ? (int.tryParse(_waterPrevious.text.trim()) ??
                waterCharge?.previousReading ??
                catalog.utilityPreviousReadingsByRoomId[room
                    .room
                    .id]?[InvoiceChargeType.water])
          : null;
      final electricityPrevious = previousElectricity;
      final waterPrevious = previousWater;
      if (recordElectricity && electricityPrevious == null ||
          recordWater && waterPrevious == null) {
        throw const FormatException(
          'Nhập chỉ số ban đầu hoặc chỉ số kỳ trước trên thẻ công tơ.',
        );
      }
      if (recordElectricity && electricityCurrent! < electricityPrevious! ||
          recordWater && waterCurrent! < waterPrevious!) {
        throw const FormatException(
          'Chỉ số kỳ này không được nhỏ hơn kỳ trước.',
        );
      }
      await context.read<InvoiceCreationCubit>().recordUtilityReadings(
        roomId: room.room.id,
        periodStart: DateTime.utc(_period.year, _period.month),
        electricityPreviousReading: recordElectricity
            ? electricityPrevious!
            : null,
        electricityCurrentReading: recordElectricity
            ? electricityCurrent!
            : null,
        waterPreviousReading: recordWater ? waterPrevious! : null,
        waterCurrentReading: recordWater ? waterCurrent! : null,
      );
      if (!mounted) return false;
      return true;
    } catch (error) {
      if (mounted) {
        final message = error is StateError
            ? error.message.toString()
            : error is FormatException
            ? error.message
            : error.toString().replaceFirst('Bad state: ', '');
        _message('Không thể ghi chỉ số điện nước: $message');
      }
      return false;
    } finally {
      if (mounted) setState(() => _savingUtilityReading = false);
    }
  }

  String _serviceQuantityLabel(ServiceItem service) {
    final unit = service.unit.trim().toLowerCase();
    if (unit == 'người' || unit == 'nguoi') return 'Số người tính phí';
    if (unit == 'kwh') return 'Số kWh điện tiêu thụ';
    if (unit == 'm³' || unit == 'm3') return 'Số m³ nước sử dụng';
    return 'Số lượng / tiêu thụ (${service.unit})';
  }

  Widget _review(InvoiceCreationCatalog catalog, RoomPalette palette) {
    final room = _selectedRoom(catalog);
    if (room == null) return _emptyMessage('Chưa chọn phòng.', palette);
    final dueDate = DateTime(_period.year, _period.month + 1, 5);
    final now = DateTime.now();
    final rent = _isSupplementalSettlement ? null : _rentCalculation(room);
    final electricity = _isSupplementalSettlement
        ? 0
        : _utilityAmount(catalog, room, InvoiceChargeType.electricity);
    final water = _isSupplementalSettlement
        ? 0
        : _utilityAmount(catalog, room, InvoiceChargeType.water);
    final services = _isSupplementalSettlement
        ? const <ServiceItem>[]
        : _selectedServices(catalog);
    final serviceTotal = services.fold<int>(
      0,
      (total, service) =>
          total + _lineAmount(_serviceQuantity(service), service.priceVnd),
    );
    final total = _total(catalog);
    final surcharges = _manualCharges
        .where((item) => item.kind == InvoiceManualChargeKind.surcharge)
        .fold<int>(0, (sum, item) => sum + item.amountVnd);
    final discounts = _manualCharges
        .where((item) => item.kind == InvoiceManualChargeKind.discount)
        .fold<int>(0, (sum, item) => sum + item.amountVnd);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _invoicePreviewHeader(
          room: room,
          issuedAt: now,
          total: total,
          palette: palette,
        ),
        const SizedBox(height: 10),
        _invoicePreviewInfo(
          room: room,
          dueDate: dueDate,
          issuedAt: now,
          palette: palette,
        ),
        const SizedBox(height: 10),
        if (rent case final calculation?) ...[
          _rentPreviewCard(
            room: room,
            calculation: calculation,
            palette: palette,
          ),
          const SizedBox(height: 10),
        ],
        if (!_isSupplementalSettlement)
          _invoiceChargeGroup(
            children: [
              _invoiceChargeLine(
                icon: Icons.bolt_rounded,
                title: 'Tiền điện',
                detail: _utilityReviewDescription(
                  catalog,
                  room,
                  InvoiceChargeType.electricity,
                ),
                amount: electricity,
                color: palette.amber,
                palette: palette,
              ),
              Divider(height: 1, color: palette.border),
              _invoiceChargeLine(
                icon: Icons.water_drop_outlined,
                title: 'Tiền nước',
                detail: _utilityReviewDescription(
                  catalog,
                  room,
                  InvoiceChargeType.water,
                ),
                amount: water,
                color: palette.cyan,
                palette: palette,
              ),
              for (final service in services) ...[
                Divider(height: 1, color: palette.border),
                _invoiceChargeLine(
                  icon: Icons.widgets_outlined,
                  title: service.name,
                  detail:
                      '${_serviceQuantity(service)} ${service.unit} × ${formatVnd(service.priceVnd)}/${service.unit}',
                  amount: _lineAmount(
                    _serviceQuantity(service),
                    service.priceVnd,
                  ),
                  color: palette.blue,
                  palette: palette,
                ),
              ],
            ],
          ),
        const SizedBox(height: 10),
        if (_manualCharges.isNotEmpty) ...[
          const SizedBox(height: 10),
          _invoiceChargeGroup(
            children: [
              for (var index = 0; index < _manualCharges.length; index++) ...[
                if (index > 0) Divider(height: 1, color: palette.border),
                _invoiceChargeLine(
                  icon:
                      _manualCharges[index].kind ==
                          InvoiceManualChargeKind.discount
                      ? Icons.discount_outlined
                      : Icons.add_card_outlined,
                  title:
                      _manualCharges[index].kind ==
                          InvoiceManualChargeKind.discount
                      ? 'Giảm giá · ${_manualCharges[index].name}'
                      : 'Phụ phí · ${_manualCharges[index].name}',
                  detail: 'Chỉ áp dụng cho kỳ hóa đơn này',
                  amount:
                      _manualCharges[index].kind ==
                          InvoiceManualChargeKind.discount
                      ? -_manualCharges[index].amountVnd
                      : _manualCharges[index].amountVnd,
                  color:
                      _manualCharges[index].kind ==
                          InvoiceManualChargeKind.discount
                      ? palette.green
                      : palette.blue,
                  palette: palette,
                ),
              ],
            ],
          ),
        ],
        if (_isSupplementalSettlement) ...[
          RoomPanel(
            child: CheckboxListTile(
              key: const ValueKey('final_settlement_no_duplicate_confirmation'),
              contentPadding: EdgeInsets.zero,
              value: _settlementNoDuplicateConfirmed,
              onChanged: (value) => setState(
                () => _settlementNoDuplicateConfirmed = value ?? false,
              ),
              title: Text(
                'Tôi đã đối chiếu hóa đơn nguồn và xác nhận các khoản phát sinh không bị tính trùng.',
                style: TextStyle(color: palette.text),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 10),
        _invoicePreviewTotal(
          rent: rent?.amount ?? 0,
          electricity: electricity,
          water: water,
          serviceTotal: serviceTotal,
          surchargeTotal: surcharges,
          discountTotal: discounts,
          total: total,
          palette: palette,
        ),
      ],
    );
  }

  Widget _invoicePaymentStatus(RoomPalette palette) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: palette.amber.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: palette.amber.withValues(alpha: .55)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule_rounded, size: 16, color: palette.amber),
        const SizedBox(width: 5),
        Text(
          'Chưa thanh toán',
          style: TextStyle(
            color: palette.amber,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );

  Widget _invoicePreviewHeader({
    required RoomDetail room,
    required DateTime issuedAt,
    required int total,
    required RoomPalette palette,
  }) => RoomPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 390;
            final heading = Row(
              children: [
                _previewIcon(Icons.receipt_long_outlined, palette.blue),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hóa đơn tháng ${_period.month.toString().padLeft(2, '0')}/${_period.year}',
                        style: TextStyle(
                          color: palette.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Lập ngày ${_formatPreviewDate(issuedAt)} · ${room.room.code}',
                        style: TextStyle(color: palette.secondary),
                      ),
                    ],
                  ),
                ),
                if (!compact) const SizedBox(width: 8),
                if (!compact) _invoicePaymentStatus(palette),
              ],
            );
            if (!compact) return heading;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: _invoicePaymentStatus(palette),
                ),
              ],
            );
          },
        ),
        Divider(height: 24, color: palette.border),
        Row(
          children: [
            Expanded(
              child: _previewAmount(
                'Tổng thanh toán',
                total,
                palette,
                color: palette.cyan,
              ),
            ),
            Container(width: 1, height: 44, color: palette.border),
            Expanded(
              child: _previewAmount(
                'Còn phải thanh toán',
                total,
                palette,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _invoicePreviewInfo({
    required RoomDetail room,
    required DateTime dueDate,
    required DateTime issuedAt,
    required RoomPalette palette,
  }) => RoomPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _previewSectionHeading(
          Icons.info_outline_rounded,
          'Thông tin chung',
          palette,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 520;
            final width = twoColumns
                ? (constraints.maxWidth - 14) / 2
                : constraints.maxWidth;
            final info = [
              (Icons.meeting_room_outlined, 'Phòng', room.room.code),
              (Icons.home_outlined, 'Nhà trọ', room.property.name),
              (
                Icons.person_outline_rounded,
                'Người thuê',
                room.tenant?.fullName ?? '—',
              ),
              (
                Icons.calendar_month_outlined,
                'Kỳ thanh toán',
                '${_period.month.toString().padLeft(2, '0')}/${_period.year}',
              ),
              (
                Icons.event_available_outlined,
                'Hạn thanh toán',
                _formatPreviewDate(dueDate),
              ),
              (Icons.event_outlined, 'Ngày lập', _formatPreviewDate(issuedAt)),
            ];
            return Wrap(
              spacing: 14,
              runSpacing: 12,
              children: [
                for (final item in info)
                  SizedBox(
                    width: width,
                    child: _invoiceInfoItem(item.$1, item.$2, item.$3, palette),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _rentPreviewCard({
    required RoomDetail room,
    required InvoiceRentCalculation? calculation,
    required RoomPalette palette,
  }) {
    final monthlyRent = room.contract?.monthlyRentVnd ?? room.room.rentVnd;
    final range = calculation == null
        ? '—'
        : '${formatDate(calculation.activeStart)} – ${formatDate(calculation.activeEnd)}';
    final formula = calculation == null
        ? 'Không có thời gian thuê hợp lệ'
        : calculation.method == RentCalculationMethod.fullMonth
        ? '${formatVnd(calculation.monthlyRent)} × 1 tháng'
        : '${formatVnd(calculation.monthlyRent)} × ${calculation.daysCharged} ÷ ${calculation.daysInPeriod}';
    return RoomPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _previewIcon(Icons.bed_outlined, palette.blue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tiền thuê phòng',
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                formatVnd(calculation?.amount ?? 0),
                style: TextStyle(
                  color: palette.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.surfaceRaised,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                _previewMetaRow(
                  Icons.sell_outlined,
                  'Phương thức tính',
                  calculation?.method.label ?? '—',
                  palette,
                  valueColor: palette.cyan,
                ),
                _previewMetaRow(
                  Icons.date_range_outlined,
                  'Thời gian tính tiền',
                  range,
                  palette,
                ),
                _previewMetaRow(
                  Icons.calculate_outlined,
                  'Công thức',
                  formula,
                  palette,
                ),
                _previewMetaRow(
                  Icons.payments_outlined,
                  'Giá thuê theo hợp đồng',
                  '${formatVnd(monthlyRent)}/tháng',
                  palette,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _invoiceChargeGroup({required List<Widget> children}) => RoomPanel(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    child: Column(children: children),
  );

  Widget _invoiceChargeLine({
    required IconData icon,
    required String title,
    required String detail,
    required int amount,
    required Color color,
    required RoomPalette palette,
    bool panel = false,
  }) {
    final content = Row(
      children: [
        _previewIcon(icon, color, compact: true),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: palette.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(detail, style: TextStyle(color: palette.secondary)),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${amount < 0 ? '−' : ''}${formatVnd(amount.abs())}',
          style: TextStyle(
            color: amount < 0 ? palette.green : palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
    return panel
        ? RoomPanel(child: content)
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: content,
          );
  }

  Widget _invoicePreviewTotal({
    required int rent,
    required int electricity,
    required int water,
    required int serviceTotal,
    required int surchargeTotal,
    required int discountTotal,
    required int total,
    required RoomPalette palette,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Color.lerp(palette.surface, palette.green, .10),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: palette.green.withValues(alpha: .55)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _previewIcon(Icons.account_balance_wallet_outlined, palette.green),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            children: [
              _summaryAmountRow('Tiền thuê phòng', rent, palette),
              _summaryAmountRow('Tiền điện', electricity, palette),
              _summaryAmountRow('Tiền nước', water, palette),
              if (serviceTotal > 0)
                _summaryAmountRow('Dịch vụ', serviceTotal, palette),
              if (surchargeTotal > 0)
                _summaryAmountRow('Phụ phí', surchargeTotal, palette),
              if (discountTotal > 0)
                _summaryAmountRow('Giảm giá', -discountTotal, palette),
              Divider(height: 18, color: palette.border),
              _summaryAmountRow(
                'Tổng thanh toán',
                total,
                palette,
                emphasized: true,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _summaryAmountRow(
    String label,
    int amount,
    RoomPalette palette, {
    bool emphasized = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 220;
        final labelText = Text(
          label,
          style: TextStyle(
            color: palette.text,
            fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
            fontSize: emphasized ? 16 : 14,
          ),
        );
        final amountText = Text(
          '${amount < 0 ? '−' : ''}${formatVnd(amount.abs())}',
          textAlign: compact ? TextAlign.end : TextAlign.start,
          style: TextStyle(
            color: emphasized
                ? palette.cyan
                : amount < 0
                ? palette.green
                : palette.text,
            fontWeight: FontWeight.w800,
            fontSize: emphasized ? 18 : 14,
          ),
        );
        return compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [labelText, amountText],
              )
            : Row(
                children: [
                  Expanded(child: labelText),
                  amountText,
                ],
              );
      },
    ),
  );

  Widget _invoiceInfoItem(
    IconData icon,
    String label,
    String value,
    RoomPalette palette,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: palette.secondary),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: palette.secondary)),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _previewMetaRow(
    IconData icon,
    String label,
    String value,
    RoomPalette palette, {
    Color? valueColor,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, size: 17, color: palette.secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: TextStyle(color: palette.secondary)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? palette.text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _previewSectionHeading(
    IconData icon,
    String title,
    RoomPalette palette,
  ) => Row(
    children: [
      _previewIcon(icon, palette.blue, compact: true),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            color: palette.text,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );

  Widget _previewIcon(IconData icon, Color color, {bool compact = false}) =>
      Container(
        width: compact ? 36 : 44,
        height: compact ? 36 : 44,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(compact ? 11 : 14),
        ),
        child: Icon(icon, size: compact ? 20 : 24, color: color),
      );

  Widget _previewAmount(
    String label,
    int amount,
    RoomPalette palette, {
    bool alignEnd = false,
    Color? color,
  }) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: palette.secondary)),
      const SizedBox(height: 3),
      Text(
        formatVnd(amount),
        style: TextStyle(
          color: color ?? palette.text,
          fontSize: 20,
          fontWeight: FontWeight.w900,
        ),
      ),
    ],
  );

  String _formatPreviewDate(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  String _utilityReviewDescription(
    InvoiceCreationCatalog catalog,
    RoomDetail room,
    InvoiceChargeType type,
  ) {
    final isElectricity = type == InvoiceChargeType.electricity;
    final isMeter = isElectricity
        ? _electricityMode == InvoiceElectricityBillingMode.byKwh
        : _waterMode == InvoiceWaterBillingMode.byM3;
    final isPerson = isElectricity
        ? _electricityMode == InvoiceElectricityBillingMode.byPerson
        : _waterMode == InvoiceWaterBillingMode.byPerson;
    final label = isElectricity ? 'Tiền điện' : 'Tiền nước';
    if (isMeter) {
      final existing =
          (catalog.utilityChargesByRoomId[room.room.id] ?? const [])
              .where((charge) => charge.type == type)
              .firstOrNull;
      final previous =
          existing?.previousReading ??
          _previousReading(catalog, room.room.id, type);
      final current =
          existing?.currentReading ??
          int.tryParse((isElectricity ? _electricityUsage : _waterUsage).text);
      final unit = isElectricity ? 'kWh' : 'm³';
      return current == null || previous == null
          ? '$label · ${isElectricity ? _electricityMode.label : _waterMode.label}'
          : '$label ($previous → $current $unit · ${_meterQuantity(type)} $unit)';
    }
    if (isPerson) {
      final count =
          int.tryParse(
            (isElectricity ? _electricityPersonCount : _waterPersonCount).text,
          ) ??
          room.contract?.occupantCount ??
          1;
      final price = _validPositivePrice(
        isElectricity ? _electricityUtilityPrice : _waterUtilityPrice,
      );
      return price == null
          ? '$label (${isElectricity ? _electricityMode.label : _waterMode.label})'
          : '$label ($count người × ${formatVnd(price)})';
    }
    return '$label cố định theo phòng';
  }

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
          formatVnd(amount),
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
                    if (_step == 2)
                      Expanded(
                        child: Text(
                          'Đã chọn: $selectedCount dịch vụ',
                          style: TextStyle(color: palette.text),
                        ),
                      )
                    else
                      const Spacer(),
                    Text(
                      _stepTotalIsValid(catalog)
                          ? formatVnd(_stepTotal(catalog))
                          : '—',
                      key: const ValueKey('invoice_creation_step_total'),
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
                        key: _step == 3
                            ? const ValueKey('invoice_creation_issue_button')
                            : const ValueKey(
                                'invoice_creation_continue_button',
                              ),
                        onPressed:
                            saving ||
                                !_stepTotalIsValid(catalog) ||
                                (_step == 3 &&
                                    _isSupplementalSettlement &&
                                    !_settlementNoDuplicateConfirmed)
                            ? null
                            : () => _continue(catalog),
                        icon: saving
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                _step == 3
                                    ? Icons.check_rounded
                                    : Icons.arrow_forward_rounded,
                              ),
                        label: Text(
                          saving
                              ? 'Đang lưu...'
                              : _step == 3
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

  Widget _supplementalSettlementNotice(RoomPalette palette) => RoomPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hóa đơn tất toán bổ sung',
          style: TextStyle(color: palette.text, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Hóa đơn định kỳ đã phát hành: ${formatVnd(widget.finalSettlementSourceInvoiceTotal ?? 0)} · Đã thanh toán: ${formatVnd(widget.finalSettlementSourceInvoicePaid ?? 0)} · Còn lại: ${formatVnd(widget.finalSettlementSourceInvoiceRemaining ?? 0)}. Tiền thuê, điện nước và dịch vụ định kỳ không được sao chép. Chỉ thêm khoản phát sinh cuối kỳ và Owner xác nhận không tính trùng.',
          style: TextStyle(color: palette.secondary),
        ),
      ],
    ),
  );
}

class _UtilityRateInputDialog extends StatefulWidget {
  const _UtilityRateInputDialog({
    required this.type,
    required this.onSave,
    this.initialPrice,
  });

  final UtilityType type;
  final int? initialPrice;
  final Future<UtilityRate> Function(int unitPrice) onSave;

  @override
  State<_UtilityRateInputDialog> createState() =>
      _UtilityRateInputDialogState();
}

class _UtilityRateInputDialogState extends State<_UtilityRateInputDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialPrice?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value <= 0 || value > 1000000000000) {
      setState(() => _error = 'Nhập đơn giá lớn hơn 0 và hợp lệ.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.onSave(value);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Không thể lưu đơn giá: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Đơn giá ${widget.type.label.toLowerCase()}'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: 'Giá mỗi ${widget.type.unit} (đ)',
        suffixText: 'đ/${widget.type.unit}',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Lưu đơn giá'),
      ),
    ],
  );
}

class _InvoiceSteps extends StatelessWidget {
  const _InvoiceSteps({required this.current, required this.palette});

  final int current;
  final RoomPalette palette;

  @override
  Widget build(BuildContext context) {
    const labels = ['Thông tin', 'Điện nước', 'Dịch vụ', 'Xem trước'];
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
                  width: 72,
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

class _ManualChargeDialog extends StatefulWidget {
  const _ManualChargeDialog({required this.kind, this.existing});

  final InvoiceManualChargeKind kind;
  final InvoiceManualCharge? existing;

  @override
  State<_ManualChargeDialog> createState() => _ManualChargeDialogState();
}

class _ManualChargeDialogState extends State<_ManualChargeDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.existing == null ? '' : '${widget.existing!.amountVnd}',
  );
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null
          ? widget.kind == InvoiceManualChargeKind.discount
                ? 'Thêm giảm giá'
                : 'Thêm phụ phí'
          : 'Sửa khoản tiền',
    ),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Tên khoản tiền'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Nhập tên khoản tiền.'
                : null,
          ),
          TextFormField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Số tiền (đ)',
              helperText: 'Nhập số dương; giảm giá sẽ tự được trừ.',
            ),
            validator: (value) {
              final amount = int.tryParse(value?.trim() ?? '');
              return amount == null || amount <= 0 || amount > 1000000000
                  ? 'Nhập số tiền từ 1 đến 1.000.000.000 đ.'
                  : null;
            },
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
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(
            context,
            InvoiceManualCharge(
              id:
                  widget.existing?.id ??
                  'manual_${DateTime.now().microsecondsSinceEpoch}',
              kind: widget.kind,
              name: _name.text.trim(),
              amountVnd: int.parse(_amount.text.trim()),
            ),
          );
        },
        child: const Text('Lưu khoản tiền'),
      ),
    ],
  );
}
