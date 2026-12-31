import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/auth/operation_context.dart';
import '../../../../core/network/firebase_environment.dart';
import '../../../../core/utils/vn_format.dart';
import '../datasources/billing_api_data_source.dart';
import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/entities/room_utility_billing_config.dart';
import '../../../service/domain/entities/service_records.dart';
import '../../../utility/domain/entities/utility_rate.dart';
import '../../domain/entities/invoice_creation.dart';
import '../../domain/entities/owner_invoice.dart';
import '../../domain/repositories/invoice_creation_repository.dart';
import '../../domain/repositories/owner_bill_repository.dart';
import '../../domain/services/invoice_money_calculator.dart';
import '../../domain/services/invoice_rent_calculator.dart';

/// Owner invoice data source/repository. It never falls back to mock data.
class FirestoreOwnerInvoiceRepository
    implements OwnerBillRepository, InvoiceCreationRepository {
  FirestoreOwnerInvoiceRepository(
    this._firestore,
    this._auth,
    this._rooms, {
    OperationContext? operationContext,
    BillingApiDataSource? billingApi,
  }) : _operationContext = operationContext,
       _billingApi = billingApi;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirestoreRoomDataSource _rooms;
  final OperationContext? _operationContext;
  final BillingApiDataSource? _billingApi;
  bool get _isManager => _operationContext?.role == OperationRole.manager;
  String _ownerId() => _operationContext?.ownerUid ?? _uid();
  static const _server = GetOptions(source: Source.server);
  static const _calculator = InvoiceMoneyCalculator();
  static const _rentCalculator = InvoiceRentCalculator();
  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Vui lòng đăng nhập lại.');
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi. Vui lòng thử lại.');
    }
  }

  DateTime _periodStart(String billingPeriod) {
    final match = RegExp(
      r'^(0[1-9]|1[0-2])/(20\d{2}|19\d{2})$',
    ).firstMatch(billingPeriod);
    if (match == null) throw const FormatException('Kỳ hóa đơn không hợp lệ.');
    return DateTime.utc(int.parse(match[2]!), int.parse(match[1]!));
  }

  DateTime _periodEnd(DateTime start) =>
      DateTime.utc(start.year, start.month + 1, 0);

  DateTime _vietnamCalendarDate(DateTime value) {
    final vietnamTime = value.toUtc().add(const Duration(hours: 7));
    return DateTime.utc(vietnamTime.year, vietnamTime.month, vietnamTime.day);
  }

  int _billableRentDays({
    required DateTime contractStart,
    required DateTime contractEnd,
    required DateTime periodStart,
    required DateTime periodEnd,
  }) {
    final firstDay = DateTime.utc(periodStart.year, periodStart.month, 1);
    final lastDay = DateTime.utc(
      periodEnd.year,
      periodEnd.month,
      periodEnd.day,
    );
    final start = _vietnamCalendarDate(contractStart);
    final end = _vietnamCalendarDate(contractEnd);
    final billStart = start.isAfter(firstDay) ? start : firstDay;
    final billEnd = end.isBefore(lastDay) ? end : lastDay;
    if (billEnd.isBefore(billStart)) return 0;
    return billEnd.difference(billStart).inDays + 1;
  }

  String _invoiceId(String roomId, DateTime start, String contractId) =>
      '${roomId}_${start.year}${start.month.toString().padLeft(2, '0')}_$contractId';

  String _finalSettlementInvoiceId(String roomId, String contractId) =>
      '${roomId}_FINAL_$contractId';

  Future<
    List<
      MapEntry<
        QueryDocumentSnapshot<Map<String, dynamic>>,
        Map<String, dynamic>
      >
    >
  >
  _contractsForRoom(String roomId, {String? propertyId}) async {
    var query = _firestore
        .collection('Contracts')
        .where('room_id', isEqualTo: roomId);
    if (_isManager && propertyId != null) {
      query = query
          .where('owner_id', isEqualTo: _ownerId())
          .where('property_id', isEqualTo: propertyId)
          .where('contract_status', whereIn: const ['ACTIVE', 'ENDED']);
    }
    final snapshot = await query.get(_server);
    return [for (final doc in snapshot.docs) MapEntry(doc, doc.data())];
  }

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  }) async {
    final catalogTrace = Stopwatch()..start();
    void trace(String stage, [int? count]) {
      if (!kDebugMode) return;
      final suffix = count == null ? '' : ' count=$count';
      debugPrint(
        '[invoice-catalog] $stage$suffix elapsedMs=$catalogTrace.elapsedMilliseconds',
      );
    }
    trace('start');
    final actorUid = _uid();
    final ownerId = _ownerId();
    if (_isManager) _operationContext!.require(propertyId, 'bills');

    final selectedStart = DateTime(
      (periodStart ?? DateTime.now()).year,
      (periodStart ?? DateTime.now()).month,
    );
    final start = DateTime.utc(selectedStart.year, selectedStart.month);
    final end = _periodEnd(start);
    final inventory = _isManager
        ? await _rooms.getInventoryForProperties({propertyId})
        : await _rooms.getInventory();
    trace('inventory-loaded', inventory.rooms.length);
    _checkSession(actorUid);
    final property = inventory.properties.where(
      (item) => item.id == propertyId,
    );
    if (property.length != 1 || property.single.ownerId != ownerId) {
      throw StateError('Không tìm thấy nhà trọ thuộc tài khoản hiện tại.');
    }
    if (property.single.status != PropertyStatus.active) {
      throw StateError(
        'Nhà trọ đã được lưu trữ hoặc ngừng hoạt động; không thể tạo hóa đơn.',
      );
    }
    final rooms = inventory.rooms.where(
      (room) => room.propertyId == propertyId,
    );
    final List<DocumentSnapshot<Map<String, dynamic>>> serviceDocs;
    if (_isManager) {
      // Start with room applications inside the assigned property. Query each
      // service separately below so Rules can verify the real Service owner;
      // this also supports legacy AppliedServices without owner_id.
      final applications = await _firestore
          .collection('AppliedServices')
          .where('property_id', isEqualTo: propertyId)
          .get(_server);
      final serviceIds = applications.docs
          .map((doc) => doc.data()['service_id'])
          .whereType<String>()
          .toSet();
      final snapshots = await Future.wait(
        serviceIds.map((id) async {
          final snapshot = await _firestore
              .collection('Services')
              .doc(id)
              .get(_server);
          return snapshot;
        }),
      );
      serviceDocs = snapshots
          .where((doc) => doc.exists && doc.data()?['owner_id'] == ownerId)
          .toList(growable: false);
    } else {
      serviceDocs =
          (await _firestore
                  .collection('Services')
                  .where('owner_id', isEqualTo: ownerId)
                  .get(_server))
              .docs;
    }
    trace('services-loaded', serviceDocs.length);
    _checkSession(actorUid);
    // AppliedServices is the source of the room-specific price and effective
    // period. Query each known Service ID so Firestore Rules can prove the
    // Owner relationship for every result.
    final applicationsByService =
        <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    await Future.wait(
      serviceDocs.map((serviceDoc) async {
        var query = _firestore
            .collection('AppliedServices')
            .where('service_id', isEqualTo: serviceDoc.id);
        if (_isManager) {
          query = query.where('property_id', isEqualTo: propertyId);
        }
        final applications = await query.get(_server);
        applicationsByService[serviceDoc.id] = applications.docs;
      }),
    );
    trace('service-applications-loaded', serviceDocs.length);
    _checkSession(actorUid);

    final roomDetails = <RoomDetail>[];
    final rents = <String, int>{};
    final rentDaysByRoom = <String, int>{};
    final servicesByRoom = <String, Map<String, InvoiceServicePrice>>{};
    final utilitiesByRoom = <String, List<InvoiceUtilityCharge>>{};
    final utilityRatesByRoom =
        <String, Map<InvoiceChargeType, InvoiceUtilityRate>>{};
    final utilityPreviousReadingsByRoom =
        <String, Map<InvoiceChargeType, int>>{};
    final utilityCurrentTypesByRoom = <String, Set<InvoiceChargeType>>{};
    final utilityBillingByRoom = <String, RoomUtilityBillingConfig>{};
    final utilityServicePricesByRoom =
        <String, Map<InvoiceChargeType, InvoiceUtilityServicePrice>>{};
    final roomsWithCurrentUtilityReading = <String>{};
    final roomsWithIssuedInvoices = <String>{};
    final serviceItems = <String, ServiceItem>{};
    final warnings = <String>{};
    final propertyRecord = property.single;

    for (final room in rooms) {
      trace('room-start');
      if (room.archived) {
        warnings.add(
          'Phòng ${room.code} đã được lưu trữ; không thể tạo hóa đơn.',
        );
        continue;
      }
      if (room.status != RoomStatus.occupied) {
        warnings.add(
          room.status == RoomStatus.maintenance
              ? 'Phòng ${room.code} đang bảo trì; không thể tạo hóa đơn định kỳ.'
              : 'Phòng ${room.code} chưa có người thuê; không thể tạo hóa đơn định kỳ.',
        );
        continue;
      }
      final matches = await _contractsForRoom(room.id, propertyId: propertyId);
      trace('room-contracts-loaded', matches.length);
      _checkSession(actorUid);
      final valid =
          <
            (QueryDocumentSnapshot<Map<String, dynamic>>, Map<String, dynamic>)
          >[];
      for (final entry in matches) {
        final data = entry.value;
        final contractStart = _date(data['start_date']);
        // A terminated contract keeps its originally agreed end date for
        // history. Availability and billing eligibility must stop at the
        // actual move-out date so a replacement tenancy in the same room does
        // not appear as a second overlapping contract for future periods.
        final contractEnd = data['contract_status'] == 'ENDED'
            ? _date(data['move_out_date'])
            : _date(data['end_date']);
        final tenantId = data['tenant_id'];
        if (data['owner_id'] != ownerId ||
            data['property_id'] != propertyId ||
            data['room_id'] != room.id ||
            data['representative_tenant_id'] != tenantId ||
            tenantId is! String ||
            tenantId.isEmpty ||
            tenantId.contains('/') ||
            data['contract_status'] is! String ||
            !['ACTIVE', 'ENDED'].contains(data['contract_status']) ||
            contractStart == null ||
            contractEnd == null ||
            data['monthly_rent'] is! int ||
            (data['monthly_rent'] as int) < 0) {
          continue;
        }
        final activeDays = _billableRentDays(
          contractStart: contractStart,
          contractEnd: contractEnd,
          periodStart: start,
          periodEnd: end,
        );
        if (activeDays == 0) {
          warnings.add(
            'Hợp đồng phòng ${room.code} không có ngày thuê trong kỳ thanh toán.',
          );
          continue;
        }
        valid.add((entry.key, data));
      }
      if (valid.isEmpty) continue;
      // A direct get of a not-yet-created invoice is denied by scoped Rules
      // because there is no resource whose ownership can be checked. Query
      // only invoices for this Owner, Property and Room instead, then match
      // the exact period and contract locally. An older ended contract may
      // already have a paid invoice in this month while a replacement contract
      // is also eligible; that invoice must not hide the replacement tenant.
      var periodInvoiceQuery = _firestore
          .collection('Invoices')
          .where('owner_id', isEqualTo: ownerId)
          .where('property_id', isEqualTo: propertyId)
          .where('room_id', isEqualTo: room.id);
      if (_isManager) {
        // Managers may read issued invoices only. Keep the catalog query
        // provably within that Rules predicate instead of asking Firestore to
        // evaluate it against draft or malformed historical documents.
        periodInvoiceQuery = periodInvoiceQuery.where(
          'invoice_status',
          whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'],
        );
      }
      final periodInvoices = await periodInvoiceQuery.get(_server);
      trace('room-invoices-loaded', periodInvoices.docs.length);
      _checkSession(actorUid);
      final billedContractIds = <String>{};
      var ambiguousLegacyInvoice = false;
      final periodLabel =
          '${start.month.toString().padLeft(2, '0')}/${start.year}';
      final legacyPeriodId =
          '${room.id}_${start.year}${start.month.toString().padLeft(2, '0')}';
      for (final invoice in periodInvoices.docs) {
        final invoiceData = invoice.data();
        if (invoiceData['billing_period'] != periodLabel) continue;
        if (invoiceData['invoice_status'] == 'CANCELLED') continue;
        final contractId = invoiceData['contract_id'];
        if (contractId is String && contractId.isNotEmpty) {
          billedContractIds.add(contractId);
        } else if (invoice.id == legacyPeriodId ||
            valid.any(
              (entry) => invoice.id == _invoiceId(room.id, start, entry.$1.id),
            )) {
          // A legacy room-period invoice without contract_id cannot safely be
          // attributed to one of multiple overlapping historical contracts.
          ambiguousLegacyInvoice = true;
        }
      }
      if (ambiguousLegacyInvoice) {
        warnings.add(
          'Phòng ${room.code} có hóa đơn legacy trong kỳ nhưng thiếu mã hợp đồng; cần đối chiếu trước khi lập thêm.',
        );
        continue;
      }
      final eligible = valid
          .where((entry) => !billedContractIds.contains(entry.$1.id))
          .toList(growable: false);
      var selected = eligible;
      if (eligible.isEmpty && valid.length == 1) {
        // Keep the room in the catalog so the wizard can explain why a
        // regular invoice is blocked and still support the explicit final
        // settlement flow for the same contract.
        selected = valid;
      } else if (eligible.isEmpty && valid.length > 1) {
        final activeBilled = valid
            .where((entry) => entry.$2['contract_status'] == 'ACTIVE')
            .toList(growable: false);
        if (activeBilled.length == 1) {
          selected = activeBilled;
        } else {
          warnings.add(
            'Phòng ${room.code} có nhiều hợp đồng đã lập hóa đơn trong kỳ; cần đối chiếu trước.',
          );
          continue;
        }
      } else if (eligible.length > 1) {
        final active = eligible
            .where((entry) => entry.$2['contract_status'] == 'ACTIVE')
            .toList(growable: false);
        if (active.length == 1) {
          selected = active;
          warnings.add(
            'Phòng ${room.code} có hợp đồng cũ trong cùng kỳ; chỉ hợp đồng đang hiệu lực được chọn.',
          );
        } else {
          warnings.add(
            'Phòng ${room.code} có nhiều hợp đồng chưa được lập hóa đơn trong kỳ; cần đối chiếu trước.',
          );
          continue;
        }
      }
      final (contractDoc, contractData) = selected.single;
      final alreadyBilledForSelectedContract = billedContractIds.contains(
        contractDoc.id,
      );
      if (alreadyBilledForSelectedContract) {
        roomsWithIssuedInvoices.add(room.id);
        warnings.add(
          'Phòng ${room.code} đã có hóa đơn cho hợp đồng hiện tại trong kỳ này.',
        );
      } else if (billedContractIds.isNotEmpty) {
        warnings.add(
          'Phòng ${room.code} đã có hóa đơn của hợp đồng trước trong kỳ; hóa đơn mới sẽ gắn với hợp đồng hiện tại.',
        );
      }
      final tenantId = contractData['tenant_id'] as String;
      final tenantDoc = await _firestore
          .collection('Tenants')
          .doc(tenantId)
          .get(_server);
      trace('room-tenant-loaded');
      _checkSession(actorUid);
      final tenantData = tenantDoc.data();
      if (tenantData == null ||
          tenantData['tenant_id'] != tenantId ||
          tenantData['owner_id'] != ownerId ||
          tenantData['full_name'] is! String) {
        warnings.add('Phòng ${room.code} có hồ sơ người thuê không hợp lệ.');
        continue;
      }
      final tenantUserDocumentId = tenantData['user_id'];
      final tenantIsLinked = tenantData['link_status'] == 'LINKED';
      final tenantHasUserId =
          tenantUserDocumentId is String &&
          tenantUserDocumentId.isNotEmpty &&
          !tenantUserDocumentId.contains('/');
      if ((tenantUserDocumentId != null && !tenantHasUserId) ||
          tenantIsLinked != tenantHasUserId) {
        warnings.add(
          'Phòng ${room.code} có liên kết tài khoản người thuê không hợp lệ.',
        );
        continue;
      }

      late final _RoomUtilityCatalog roomUtilities;
      try {
        roomUtilities = await _utilityCatalog(
          propertyId: propertyId,
          roomId: room.id,
          period: start,
        );
        trace('room-utilities-loaded', roomUtilities.charges.length);
      } on StateError catch (error) {
        warnings.add('Phòng ${room.code}: $error');
        continue;
      } on FormatException catch (error) {
        warnings.add('Phòng ${room.code}: $error');
        continue;
      }
      _checkSession(actorUid);
      final periodUtilities = roomUtilities.charges;

      final contractStart = _date(contractData['start_date'])!;
      final contractEnd = _date(contractData['end_date'])!;
      roomDetails.add(
        RoomDetail(
          room: room,
          property: propertyRecord,
          tenant: TenantRecord(
            id: tenantId,
            fullName: tenantData['full_name'] as String,
            phone: tenantData['phone_number'] is String
                ? tenantData['phone_number'] as String
                : '',
            roomId: room.id,
            userDocumentId: tenantUserDocumentId as String?,
          ),
          contract: ContractRecord(
            id: contractDoc.id,
            roomId: room.id,
            tenantId: tenantId,
            startDate: contractStart,
            endDate: contractEnd,
            depositVnd: contractData['deposit_amount'] is int
                ? contractData['deposit_amount'] as int
                : 0,
            monthlyRentVnd: contractData['monthly_rent'] as int,
            occupantCount:
                contractData['occupant_count'] is int &&
                    (contractData['occupant_count'] as int) > 0
                ? contractData['occupant_count'] as int
                : null,
          ),
          invoices: const [],
          utilityReadings: const [],
          repairRequests: const [],
        ),
      );
      final rentDays = _billableRentDays(
        contractStart: contractStart,
        contractEnd: contractEnd,
        periodStart: start,
        periodEnd: end,
      );
      rentDaysByRoom[room.id] = rentDays;
      rents[room.id] =
          (contractData['monthly_rent'] as int) * rentDays ~/ end.day;

      servicesByRoom[room.id] = {};
      utilityServicePricesByRoom[room.id] = {};
      for (final serviceDoc in serviceDocs) {
        final data = serviceDoc.data()!;
        final service = _service(serviceDoc.id, data);
        final appliesToRoom = switch (service.scopeType) {
          ServiceScopeType.entireSystem => true,
          ServiceScopeType.selectedProperties => service.propertyIds.contains(
            propertyId,
          ),
          ServiceScopeType.selectedRooms => service.roomIds.contains(room.id),
        };
        if (service.status != ServiceStatus.active || !appliesToRoom) continue;
        final roomApplications = (applicationsByService[service.id] ?? [])
            .where((application) {
              final data = application.data();
              return data['room_id'] == room.id;
            })
            .toList(growable: false);
        final effectiveApplications = roomApplications
            .where((application) {
              final data = application.data();
              final effectiveFrom = _date(data['effective_from']);
              final effectiveTo = _date(data['effective_to']);
              return data['property_id'] == propertyId &&
                  data['price'] is int &&
                  (data['price'] as int) >= 0 &&
                  effectiveFrom != null &&
                  !effectiveFrom.isAfter(end) &&
                  (effectiveTo == null || !effectiveTo.isBefore(start));
            })
            .toList(growable: false);
        if (roomApplications.isNotEmpty && effectiveApplications.length != 1) {
          warnings.add(
            'Dịch vụ ${service.name} có lịch sử áp dụng bị thiếu hoặc trùng trong kỳ.',
          );
          continue;
        }
        final application = effectiveApplications.isEmpty
            ? null
            : effectiveApplications.single;
        final price = InvoiceServicePrice(
          appliedServiceId: application?.id,
          unitPrice: application?.data()['price'] as int? ?? service.priceVnd,
        );
        serviceItems[service.id] = service;
        final utilityType = _invoiceUtilityServiceType(service);
        if (utilityType != null) {
          final prices = utilityServicePricesByRoom[room.id]!;
          if (prices.containsKey(utilityType)) {
            warnings.add(
              'Phòng ${room.code} có nhiều dịch vụ ${_utilityFeeLabel(utilityType)} áp dụng. Chỉ được giữ một dịch vụ.',
            );
            prices.remove(utilityType);
          } else {
            prices[utilityType] = InvoiceUtilityServicePrice(
              serviceId: service.id,
              unitPrice: price.unitPrice,
              unit: service.unit,
              appliedServiceId: price.appliedServiceId,
            );
            servicesByRoom[room.id]![service.id] = price;
          }
          continue;
        }
        if (_isUtilityService(service)) continue;
        servicesByRoom[room.id]![service.id] = price;
      }

      utilitiesByRoom[room.id] = periodUtilities;
      utilityRatesByRoom[room.id] = roomUtilities.rates;
      utilityPreviousReadingsByRoom[room.id] = roomUtilities.previousReadings;
      utilityCurrentTypesByRoom[room.id] = roomUtilities.currentReadingTypes;
      utilityBillingByRoom[room.id] = room.utilityBilling;
      if (roomUtilities.hasCurrentPeriodReading) {
        roomsWithCurrentUtilityReading.add(room.id);
      }
    }
    trace('complete', roomDetails.length);
    return InvoiceCreationCatalog(
      rooms: List.unmodifiable(roomDetails),
      services: List.unmodifiable(serviceItems.values),
      rentVndByRoomId: Map.unmodifiable(rents),
      rentDaysByRoomId: Map.unmodifiable(rentDaysByRoom),
      servicePricesByRoomId: Map.unmodifiable({
        for (final entry in servicesByRoom.entries)
          entry.key: Map<String, InvoiceServicePrice>.unmodifiable(entry.value),
      }),
      utilityChargesByRoomId: Map.unmodifiable({
        for (final entry in utilitiesByRoom.entries)
          entry.key: List<InvoiceUtilityCharge>.unmodifiable(entry.value),
      }),
      utilityRatesByRoomId: Map.unmodifiable({
        for (final entry in utilityRatesByRoom.entries)
          entry.key: Map<InvoiceChargeType, InvoiceUtilityRate>.unmodifiable(
            entry.value,
          ),
      }),
      utilityBillingByRoomId: Map.unmodifiable(utilityBillingByRoom),
      utilityPreviousReadingsByRoomId: Map.unmodifiable({
        for (final entry in utilityPreviousReadingsByRoom.entries)
          entry.key: Map<InvoiceChargeType, int>.unmodifiable(entry.value),
      }),
      utilityTypesWithCurrentReadingsByRoomId: Map.unmodifiable({
        for (final entry in utilityCurrentTypesByRoom.entries)
          entry.key: Set<InvoiceChargeType>.unmodifiable(entry.value),
      }),
      utilityServicePricesByRoomId: Map.unmodifiable({
        for (final entry in utilityServicePricesByRoom.entries)
          entry.key:
              Map<InvoiceChargeType, InvoiceUtilityServicePrice>.unmodifiable(
                entry.value,
              ),
      }),
      roomsWithCurrentUtilityReading: Set.unmodifiable(
        roomsWithCurrentUtilityReading,
      ),
      roomsWithIssuedInvoices: Set.unmodifiable(roomsWithIssuedInvoices),
      warnings: List.unmodifiable(warnings),
    );
  }

  @override
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) async {
    final actorUid = _uid();
    final ownerId = _ownerId();
    final room = await _firestore.collection('Rooms').doc(roomId).get(_server);
    _checkSession(actorUid);
    final propertyId = room.data()?['property_id'];
    if (!room.exists || propertyId is! String || propertyId.isEmpty) {
      throw StateError('Không tìm thấy phòng cần ghi chỉ số.');
    }
    if (_isManager) _operationContext!.require(propertyId, 'utilityReadings');
    final recordElectricity = electricityCurrentReading != null;
    final recordWater = waterCurrentReading != null;
    if (!recordElectricity && !recordWater) return;
    final note =
        'Ghi nhận khi lập hóa đơn ${periodStart.month.toString().padLeft(2, '0')}/${periodStart.year}';
    final selectedPeriod = DateTime.utc(periodStart.year, periodStart.month);
    // Each meter has its own lock and immutable reading history. Keep each
    // meter write atomic on its own so Manager Rules evaluate one meter's
    // reading, audit and lock writes together without exhausting the Rules
    // access-call budget when both meters need a prior-reading adjustment.
    // A partial success is safe: exact retries reuse the confirmed first
    // reading while the missing meter is written on the next attempt.
    if (recordElectricity) {
      await _rooms.addUtilityReading(
        roomId: roomId,
        electricityKwh: electricityCurrentReading,
        waterM3: 0,
        note: note,
        initialElectricityPreviousReading: electricityPreviousReading,
        periodStart: selectedPeriod,
        recordElectricity: true,
        recordWater: false,
      );
    }
    if (recordWater) {
      await _rooms.addUtilityReading(
        roomId: roomId,
        electricityKwh: 0,
        waterM3: waterCurrentReading,
        note: note,
        initialWaterPreviousReading: waterPreviousReading,
        periodStart: selectedPeriod,
        recordElectricity: false,
        recordWater: true,
      );
    }
    _checkSession(actorUid);
    if (_ownerId() != ownerId) {
      throw StateError('Phạm vi Owner đã thay đổi. Vui lòng thử lại.');
    }
  }

  Future<_RoomUtilityCatalog> _utilityCatalog({
    required String propertyId,
    required String roomId,
    required DateTime period,
  }) async {
    final end = _periodEnd(period);
    final readings = await _firestore
        .collection('UtilityReadings')
        .where('room_id', isEqualTo: roomId)
        .where('property_id', isEqualTo: propertyId)
        .get(_server);
    final rates = await _firestore
        .collection('UtilityRates')
        .where('property_id', isEqualTo: propertyId)
        .get(_server);
    final charges = <InvoiceUtilityCharge>[];
    final periodLabel =
        '${period.month.toString().padLeft(2, '0')}/${period.year}';
    final hasCurrentPeriodReading = readings.docs.any((doc) {
      final data = doc.data();
      return data['property_id'] == propertyId &&
          data['billing_period'] == periodLabel &&
          data['utility_type'] is String;
    });
    final rateByType = <InvoiceChargeType, InvoiceUtilityRate>{};
    final previousReadings = <InvoiceChargeType, int>{};
    final currentReadingTypes = <InvoiceChargeType>{};
    for (final (type, feeType, unit) in [
      ('ELECTRICITY', InvoiceChargeType.electricity, 'kWh'),
      ('WATER', InvoiceChargeType.water, 'm³'),
    ]) {
      final periodReadings = readings.docs.where((doc) {
        final data = doc.data();
        return data['property_id'] == propertyId &&
            data['utility_type'] == type &&
            data['billing_period'] == periodLabel;
      }).toList();
      final coveringRates = rates.docs.where((doc) {
        final data = doc.data();
        final from = _date(data['effective_from']);
        final to = _date(data['effective_to']);
        final coversWholePeriod =
            from != null &&
            !from.isAfter(period) &&
            (to == null || !to.isBefore(end));
        // A rate created during the selected month is the active price for a
        // bill issued now. Older invoices retain their immutable rate snapshot.
        final activeWhenIssuing =
            from != null &&
            to == null &&
            !from.isAfter(DateTime.now()) &&
            !from.isAfter(end);
        return data['utility_type'] == type &&
            data['unit'] == unit &&
            data['unit_price'] is int &&
            (data['unit_price'] as int) >= 0 &&
            (coversWholePeriod || activeWhenIssuing);
      }).toList();
      if (periodReadings.length > 1 || coveringRates.length > 1) {
        throw StateError(
          'Thiếu hoặc trùng chỉ số/đơn giá ${type == 'ELECTRICITY' ? 'điện' : 'nước'} của phòng trong kỳ.',
        );
      }
      if (periodReadings.isNotEmpty) currentReadingTypes.add(feeType);
      if (coveringRates.length == 1) {
        final rateData = coveringRates.single.data();
        rateByType[feeType] = InvoiceUtilityRate(
          id: coveringRates.single.id,
          type: feeType,
          utilityType: type == 'ELECTRICITY'
              ? UtilityType.electricity
              : UtilityType.water,
          unit: unit,
          unitPrice: rateData['unit_price'] as int,
        );
      }
      final prior =
          readings.docs.where((doc) {
            final data = doc.data();
            final readingPeriod = data['billing_period'];
            if (data['property_id'] != propertyId ||
                data['utility_type'] != type ||
                readingPeriod is! String ||
                data['reading_status'] != 'CONFIRMED' ||
                data['current_reading'] is! int) {
              return false;
            }
            final parts = readingPeriod.split('/');
            if (parts.length != 2) return false;
            final year = int.tryParse(parts[1]);
            final month = int.tryParse(parts[0]);
            if (year == null || month == null || month < 1 || month > 12) {
              return false;
            }
            return DateTime.utc(year, month).isBefore(period);
          }).toList()..sort((a, b) {
            DateTime monthOf(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
              final pieces = (doc.data()['billing_period'] as String).split(
                '/',
              );
              return DateTime.utc(int.parse(pieces[1]), int.parse(pieces[0]));
            }

            return monthOf(b).compareTo(monthOf(a));
          });
      if (prior.isNotEmpty) {
        previousReadings[feeType] =
            prior.first.data()['current_reading'] as int;
      }
      if (periodReadings.isEmpty || coveringRates.isEmpty) continue;
      final reading = periodReadings.single;
      final data = reading.data();
      final rate = coveringRates.single;
      if (data['reading_status'] != 'CONFIRMED' ||
          data['previous_reading'] is! int ||
          data['current_reading'] is! int) {
        throw StateError(
          'Chỉ số ${type == 'ELECTRICITY' ? 'điện' : 'nước'} chưa được xác nhận hoặc không hợp lệ.',
        );
      }
      final previous = data['previous_reading'] as int;
      final current = data['current_reading'] as int;
      final quantity = _calculator.utilityQuantity(
        previous: previous,
        current: current,
      );
      final price = rate.data()['unit_price'] as int;
      final source = InvoiceUtilityCharge(
        type: feeType,
        readingId: reading.id,
        rateId: rate.id,
        previousReading: previous,
        currentReading: current,
        unit: unit,
        unitPrice: price,
        quantity: quantity,
        amount: 0,
      );
      charges.add(_calculator.utilityCharge(source: source));
    }
    return _RoomUtilityCatalog(
      charges: List.unmodifiable(charges),
      rates: Map.unmodifiable(rateByType),
      previousReadings: Map.unmodifiable(previousReadings),
      currentReadingTypes: Set.unmodifiable(currentReadingTypes),
      hasCurrentPeriodReading: hasCurrentPeriodReading,
    );
  }

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) async {
    final actorUid = _uid();
    final ownerId = _ownerId();
    if (_isManager) {
      final propertyId = request.propertyId;
      if (propertyId == null) {
        throw const FormatException('Thiếu nhà trọ để lập hóa đơn.');
      }
      _operationContext!.require(propertyId, 'bills');
    }
    final period = _periodStart(request.billingPeriod);
    final end = _periodEnd(period);
    if (request.dueDate.isBefore(end) ||
        request.serviceQuantities.values.any((value) => value < 0)) {
      throw const FormatException('Hạn thanh toán hoặc số lượng không hợp lệ.');
    }
    if (request.serviceQuantities.length > 4) {
      throw const FormatException('Mỗi hóa đơn hỗ trợ tối đa 4 dịch vụ.');
    }
    final catalog = await getCatalog(
      propertyId: request.propertyId ?? '',
      periodStart: period,
    );
    _checkSession(actorUid);
    final roomMatches = catalog.rooms
        .where((item) => item.room.id == request.roomId)
        .toList();
    if (roomMatches.length != 1) {
      throw StateError('Phòng không có đúng một hợp đồng hợp lệ cho kỳ này.');
    }
    final detail = roomMatches.single;
    final contract = detail.contract!;
    if (contract.monthlyRentVnd == null || detail.tenant == null) {
      throw StateError('Thiếu hợp đồng hoặc hồ sơ người thuê.');
    }
    final finalSettlement =
        request.finalSettlementContractId != null ||
        request.finalSettlementTenantId != null ||
        request.finalSettlementMoveOutDate != null;
    if (finalSettlement &&
        (request.finalSettlementContractId != contract.id ||
            request.finalSettlementTenantId != detail.tenant!.id ||
            request.finalSettlementMoveOutDate == null)) {
      throw const FormatException(
        'Ngữ cảnh hóa đơn tất toán không khớp hợp đồng và người thuê hiện tại.',
      );
    }
    if (finalSettlement && _isManager) {
      throw const FormatException(
        'Chỉ Owner có thể phát hành hóa đơn tất toán.',
      );
    }
    final settlementMoveOut = request.finalSettlementMoveOutDate;
    if (settlementMoveOut != null &&
        (settlementMoveOut.isBefore(contract.startDate) ||
            settlementMoveOut.isAfter(DateTime.now()))) {
      throw const FormatException('Ngày dọn đi thực tế không hợp lệ.');
    }
    final rentCalculation = _rentCalculator.calculate(
      monthlyRent: contract.monthlyRentVnd!,
      contractStart: contract.startDate,
      contractEnd: contract.endDate,
      period: period,
      method: request.rentCalculationMethod,
      contractEndOverride: settlementMoveOut,
    );
    final meterCharges =
        (catalog.utilityChargesByRoomId[request.roomId] ??
                const <InvoiceUtilityCharge>[])
            .where(
              (charge) =>
                  (charge.type == InvoiceChargeType.electricity &&
                      request.electricityMode ==
                          InvoiceElectricityBillingMode.byKwh) ||
                  (charge.type == InvoiceChargeType.water &&
                      request.waterMode == InvoiceWaterBillingMode.byM3),
            )
            .toList(growable: false);
    final hasSupplementalSource =
        finalSettlement && request.finalSettlementSourceInvoiceId != null;
    if (!hasSupplementalSource &&
        request.electricityMode == InvoiceElectricityBillingMode.byKwh &&
        !meterCharges.any(
          (charge) => charge.type == InvoiceChargeType.electricity,
        )) {
      throw StateError('Thiếu chỉ số điện đã xác nhận cho kỳ hóa đơn.');
    }
    if (!hasSupplementalSource &&
        request.waterMode == InvoiceWaterBillingMode.byM3 &&
        !meterCharges.any((charge) => charge.type == InvoiceChargeType.water)) {
      throw StateError('Thiếu chỉ số nước đã xác nhận cho kỳ hóa đơn.');
    }
    final utilityServicePrices =
        catalog.utilityServicePricesByRoomId[request.roomId] ?? const {};
    final electricityUnitPrice =
        request.electricityUnitPrice ??
        utilityServicePrices[InvoiceChargeType.electricity]?.unitPrice;
    final waterUnitPrice =
        request.waterUnitPrice ??
        utilityServicePrices[InvoiceChargeType.water]?.unitPrice;
    if (request.electricityMode != InvoiceElectricityBillingMode.byKwh &&
        (electricityUnitPrice == null || electricityUnitPrice <= 0)) {
      throw const FormatException(
        'Nhập đơn giá điện hợp lệ trước khi phát hành.',
      );
    }
    if (request.waterMode != InvoiceWaterBillingMode.byM3 &&
        (waterUnitPrice == null || waterUnitPrice <= 0)) {
      throw const FormatException(
        'Nhập đơn giá nước hợp lệ trước khi phát hành.',
      );
    }
    final electricityPeople =
        request.electricityPersonCount ?? contract.occupantCount ?? 1;
    final waterPeople = request.waterPersonCount ?? contract.occupantCount ?? 1;
    for (final entry in [
      (
        request.electricityMode == InvoiceElectricityBillingMode.byPerson,
        electricityPeople,
        'điện',
      ),
      (
        request.waterMode == InvoiceWaterBillingMode.byPerson,
        waterPeople,
        'nước',
      ),
    ]) {
      if (!entry.$1) continue;
      if (entry.$2 < 1 || entry.$2 > 100) {
        throw FormatException(
          'Số người tính tiền ${entry.$3} phải từ 1 đến 100.',
        );
      }
      if (contract.occupantCount != null &&
          entry.$2 != contract.occupantCount) {
        throw FormatException(
          'Số người tính tiền ${entry.$3} phải khớp với hợp đồng hiện tại.',
        );
      }
    }

    final charges = <InvoiceChargeRecord>[
      InvoiceChargeRecord(
        type: InvoiceChargeType.rent,
        description: _rentDescription(rentCalculation),
        quantity: 1,
        unitPrice: rentCalculation.amount,
        amount: _calculator.lineAmount(
          quantity: 1,
          unitPrice: rentCalculation.amount,
        ),
      ),
      for (final utility in meterCharges)
        InvoiceChargeRecord(
          type: utility.type,
          description:
              '${utility.type == InvoiceChargeType.electricity ? 'Tiền điện' : 'Tiền nước'} (${utility.quantity} ${utility.unit})',
          quantity: utility.quantity,
          unitPrice: utility.unitPrice,
          amount: utility.amount,
          utilityReadingId: utility.readingId,
        ),
      if (request.electricityMode != InvoiceElectricityBillingMode.byKwh)
        InvoiceChargeRecord(
          type: InvoiceChargeType.electricity,
          description:
              request.electricityMode == InvoiceElectricityBillingMode.byPerson
              ? 'Tiền điện ($electricityPeople người)'
              : 'Tiền điện cố định theo phòng',
          quantity:
              request.electricityMode == InvoiceElectricityBillingMode.byPerson
              ? electricityPeople
              : 1,
          unitPrice: electricityUnitPrice!,
          amount: _calculator.lineAmount(
            quantity:
                request.electricityMode ==
                    InvoiceElectricityBillingMode.byPerson
                ? electricityPeople
                : 1,
            unitPrice: electricityUnitPrice,
          ),
        ),
      if (request.waterMode != InvoiceWaterBillingMode.byM3)
        InvoiceChargeRecord(
          type: InvoiceChargeType.water,
          description: request.waterMode == InvoiceWaterBillingMode.byPerson
              ? 'Tiền nước ($waterPeople người)'
              : 'Tiền nước cố định theo phòng',
          quantity: request.waterMode == InvoiceWaterBillingMode.byPerson
              ? waterPeople
              : 1,
          unitPrice: waterUnitPrice!,
          amount: _calculator.lineAmount(
            quantity: request.waterMode == InvoiceWaterBillingMode.byPerson
                ? waterPeople
                : 1,
            unitPrice: waterUnitPrice,
          ),
        ),
    ];
    final serviceMap = {for (final item in catalog.services) item.id: item};
    final servicePrices =
        catalog.servicePricesByRoomId[request.roomId] ??
        const <String, InvoiceServicePrice>{};
    final selectedIds = request.serviceQuantities.keys.toSet();
    if (catalog.utilityServicePricesByRoomId[request.roomId]?.values.any(
          (price) => selectedIds.contains(price.serviceId),
        ) ??
        false) {
      throw const FormatException(
        'Dịch vụ điện nước theo cấu hình phòng không được tính trùng ở mục dịch vụ.',
      );
    }
    for (final serviceId in selectedIds) {
      final service = serviceMap[serviceId];
      final price = servicePrices[serviceId];
      final quantity = request.serviceQuantities[serviceId]!;
      if (service == null || price == null) {
        throw StateError('Dịch vụ đã chọn không áp dụng trong kỳ này.');
      }
      if (service.billingType == ServiceBillingType.fixedPerRoom &&
          quantity != 1) {
        throw const FormatException('Số lượng dịch vụ cố định phải bằng một.');
      }
      final amount = _calculator.lineAmount(
        quantity: quantity,
        unitPrice: price.unitPrice,
      );
      charges.add(
        InvoiceChargeRecord(
          type: InvoiceChargeType.service,
          description: service.billingType == ServiceBillingType.fixedPerRoom
              ? service.name
              : '${service.name} ($quantity ${service.unit})',
          quantity: quantity,
          unitPrice: price.unitPrice,
          amount: amount,
          serviceId: serviceId,
        ),
      );
    }
    final manualIds = <String>{};
    for (final adjustment in request.manualCharges) {
      final name = adjustment.name.trim();
      if (adjustment.id.isEmpty ||
          !manualIds.add(adjustment.id) ||
          name.isEmpty ||
          name.length > 80 ||
          adjustment.amountVnd <= 0 ||
          adjustment.amountVnd > 1000000000) {
        throw const FormatException('Khoản thu/giảm giá không hợp lệ.');
      }
      charges.add(
        InvoiceChargeRecord(
          type: InvoiceChargeType.other,
          description: name,
          quantity: 1,
          unitPrice: adjustment.amountVnd,
          amount: adjustment.amountVnd,
          manualChargeKind: adjustment.kind == InvoiceManualChargeKind.discount
              ? 'DISCOUNT'
              : 'SURCHARGE',
        ),
      );
    }
    var discounts = charges
        .where((line) => line.manualChargeKind == 'DISCOUNT')
        .fold<int>(0, (totalAmount, line) => totalAmount + line.amount);
    var positiveAmount = charges
        .where((line) => line.manualChargeKind != 'DISCOUNT')
        .fold<int>(0, (totalAmount, line) => totalAmount + line.amount);
    var total = positiveAmount - discounts;
    final invoiceBaseId = finalSettlement
        ? _finalSettlementInvoiceId(request.roomId, contract.id)
        : _invoiceId(request.roomId, period, contract.id);
    final invoices = _firestore.collection('Invoices');
    // Read legacy random-ID invoices too; the deterministic document below is
    // the serialization point for all clients on this Rules proposal.
    var existingQuery = invoices
        .where('property_id', isEqualTo: request.propertyId)
        .where('room_id', isEqualTo: request.roomId)
        .where('billing_period', isEqualTo: request.billingPeriod);
    if (_isManager) {
      // A Manager can read issued invoices only and only after scoping them to
      // the assigned Owner. The API transaction remains authoritative for
      // duplicate prevention; this query only detects legacy issued records.
      existingQuery = existingQuery
          .where('owner_id', isEqualTo: ownerId)
          .where(
            'invoice_status',
            whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'],
          );
    }
    final existing = await existingQuery.get(_server);
    _checkSession(actorUid);
    // Room and period alone are not the uniqueness scope when a room changes
    // tenants during a month. A paid invoice for the previous contract must
    // stay immutable without suppressing the replacement contract's invoice.
    // A legacy record with no contract ID remains ambiguous and blocks safely.
    final currentContractInvoices = existing.docs
        .where((invoice) {
          final data = invoice.data();
          if (data['invoice_status'] == 'CANCELLED') return false;
          final billedContractId = data['contract_id'];
          return billedContractId is! String ||
              billedContractId.isEmpty ||
              billedContractId == contract.id;
        })
        .toList(growable: false);
    final priorContractInvoiceIds = existing.docs
        .where((invoice) => invoice.data()['contract_id'] == contract.id)
        .map((invoice) => invoice.id)
        .toSet();
    var invoiceId = invoiceBaseId;
    var revision = 1;
    while (priorContractInvoiceIds.contains(invoiceId)) {
      invoiceId = '${invoiceBaseId}_r${revision++}';
    }
    String? finalSettlementPriorInvoiceId;
    if (!finalSettlement && currentContractInvoices.isNotEmpty) {
      throw StateError('Phòng đã có hóa đơn trong kỳ này.');
    }
    if (finalSettlement) {
      if (currentContractInvoices.isNotEmpty) {
        final requestedSourceId = request.finalSettlementSourceInvoiceId;
        final matchingSource = currentContractInvoices
            .where((invoice) => invoice.id == requestedSourceId)
            .toList(growable: false);
        if (matchingSource.length != 1) {
          throw const FormatException(
            'Không thể xác minh hóa đơn định kỳ nguồn của kỳ tất toán.',
          );
        }
        final priorInvoice = matchingSource.single;
        final prior = priorInvoice.data();
        if (prior['contract_id'] != contract.id ||
            prior['owner_id'] != ownerId ||
            prior['property_id'] != request.propertyId ||
            prior['tenant_id'] != detail.tenant!.id ||
            prior['billing_period'] != request.billingPeriod ||
            !const {
              'UNPAID',
              'PARTIALLY_PAID',
              'PAID',
              'OVERDUE',
            }.contains(prior['invoice_status']) ||
            prior['invoice_type'] == 'FINAL_SETTLEMENT' ||
            prior['final_settlement_contract_id'] != null) {
          throw const FormatException(
            'Không thể xác minh hóa đơn trước đó trong kỳ tất toán.',
          );
        }
        finalSettlementPriorInvoiceId = priorInvoice.id;
      }
      if (currentContractInvoices.isNotEmpty &&
          (finalSettlementPriorInvoiceId == null ||
              request.finalSettlementSourceInvoiceId !=
                  finalSettlementPriorInvoiceId)) {
        throw const FormatException(
          'Không thể xác minh hóa đơn định kỳ nguồn của kỳ tất toán.',
        );
      }
      if (finalSettlementPriorInvoiceId != null) {
        if (!request.finalSettlementNoDuplicateConfirmed) {
          throw const FormatException(
            'Xác nhận đã kiểm tra và không tính trùng khoản trên hóa đơn nguồn.',
          );
        }
        // A supplementary settlement is manual-only. Recurring rent, meter
        // readings, and catalog services remain visible on the source invoice
        // and are never copied into this invoice.
        charges.removeWhere((line) => line.manualChargeKind == null);
        discounts = charges
            .where((line) => line.manualChargeKind == 'DISCOUNT')
            .fold<int>(0, (totalAmount, line) => totalAmount + line.amount);
        positiveAmount = charges
            .where((line) => line.manualChargeKind != 'DISCOUNT')
            .fold<int>(0, (totalAmount, line) => totalAmount + line.amount);
        total = positiveAmount - discounts;
      }
    }
    if (discounts > positiveAmount) {
      throw const FormatException('Tổng giảm giá không được vượt quá hóa đơn.');
    }
    if (finalSettlement && total <= 0) {
      throw const FormatException(
        'Hóa đơn tất toán phải có khoản cần thu lớn hơn 0đ.',
      );
    }
    if (charges.length > 7) {
      throw const FormatException(
        'Hóa đơn hỗ trợ tối đa 7 khoản để Security Rules kiểm chứng từng khoản.',
      );
    }

    String detailIdFor(InvoiceChargeRecord charge) {
      if (charge.type == InvoiceChargeType.rent) return '${invoiceId}_0';
      if (charge.type == InvoiceChargeType.electricity) {
        return '${invoiceId}_ELECTRICITY';
      }
      if (charge.type == InvoiceChargeType.water) {
        return '${invoiceId}_WATER';
      }
      if (charge.type == InvoiceChargeType.service &&
          charge.serviceId != null) {
        for (final entry in utilityServicePrices.entries) {
          if (entry.value.serviceId == charge.serviceId) {
            return '${invoiceId}_${entry.key == InvoiceChargeType.electricity ? 'ELECTRICITY' : 'WATER'}';
          }
        }
        return '${invoiceId}_SERVICE_${charge.serviceId}';
      }
      if (charge.type == InvoiceChargeType.other &&
          charge.manualChargeKind != null) {
        final manualIndex = charges
            .where(
              (line) =>
                  line.type == InvoiceChargeType.other &&
                  line.manualChargeKind != null,
            )
            .toList(growable: false)
            .indexOf(charge);
        if (manualIndex < 0) {
          throw const FormatException('Khoản thu/giảm giá không hợp lệ.');
        }
        return '${invoiceId}_ADJUSTMENT_$manualIndex';
      }
      throw const FormatException(
        'Loại phí khác chưa được hỗ trợ trong lập hóa đơn.',
      );
    }

    final invoiceRef = invoices.doc(invoiceId);
    final ownerMapping = await _firestore
        .collection('AuthUidMappings')
        .doc(ownerId)
        .get(_server);
    _checkSession(actorUid);
    final ownerUserDocumentId = ownerMapping.data()?['user_document_id'];
    if (ownerUserDocumentId is! String ||
        ownerUserDocumentId.isEmpty ||
        ownerUserDocumentId.contains('/')) {
      throw StateError('Không thể xác minh tài khoản Owner hiện tại.');
    }
    final lineIds = [for (final charge in charges) detailIdFor(charge)];
    final lineItems = <Map<String, dynamic>>[];
    for (var index = 0; index < charges.length; index++) {
      final charge = charges[index];
      final utility = charge.utilityReadingId == null
          ? null
          : (catalog.utilityChargesByRoomId[request.roomId] ??
                    const <InvoiceUtilityCharge>[])
                .firstWhere(
                  (item) => item.readingId == charge.utilityReadingId,
                );
      final servicePrice = charge.serviceId == null
          ? null
          : servicePrices[charge.serviceId];
      final utilityType = charge.type == InvoiceChargeType.electricity
          ? 'ELECTRICITY'
          : charge.type == InvoiceChargeType.water
          ? 'WATER'
          : charge.serviceId != null
          ? utilityServicePrices.entries
                .where((entry) => entry.value.serviceId == charge.serviceId)
                .firstOrNull
                ?.key
                .name
                .toUpperCase()
          : null;
      final utilityMode = utilityType == 'ELECTRICITY'
          ? request.electricityMode.firestoreValue
          : utilityType == 'WATER'
          ? request.waterMode.firestoreValue
          : null;
      final utilityPeople =
          utilityType == 'ELECTRICITY' &&
              request.electricityMode == InvoiceElectricityBillingMode.byPerson
          ? electricityPeople
          : utilityType == 'WATER' &&
                request.waterMode == InvoiceWaterBillingMode.byPerson
          ? waterPeople
          : null;
      lineItems.add({
        'invoice_detail_id': lineIds[index],
        'fee_type': _feeType(charge.type),
        'description': charge.description,
        'quantity': charge.quantity,
        'unit_price': charge.unitPrice,
        'amount': charge.manualChargeKind == 'DISCOUNT'
            ? -charge.amount
            : charge.amount,
        if (charge.manualChargeKind == null) ...{
          'service_id': charge.serviceId,
          'applied_service_id': servicePrice?.appliedServiceId,
          'utility_reading_id': charge.utilityReadingId,
          'utility_rate_id': utility?.rateId,
          'previous_reading': utility?.previousReading,
          'current_reading': utility?.currentReading,
          'unit':
              utility?.unit ??
              (utilityType == 'ELECTRICITY' &&
                          request.electricityMode ==
                              InvoiceElectricityBillingMode.byPerson ||
                      utilityType == 'WATER' &&
                          request.waterMode == InvoiceWaterBillingMode.byPerson
                  ? 'người'
                  : charge.serviceId == null
                  ? 'tháng'
                  : serviceMap[charge.serviceId]!.unit),
          'utility_billing_mode': utilityMode,
          'utility_type': utilityType,
          'person_count': utilityPeople,
          'utility_price_source':
              utilityType != null && utility == null && charge.serviceId == null
              ? 'OWNER_INVOICE_INPUT'
              : null,
        },
        if (charge.manualChargeKind != null) ...{
          'charge_kind': charge.manualChargeKind,
        },
        if (charge.type == InvoiceChargeType.rent) ...{
          'monthly_rent_snapshot': rentCalculation.monthlyRent,
          'rent_calculation_method': rentCalculation.method.firestoreValue,
          'rent_days': rentCalculation.daysCharged,
          'rent_period_days': rentCalculation.daysInPeriod,
          'rent_start_date': Timestamp.fromDate(rentCalculation.activeStart),
          'rent_end_date': Timestamp.fromDate(rentCalculation.activeEnd),
        },
      });
    }
    try {
      final billingSummaryRef = _firestore
          .collection('ContractBillingSummaries')
          .doc(contract.id);
      final draftData = <String, dynamic>{
        'invoice_id': invoiceId,
        'invoice_type': finalSettlement ? 'FINAL_SETTLEMENT' : 'REGULAR',
        'room_id': request.roomId,
        'contract_id': contract.id,
        'tenant_id': detail.tenant!.id,
        'tenant_user_id': detail.tenant!.userDocumentId,
        'owner_id': ownerId,
        'property_id': detail.property.id,
        'property_name': detail.property.name,
        'room_code': detail.room.code,
        'tenant_name': detail.tenant!.fullName,
        'monthly_rent_snapshot': contract.monthlyRentVnd!,
        'final_settlement_contract_id': request.finalSettlementContractId,
        'final_settlement_tenant_id': request.finalSettlementTenantId,
        'final_settlement_prior_invoice_id': finalSettlementPriorInvoiceId,
        'final_settlement_move_out_date':
            request.finalSettlementMoveOutDate == null
            ? null
            : Timestamp.fromDate(
                DateTime.utc(
                  request.finalSettlementMoveOutDate!.year,
                  request.finalSettlementMoveOutDate!.month,
                  request.finalSettlementMoveOutDate!.day,
                ),
              ),
        'rent_calculation_method': rentCalculation.method.firestoreValue,
        'rent_days': rentCalculation.daysCharged,
        'rent_period_days': rentCalculation.daysInPeriod,
        'rent_start_date': Timestamp.fromDate(rentCalculation.activeStart),
        'rent_end_date': Timestamp.fromDate(rentCalculation.activeEnd),
        'electricity_billing_mode': request.electricityMode.firestoreValue,
        'water_billing_mode': request.waterMode.firestoreValue,
        'electricity_person_count':
            request.electricityMode == InvoiceElectricityBillingMode.byPerson
            ? electricityPeople
            : null,
        'water_person_count':
            request.waterMode == InvoiceWaterBillingMode.byPerson
            ? waterPeople
            : null,
        'billing_period': request.billingPeriod,
        'period_start': Timestamp.fromDate(period),
        'period_end': Timestamp.fromDate(end),
        // The draft amount is only a proposal. The issue transition verifies
        // it against immutable InvoiceDetails and the Rules-checked total.
        'total_amount': total,
        'detail_count': lineItems.length,
        'detail_ids': lineIds,
        'planned_detail_amounts': [
          for (final item in lineItems) item['amount'] as int,
        ],
        'staged_detail_count': 0,
        'staged_total_amount': 0,
        'created_by': actorUid,
        'created_at': FieldValue.serverTimestamp(),
        'issued_at': null,
        'due_date': Timestamp.fromDate(request.dueDate),
        'invoice_status': 'DRAFT',
        'updated_at': FieldValue.serverTimestamp(),
        'cancellation_reason': null,
        'confirmed_by': null,
      };

      if (FirebaseEnvironment.useHybridBillingApi) {
        final api = _billingApi;
        if (api == null) {
          throw StateError(
            'Hybrid Backend chưa được cấu hình; hóa đơn chưa được phát hành.',
          );
        }
        await api.issueInvoice(
          invoiceId: invoiceId,
          invoice: draftData,
          details: lineItems,
        );
        _checkSession(actorUid);
        return InvoiceRecord(
          id: invoiceId,
          roomId: request.roomId,
          contractId: contract.id,
          amountVnd: total,
          billingPeriod: request.billingPeriod,
          dueDate: request.dueDate,
          status: InvoiceStatus.unpaid,
          charges: charges,
          invoiceType: finalSettlement
              ? InvoiceDocumentType.finalSettlement
              : InvoiceDocumentType.regular,
        );
      }

      // The legacy Client SDK path remains for configurations where summary
      // mode is intentionally disabled. Production defaults to the Hybrid API
      // and summary-backed transaction; Hybrid Rules deny this path if a
      // caller overrides the Production defaults incorrectly.
      if (!FirebaseEnvironment.useContractBillingSummaries) {
        final legacyInvoiceData =
            <String, dynamic>{
                ...draftData,
                'invoice_status': 'UNPAID',
                'issued_at': FieldValue.serverTimestamp(),
                'line_items': lineItems,
              }
              ..remove('staged_detail_count')
              ..remove('staged_total_amount')
              ..remove('planned_detail_amounts');
        await _firestore.runTransaction((transaction) async {
          final contractSnapshot = await transaction.get(
            _firestore.collection('Contracts').doc(contract.id),
          );
          final existingInvoice = await transaction.get(invoiceRef);
          final detailRefs = lineIds
              .map((id) => _firestore.collection('InvoiceDetails').doc(id))
              .toList(growable: false);
          final existingDetails = <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final ref in detailRefs) {
            existingDetails.add(await transaction.get(ref));
          }
          final ownerNotificationRef = _firestore
              .collection('Notifications')
              .doc('${invoiceId}_OWNER');
          final tenantNotificationRef = _firestore
              .collection('Notifications')
              .doc('${invoiceId}_TENANT');
          final ownerNotification = await transaction.get(ownerNotificationRef);
          final tenantNotification = await transaction.get(
            tenantNotificationRef,
          );
          _checkSession(actorUid);
          final contractData = contractSnapshot.data();
          if (contractData == null ||
              contractData['owner_id'] != ownerId ||
              contractData['contract_status'] != 'ACTIVE' ||
              contractData['room_id'] != request.roomId) {
            throw StateError('Hợp đồng đã thay đổi hoặc không còn hiệu lực.');
          }
          if (existingInvoice.exists) {
            throw StateError('Phòng đã có hóa đơn trong kỳ này.');
          }
          if (existingDetails.any((snapshot) => snapshot.exists) ||
              ownerNotification.exists ||
              tenantNotification.exists) {
            throw StateError('Đã tồn tại dữ liệu của lần lập hóa đơn trước.');
          }
          transaction.set(invoiceRef, legacyInvoiceData);
          for (var index = 0; index < lineIds.length; index++) {
            transaction.set(detailRefs[index], <String, dynamic>{
              ...lineItems[index],
              'invoice_id': invoiceId,
              'contract_id': contract.id,
              'tenant_id': detail.tenant!.id,
              'tenant_user_id': detail.tenant!.userDocumentId,
              'owner_id': ownerId,
              'property_id': detail.property.id,
              'billing_period': request.billingPeriod,
            });
          }
          final recipients = <({String userId, String role})>[
            (userId: ownerUserDocumentId, role: 'OWNER'),
            if (detail.tenant!.userDocumentId case final String tenantUserId)
              (userId: tenantUserId, role: 'TENANT'),
          ];
          for (final recipient in recipients) {
            final isTenant = recipient.role == 'TENANT';
            transaction.set(
              _firestore
                  .collection('Notifications')
                  .doc('${invoiceId}_${recipient.role}'),
              {
                'notification_id': '${invoiceId}_${recipient.role}',
                'notification_type': 'INVOICE_ISSUED',
                'recipient_user_id': recipient.userId,
                'recipient_role': recipient.role,
                'owner_id': ownerId,
                'tenant_id': detail.tenant!.id,
                'invoice_id': invoiceId,
                'billing_period': request.billingPeriod,
                'title': isTenant ? 'Hóa đơn mới' : 'Hóa đơn đã phát hành',
                'body': isTenant
                    ? 'Hóa đơn kỳ ${request.billingPeriod} đã được phát hành.'
                    : 'Đã phát hành hóa đơn kỳ ${request.billingPeriod}.',
                'is_read': false,
                'read_at': null,
                'created_at': FieldValue.serverTimestamp(),
              },
            );
          }
        });
        return InvoiceRecord(
          id: invoiceId,
          roomId: request.roomId,
          contractId: contract.id,
          amountVnd: total,
          billingPeriod: request.billingPeriod,
          dueDate: request.dueDate,
          status: InvoiceStatus.unpaid,
          charges: charges,
          invoiceType: finalSettlement
              ? InvoiceDocumentType.finalSettlement
              : InvoiceDocumentType.regular,
        );
      }

      // Stage 1: reserve the deterministic room/period invoice ID. This draft
      // is not visible to Tenant. A retry by the same actor can resume it.
      try {
        await _firestore.runTransaction((transaction) async {
          final existingInvoice = await transaction.get(invoiceRef);
          // Contract identity and ACTIVE status were loaded server-side above
          // and are revalidated by Security Rules on the DRAFT create. Avoid a
          // redundant client Contract read in this transaction: the Contract
          // read Rules are intentionally comprehensive and combining their
          // expression budget with invoice creation can exceed Firestore's
          // per-request limit for a FINAL_SETTLEMENT draft.
          if (existingInvoice.exists) {
            final existing = existingInvoice.data();
            if (existing?['invoice_status'] != 'DRAFT' ||
                existing?['created_by'] != actorUid ||
                existing?['contract_id'] != contract.id) {
              throw StateError('Phòng đã có hóa đơn trong kỳ này.');
            }
          } else {
            transaction.set(invoiceRef, draftData);
          }
        });
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
        // A competing call may have reserved this deterministic ID after our
        // transaction read it as absent. Resume only an identical DRAFT owned
        // by this actor; all other permission failures remain errors.
        final raced = await invoiceRef.get(_server);
        _checkSession(actorUid);
        final existing = raced.data();
        final existingIds = existing?['detail_ids'];
        final existingAmounts = existing?['planned_detail_amounts'];
        final intendedAmounts = lineItems
            .map((line) => line['amount'])
            .toList(growable: false);
        final sameIds =
            existingIds is List &&
            existingIds.length == lineIds.length &&
            List.generate(
              lineIds.length,
              (index) => index,
            ).every((index) => existingIds[index] == lineIds[index]);
        final sameAmounts =
            existingAmounts is List &&
            existingAmounts.length == intendedAmounts.length &&
            List.generate(intendedAmounts.length, (index) => index).every(
              (index) => existingAmounts[index] == intendedAmounts[index],
            );
        if (!raced.exists ||
            existing?['invoice_status'] != 'DRAFT' ||
            existing?['created_by'] != actorUid ||
            existing?['contract_id'] != contract.id ||
            existing?['room_id'] != request.roomId ||
            existing?['owner_id'] != ownerId ||
            existing?['billing_period'] != request.billingPeriod ||
            existing?['invoice_type'] != draftData['invoice_type'] ||
            existing?['total_amount'] != total ||
            !sameIds ||
            !sameAmounts) {
          rethrow;
        }
      }

      // Stage 2: add each immutable charge and advance the draft accumulator
      // atomically. Do not read a not-yet-created InvoiceDetails document:
      // production rules intentionally deny reads of absent detail documents.
      // An atomic create + progress update makes retry safe without that read.
      for (var index = 0; index < lineItems.length; index++) {
        _checkSession(actorUid);
        final detailId = lineIds[index];
        final detailRef = _firestore.collection('InvoiceDetails').doc(detailId);
        final detailData = <String, dynamic>{
          ...lineItems[index],
          'line_index': index,
          'invoice_id': invoiceId,
          'contract_id': contract.id,
          'tenant_id': detail.tenant!.id,
          'tenant_user_id': detail.tenant!.userDocumentId,
          'owner_id': ownerId,
          'property_id': detail.property.id,
          'billing_period': request.billingPeriod,
        };
        try {
          await _firestore.runTransaction((transaction) async {
            final currentDraft = await transaction.get(invoiceRef);
            final draft = currentDraft.data();
            if (draft == null ||
                draft['invoice_status'] != 'DRAFT' ||
                draft['created_by'] != actorUid) {
              throw StateError('Bản nháp hóa đơn không còn hợp lệ.');
            }
            final stagedCount = draft['staged_detail_count'];
            final oldTotal = draft['staged_total_amount'];
            final amount = detailData['amount'];
            if (stagedCount is! int || oldTotal is! int || amount is! int) {
              throw StateError('Sổ khoản mục hóa đơn không hợp lệ.');
            }
            if (stagedCount > index) {
              // The detail and counter are written in one transaction; a
              // completed index therefore proves the detail was committed.
              return;
            }
            if (stagedCount != index) {
              throw StateError('Thứ tự khoản mục hóa đơn không nhất quán.');
            }
            transaction.set(detailRef, detailData);
            transaction.update(invoiceRef, {
              'staged_detail_count': stagedCount + 1,
              'staged_total_amount': oldTotal + amount,
              'updated_at': FieldValue.serverTimestamp(),
            });
          });
        } on FirebaseException catch (error) {
          if (error.code != 'permission-denied') rethrow;
          // A concurrent identical issuer may have atomically created this
          // line and advanced the draft. Resume only when its count, IDs,
          // amounts and accumulator prove this exact write already committed.
          final raced = await invoiceRef.get(_server);
          _checkSession(actorUid);
          final draft = raced.data();
          final ids = draft?['detail_ids'];
          final planned = draft?['planned_detail_amounts'];
          final stagedCount = draft?['staged_detail_count'];
          final stagedTotal = draft?['staged_total_amount'];
          final sameIds =
              ids is List &&
              ids.length == lineIds.length &&
              List.generate(
                lineIds.length,
                (i) => i,
              ).every((i) => ids[i] == lineIds[i]);
          final amounts = lineItems.map((line) => line['amount']).toList();
          final sameAmounts =
              planned is List &&
              planned.length == amounts.length &&
              List.generate(
                amounts.length,
                (i) => i,
              ).every((i) => planned[i] == amounts[i]);
          final expectedStagedTotal =
              stagedCount is int &&
                  stagedCount > index &&
                  stagedCount <= amounts.length
              ? amounts
                    .take(stagedCount)
                    .fold<int>(
                      0,
                      (totalSoFar, value) => totalSoFar + (value as int),
                    )
              : null;
          if (!raced.exists ||
              draft?['invoice_status'] != 'DRAFT' ||
              draft?['created_by'] != actorUid ||
              draft?['contract_id'] != contract.id ||
              draft?['room_id'] != request.roomId ||
              draft?['billing_period'] != request.billingPeriod ||
              draft?['invoice_type'] != draftData['invoice_type'] ||
              draft?['total_amount'] != total ||
              !sameIds ||
              !sameAmounts ||
              stagedTotal != expectedStagedTotal) {
            rethrow;
          }
        }
      }

      // Stage 3: issue atomically with the summary and recipient notifications.
      await _firestore.runTransaction((transaction) async {
        final currentDraft = await transaction.get(invoiceRef);
        final billingSummarySnapshot =
            FirebaseEnvironment.useContractBillingSummaries
            ? await transaction.get(billingSummaryRef)
            : null;
        final ownerNotificationRef = _firestore
            .collection('Notifications')
            .doc('${invoiceId}_OWNER');
        final tenantNotificationRef = _firestore
            .collection('Notifications')
            .doc('${invoiceId}_TENANT');
        final ownerNotification = await transaction.get(ownerNotificationRef);
        final tenantNotification = await transaction.get(tenantNotificationRef);
        _checkSession(actorUid);
        final draft = currentDraft.data();
        if (draft == null ||
            draft['invoice_status'] != 'DRAFT' ||
            draft['created_by'] != actorUid ||
            draft['contract_id'] != contract.id) {
          throw StateError('Bản nháp hóa đơn đã thay đổi.');
        }
        final stagedCount = draft['staged_detail_count'];
        final stagedTotal = draft['staged_total_amount'];
        if (stagedTotal != draft['total_amount'] ||
            stagedCount != lineIds.length) {
          throw StateError(
            'Dữ liệu khoản mục đã thay đổi. Vui lòng tạo lại hóa đơn.',
          );
        }
        final billingSummary = billingSummarySnapshot?.data();
        if (FirebaseEnvironment.useContractBillingSummaries &&
            (billingSummary == null ||
                billingSummary['initialized'] != true ||
                billingSummary['owner_id'] != ownerId ||
                billingSummary['contract_id'] != contract.id ||
                billingSummary['schema_version'] != 2 ||
                billingSummary['unpaid_invoice_count'] is! int)) {
          throw StateError(
            'Sổ tổng hợp hóa đơn chưa được đối soát. Vui lòng liên hệ chủ nhà.',
          );
        }
        if (ownerNotification.exists || tenantNotification.exists) {
          throw StateError('Phòng đã có hóa đơn trong kỳ này.');
        }
        transaction.update(invoiceRef, {
          'invoice_status': 'UNPAID',
          'issued_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
        if (FirebaseEnvironment.useContractBillingSummaries) {
          transaction.update(billingSummaryRef, {
            'unpaid_invoice_count':
                (billingSummary!['unpaid_invoice_count'] as int) + 1,
            'updated_at': FieldValue.serverTimestamp(),
            'last_operation_type': 'INVOICE_ISSUED',
            'last_operation_id': invoiceId,
            'last_invoice_id': invoiceId,
          });
        }
        final recipients = <({String userId, String role})>[
          (userId: ownerUserDocumentId, role: 'OWNER'),
          if (detail.tenant!.userDocumentId case final String tenantUserId)
            (userId: tenantUserId, role: 'TENANT'),
        ];
        for (final recipient in recipients) {
          final isTenant = recipient.role == 'TENANT';
          transaction.set(
            _firestore
                .collection('Notifications')
                .doc('${invoiceId}_${recipient.role}'),
            {
              'notification_id': '${invoiceId}_${recipient.role}',
              'notification_type': 'INVOICE_ISSUED',
              'recipient_user_id': recipient.userId,
              'recipient_role': recipient.role,
              'owner_id': ownerId,
              'tenant_id': detail.tenant!.id,
              'invoice_id': invoiceId,
              'billing_period': request.billingPeriod,
              'title': isTenant ? 'Hóa đơn mới' : 'Hóa đơn đã phát hành',
              'body': isTenant
                  ? 'Hóa đơn kỳ ${request.billingPeriod} đã được phát hành.'
                  : 'Đã phát hành hóa đơn kỳ ${request.billingPeriod}.',
              'is_read': false,
              'read_at': null,
              'created_at': FieldValue.serverTimestamp(),
            },
          );
        }
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        _checkSession(actorUid);
        final racedInvoice = await invoiceRef.get(_server);
        _checkSession(actorUid);
        final racedData = racedInvoice.data();
        if (racedData?['room_id'] == request.roomId &&
            racedData?['billing_period'] == request.billingPeriod &&
            racedData?['created_by'] == actorUid &&
            racedData?['invoice_status'] != 'DRAFT') {
          throw StateError('Phòng đã có hóa đơn trong kỳ này.');
        }
      }
      rethrow;
    }
    _checkSession(actorUid);
    return InvoiceRecord(
      id: invoiceId,
      roomId: request.roomId,
      contractId: contract.id,
      amountVnd: total,
      billingPeriod: request.billingPeriod,
      dueDate: request.dueDate,
      status: InvoiceStatus.unpaid,
      charges: charges,
      invoiceType: finalSettlement
          ? InvoiceDocumentType.finalSettlement
          : InvoiceDocumentType.regular,
    );
  }

  @override
  Future<OwnerBillDirectory> getDirectory() async {
    final uid = _uid();
    final inventory = await _rooms.getInventory();
    _checkSession(uid);
    final invoices = <OwnerInvoice>[];
    final retainedReceipts = <OwnerInvoiceRetainedReceipt>[];
    for (final room in inventory.rooms) {
      final snapshots = await _firestore
          .collection('Invoices')
          .where('room_id', isEqualTo: room.id)
          .get(_server);
      _checkSession(uid);
      for (final snapshot in snapshots.docs) {
        final raw = snapshot.data();
        if (raw['invoice_status'] == 'CANCELLED') {
          final paidAmount = raw['paid_amount'];
          final periodStart = _date(raw['period_start']);
          if (raw['owner_id'] == uid &&
              raw['property_id'] == room.propertyId &&
              raw['room_id'] == room.id &&
              raw['active'] == false &&
              raw['deletion_id'] is String &&
              paidAmount is int &&
              paidAmount > 0 &&
              periodStart != null) {
            retainedReceipts.add(
              OwnerInvoiceRetainedReceipt(
                invoiceId: snapshot.id,
                propertyId: room.propertyId,
                periodStart: periodStart,
                amount: paidAmount,
              ),
            );
          }
          continue;
        }
        final invoice = await _buildInvoice(
          snapshot.id,
          raw,
          room,
          inventory,
          uid,
        );
        if (invoice != null) invoices.add(invoice);
      }
    }
    invoices.sort((a, b) => b.periodStart.compareTo(a.periodStart));
    return OwnerBillDirectory(
      invoices: List.unmodifiable(invoices),
      retainedReceipts: List.unmodifiable(retainedReceipts),
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  /// Read-only Manager invoice view. Queries are partitioned by the assigned
  /// property so Rules can validate the property permission for every result.
  /// Payment transaction history and Tenant profiles are intentionally not
  /// read through this path.
  Future<OwnerBillDirectory> getManagerDirectory({
    required String ownerId,
    required RoomInventory inventory,
  }) async {
    final actorUid = _uid();
    final byProperty = await Future.wait(
      inventory.properties.map(
        (property) => _firestore
            .collection('Invoices')
            .where('property_id', isEqualTo: property.id)
            .get(_server),
      ),
    );
    _checkSession(actorUid);
    final rooms = {for (final room in inventory.rooms) room.id: room};
    final invoices = <OwnerInvoice>[];
    for (var index = 0; index < byProperty.length; index++) {
      final property = inventory.properties[index];
      if (property.ownerId != ownerId) {
        throw const OwnerBillException(
          'Nhà trọ được phân công không khớp Owner của hóa đơn.',
        );
      }
      for (final document in byProperty[index].docs) {
        final data = document.data();
        final roomId = data['room_id'];
        if (data['owner_id'] != ownerId ||
            data['property_id'] != property.id ||
            roomId is! String ||
            rooms[roomId]?.propertyId != property.id) {
          throw const FormatException(
            'Hóa đơn nằm ngoài phạm vi nhà trọ được giao.',
          );
        }
        final invoice = await _buildInvoice(
          document.id,
          data,
          rooms[roomId]!,
          inventory,
          ownerId,
          sessionUid: actorUid,
          loadTenantProfile: false,
          loadPaymentTransactions: false,
        );
        if (invoice != null) invoices.add(invoice);
      }
    }
    _checkSession(actorUid);
    invoices.sort((a, b) => b.periodStart.compareTo(a.periodStart));
    return OwnerBillDirectory(
      invoices: List.unmodifiable(invoices),
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  Future<OwnerInvoice?> getManagerInvoice({
    required String invoiceId,
    required String ownerId,
    required RoomInventory inventory,
  }) async {
    if (invoiceId.isEmpty || invoiceId.contains('/')) {
      throw const FormatException('Mã hóa đơn không hợp lệ.');
    }
    final actorUid = _uid();
    final snapshot = await _firestore
        .collection('Invoices')
        .doc(invoiceId)
        .get(_server);
    _checkSession(actorUid);
    final data = snapshot.data();
    if (data == null) return null;
    final roomId = data['room_id'];
    if (data['owner_id'] != ownerId || roomId is! String) {
      return null;
    }
    final room = inventory.rooms.where(
      (candidate) =>
          candidate.id == roomId &&
          inventory.properties.any(
            (property) =>
                property.id == candidate.propertyId &&
                property.ownerId == ownerId &&
                property.id == data['property_id'],
          ),
    );
    if (room.length != 1) return null;
    return _buildInvoice(
      invoiceId,
      data,
      room.single,
      inventory,
      ownerId,
      sessionUid: actorUid,
      loadTenantProfile: false,
      loadPaymentTransactions: false,
    );
  }

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async {
    final uid = _uid();
    final snapshot = await _firestore
        .collection('Invoices')
        .doc(invoiceId)
        .get(_server);
    _checkSession(uid);
    final data = snapshot.data();
    if (data == null) return null;
    final inventory = await _rooms.getInventory();
    _checkSession(uid);
    final roomId = data['room_id'];
    if (roomId is! String) {
      throw const FormatException('Hóa đơn thiếu mã phòng.');
    }
    final rooms = inventory.rooms.where((item) => item.id == roomId);
    if (rooms.length != 1) return null;
    return _buildInvoice(invoiceId, data, rooms.single, inventory, uid);
  }

  @override
  Stream<OwnerInvoice?> watchInvoice(String invoiceId) {
    if (invoiceId.isEmpty || invoiceId.contains('/')) {
      return Stream<OwnerInvoice?>.error(
        const FormatException('Mã hóa đơn không hợp lệ.'),
      );
    }
    return _firestore
        .collection('Invoices')
        .doc(invoiceId)
        .snapshots()
        .asyncMap((snapshot) async {
          if (!snapshot.exists) return null;
          // Re-read the complete authorized invoice view (normalized details,
          // current payments and contract snapshot) whenever its root changes.
          return getInvoice(invoiceId);
        });
  }

  @override
  Future<void> deleteInvoice(String invoiceId, {required String reason}) async {
    if (_isManager) {
      throw const OwnerBillException('Manager không được xóa hóa đơn.');
    }
    final uid = _uid();
    if (invoiceId.isEmpty || invoiceId.contains('/')) {
      throw const OwnerBillException('Mã hóa đơn không hợp lệ.');
    }
    if (!FirebaseEnvironment.useHybridBillingApi) {
      throw const OwnerBillException(
        'Xóa hoặc hủy hóa đơn cần được xử lý qua Hybrid Backend; chưa có thay đổi nào được ghi.',
      );
    }
    final api = _billingApi;
    if (api == null) {
      throw const OwnerBillException(
        'Hybrid Backend chưa được cấu hình; không thể xóa hóa đơn an toàn.',
      );
    }
    await api.deleteInvoice(invoiceId, reason: reason);
    _checkSession(uid);
  }

  Future<OwnerInvoice?> _buildInvoice(
    String id,
    Map<String, dynamic> data,
    RoomRecord room,
    RoomInventory inventory,
    String uid, {
    String? sessionUid,
    bool loadTenantProfile = true,
    bool loadPaymentTransactions = true,
  }) async {
    if (data['room_id'] != room.id || data['invoice_status'] == 'CANCELLED') {
      return null;
    }
    final propertyMatches = inventory.properties.where(
      (item) => item.id == room.propertyId && item.ownerId == uid,
    );
    if (propertyMatches.length != 1) return null;
    final embeddedLines = data['line_items'];
    final details = embeddedLines is List && embeddedLines.isNotEmpty
        ? null
        : await _firestore
              .collection('InvoiceDetails')
              .where('invoice_id', isEqualTo: id)
              .get(_server);
    _checkSession(sessionUid ?? uid);
    final tenantId =
        data['tenant_id'] ??
        (details?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
            .map((doc) => doc.data()['tenant_id'])
            .whereType<String>()
            .firstOrNull;
    var tenantName = data['tenant_name'] is String
        ? data['tenant_name'] as String
        : 'Chưa có người thuê';
    if (loadTenantProfile && tenantId is String && tenantId.isNotEmpty) {
      final tenant = await _firestore
          .collection('Tenants')
          .doc(tenantId)
          .get(_server);
      _checkSession(sessionUid ?? uid);
      if (tenant.data()?['owner_id'] == uid &&
          tenant.data()?['full_name'] is String) {
        if (data['tenant_name'] is! String) {
          tenantName = tenant.data()!['full_name'] as String;
        }
      }
    }
    final contractId =
        data['contract_id'] ??
        (details?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
            .map((doc) => doc.data()['contract_id'])
            .whereType<String>()
            .firstOrNull ??
        '';
    final lineItems = <OwnerInvoiceLine>[];
    final snapshots = embeddedLines is List && embeddedLines.isNotEmpty
        ? embeddedLines.whereType<Map>().map(
            (item) => Map<String, dynamic>.from(item),
          )
        : (details?.docs ??
                  const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
              .map((doc) => doc.data());
    for (final item in snapshots) {
      if (item['quantity'] is! int ||
          item['unit_price'] is! int ||
          item['amount'] is! int) {
        throw const FormatException('Chi tiết hóa đơn không hợp lệ.');
      }
      lineItems.add(
        OwnerInvoiceLine(
          feeType: _ownerFeeType(item['fee_type']),
          description: item['description'] is String
              ? item['description'] as String
              : _feeLabel(item['fee_type']),
          quantity: item['quantity'] as int,
          unitPrice: item['unit_price'] as int,
          amount: item['amount'] as int,
          serviceId: item['service_id'] as String?,
          utilityReadingId: item['utility_reading_id'] as String?,
          previousReading: item['previous_reading'] as int?,
          currentReading: item['current_reading'] as int?,
          unit: item['unit'] as String?,
          detail: item['fee_type'] == 'RENT' ? _storedRentDetail(item) : null,
          chargeKind: item['charge_kind'] as String?,
        ),
      );
    }
    final paymentsSnapshot = loadPaymentTransactions
        ? await _firestore
              .collection('PaymentTransactions')
              .where('invoice_id', isEqualTo: id)
              .get(_server)
        : null;
    _checkSession(sessionUid ?? uid);
    final payments = <OwnerInvoicePayment>[];
    for (final payment
        in paymentsSnapshot?.docs ??
            const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
      final item = payment.data();
      if (item['transaction_status'] != 'SUCCESS' || item['amount'] is! int) {
        continue;
      }
      final paidAt =
          _date(item['paid_at']) ??
          _date(item['confirmed_at']) ??
          _date(item['created_at']);
      if (paidAt == null) continue;
      payments.add(
        OwnerInvoicePayment(
          amount: item['amount'] as int,
          method: item['payment_method'] is String
              ? item['payment_method'] as String
              : '—',
          paidAt: paidAt,
          confirmedBy: item['confirmed_by'] == uid
              ? 'Chủ nhà'
              : 'Người được ủy quyền',
          note: item['note'] is String ? item['note'] as String : '',
        ),
      );
    }
    final periodStart =
        _date(data['period_start']) ??
        _parseStoredPeriod(data['billing_period']);
    final periodEnd = _date(data['period_end']) ?? _periodEnd(periodStart);
    final dueDate = _date(data['due_date']);
    final created = _date(data['issued_at']) ?? _date(data['created_at']);
    if (dueDate == null || created == null || data['total_amount'] is! int) {
      throw const FormatException('Thông tin hóa đơn không hợp lệ.');
    }
    final paidAmountFromTransactions = payments.fold<int>(
      0,
      (amountTotal, payment) => amountTotal + payment.amount,
    );
    final totalAmount = data['total_amount'] as int;
    final paidAmount = data['paid_amount'] is int
        ? (data['paid_amount'] as int).clamp(0, totalAmount)
        : paidAmountFromTransactions.clamp(0, totalAmount);
    final paid = data['invoice_status'] == 'PAID' || paidAmount >= totalAmount;
    final paidAt = payments.isEmpty
        ? null
        : payments
              .map((item) => item.paidAt)
              .reduce((a, b) => a.isAfter(b) ? a : b);
    return OwnerInvoice(
      id: id,
      contractId: contractId,
      tenantName: tenantName,
      roomCode: room.code,
      propertyId: room.propertyId,
      propertyName: propertyMatches.single.name,
      periodStart: periodStart,
      periodEnd: periodEnd,
      createdAt: created,
      dueDate: dueDate,
      paid: paid,
      paidAt: paidAt,
      lines: List.unmodifiable(lineItems),
      totalAmountSnapshot: totalAmount,
      paidAmountSnapshot: paidAmount,
      payments: List.unmodifiable(payments),
      finalSettlement:
          data['final_settlement_contract_id'] == contractId &&
          data['final_settlement_move_out_date'] != null,
    );
  }

  @override
  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {
    if (_isManager) {
      throw const OwnerBillException(
        'Manager không được xác nhận hoặc ghi nhận thanh toán.',
      );
    }
    final uid = _uid();
    if (invoiceId.isEmpty ||
        invoiceId.contains('/') ||
        paymentId.isEmpty ||
        paymentId.contains('/') ||
        amount <= 0 ||
        note.length > 300) {
      throw const OwnerBillException('Thông tin thanh toán không hợp lệ.');
    }
    if (FirebaseEnvironment.useHybridBillingApi) {
      final api = _billingApi;
      if (api == null) {
        throw const OwnerBillException(
          'Hybrid Backend chưa được cấu hình; không thể xác nhận thanh toán an toàn.',
        );
      }
      await api.recordCashPayment(
        invoiceId: invoiceId,
        paymentId: paymentId,
        amount: amount,
        paidAt: paidAt,
        note: note,
      );
      _checkSession(uid);
      return;
    }
    final invoiceRef = _firestore.collection('Invoices').doc(invoiceId);
    final paymentRef = _firestore
        .collection('PaymentTransactions')
        .doc(paymentId);
    final notificationRef = _firestore
        .collection('Notifications')
        .doc('${invoiceId}_PAYMENT_$paymentId');
    final selectedPaidAt = Timestamp.fromDate(paidAt);
    await _firestore.runTransaction((transaction) async {
      final invoiceSnapshot = await transaction.get(invoiceRef);
      final initialInvoice = invoiceSnapshot.data();
      final contractId = initialInvoice?['contract_id'];
      if (contractId is! String || contractId.isEmpty) {
        throw const OwnerBillException('Hợp đồng của hóa đơn không hợp lệ.');
      }
      final billingSummaryRef = _firestore
          .collection('ContractBillingSummaries')
          .doc(contractId);
      final billingSummarySnapshot =
          FirebaseEnvironment.useContractBillingSummaries
          ? await transaction.get(billingSummaryRef)
          : null;
      final paymentSnapshot = await transaction.get(paymentRef);
      final notificationSnapshot = await transaction.get(notificationRef);
      _checkSession(uid);
      final invoice = invoiceSnapshot.data();
      if (invoice == null || invoice['owner_id'] != uid) {
        throw const OwnerBillException('Hóa đơn không thuộc tài khoản này.');
      }
      final billingSummary = billingSummarySnapshot?.data();
      if (FirebaseEnvironment.useContractBillingSummaries &&
          (billingSummary == null ||
              billingSummary['initialized'] != true ||
              billingSummary['schema_version'] != 2 ||
              billingSummary['owner_id'] != uid ||
              billingSummary['contract_id'] != contractId ||
              billingSummary['unpaid_invoice_count'] is! int ||
              billingSummary['unpaid_invoice_count'] < 0)) {
        throw const OwnerBillException(
          'Sổ tổng hợp hóa đơn chưa được đối soát. Không thể xác nhận thanh toán.',
        );
      }
      if (paymentSnapshot.exists) {
        final previous = paymentSnapshot.data()!;
        if (previous['invoice_id'] == invoiceId &&
            previous['amount'] == amount &&
            previous['confirmed_by'] == uid &&
            previous['payment_method'] == 'CASH' &&
            notificationSnapshot.exists) {
          return; // Retry with the same idempotency key is safe.
        }
        throw const OwnerBillException('Mã giao dịch đã được sử dụng.');
      }
      final total = invoice['total_amount'];
      final paid = invoice['paid_amount'] ?? 0;
      final remaining =
          invoice['remaining_amount'] ??
          (total is int && paid is int ? total - paid : null);
      if (total is! int ||
          paid is! int ||
          remaining is! int ||
          total < 0 ||
          paid < 0 ||
          remaining <= 0 ||
          paid + remaining != total ||
          amount > remaining ||
          !['UNPAID', 'PARTIALLY_PAID'].contains(invoice['invoice_status'])) {
        throw const OwnerBillException(
          'Số dư hóa đơn đã thay đổi. Tải lại hóa đơn trước khi thử lại.',
        );
      }
      if (notificationSnapshot.exists) {
        throw const OwnerBillException('Thông báo giao dịch đã tồn tại.');
      }
      final nextPaid = paid + amount;
      final nextRemaining = total - nextPaid;
      final newStatus = nextRemaining == 0 ? 'PAID' : 'PARTIALLY_PAID';
      final now = FieldValue.serverTimestamp();
      transaction.set(paymentRef, {
        'transaction_id': paymentId,
        'invoice_id': invoiceId,
        'contract_id': invoice['contract_id'],
        'tenant_id': invoice['tenant_id'],
        'tenant_user_id': invoice['tenant_user_id'],
        'owner_id': uid,
        'property_id': invoice['property_id'],
        'room_id': invoice['room_id'],
        'billing_period': invoice['billing_period'],
        'amount': amount,
        'payment_method': 'CASH',
        'transaction_status': 'SUCCESS',
        'confirmed_by': uid,
        'confirmed_at': now,
        'paid_at': selectedPaidAt,
        'created_at': now,
        'note': note.trim(),
      });
      transaction.update(invoiceRef, {
        'paid_amount': nextPaid,
        'remaining_amount': nextRemaining,
        'invoice_status': newStatus,
        'last_payment_transaction_id': paymentId,
        'updated_at': now,
      });
      if (FirebaseEnvironment.useContractBillingSummaries) {
        transaction.update(billingSummaryRef, {
          'unpaid_invoice_count': nextRemaining == 0
              ? (billingSummary!['unpaid_invoice_count'] as int) - 1
              : billingSummary!['unpaid_invoice_count'],
          'updated_at': now,
          'last_operation_type': 'PAYMENT_RECORDED',
          'last_operation_id': paymentId,
          'last_invoice_id': invoiceId,
        });
      }
      transaction.set(notificationRef, {
        'notification_id': notificationRef.id,
        'notification_type': 'INVOICE_PAYMENT_RECEIVED',
        'recipient_user_id': invoice['tenant_user_id'],
        'recipient_role': 'TENANT',
        'owner_id': uid,
        'tenant_id': invoice['tenant_id'],
        'invoice_id': invoiceId,
        'payment_transaction_id': paymentId,
        'title': 'Đã xác nhận thanh toán',
        'body': 'Chủ nhà đã xác nhận khoản thanh toán tiền mặt.',
        'is_read': false,
        'read_at': null,
        'created_at': now,
      });
    });
    _checkSession(uid);
  }

  ServiceItem _service(String id, Map<String, dynamic> data) {
    final billingType = switch (data['pricing_type']) {
      'FIXED' => ServiceBillingType.fixedPerRoom,
      'METERED' => ServiceBillingType.metered,
      'PER_USE' => ServiceBillingType.perUse,
      _ => throw const FormatException('Loại tính phí dịch vụ không hợp lệ.'),
    };
    final status = data['service_status'] == 'ACTIVE'
        ? ServiceStatus.active
        : ServiceStatus.paused;
    final scope = switch (data['scope_type']) {
      'ENTIRE_SYSTEM' => ServiceScopeType.entireSystem,
      'SELECTED_PROPERTIES' => ServiceScopeType.selectedProperties,
      'SELECTED_ROOMS' => ServiceScopeType.selectedRooms,
      _ => throw const FormatException('Phạm vi dịch vụ không hợp lệ.'),
    };
    if (data['service_name'] is! String ||
        data['unit'] is! String ||
        data['price'] is! int) {
      throw const FormatException('Dữ liệu dịch vụ không hợp lệ.');
    }
    return ServiceItem(
      id: id,
      name: data['service_name'] as String,
      billingType: billingType,
      priceVnd: data['price'] as int,
      unit: data['unit'] as String,
      description: data['description'] is String
          ? data['description'] as String
          : '',
      status: status,
      scopeType: scope,
      propertyIds: _strings(data['property_ids']),
      roomIds: _strings(data['room_ids']),
      invoicesCalculated: null,
    );
  }

  List<String> _strings(Object? value) =>
      value is List && value.every((item) => item is String)
      ? List<String>.from(value)
      : const [];
  InvoiceChargeType? _meteredUtilityType(ServiceItem service) {
    final normalizedUnit = service.unit.trim().toLowerCase();
    if (normalizedUnit == 'kwh') return InvoiceChargeType.electricity;
    if (normalizedUnit == 'm3' || normalizedUnit == 'm³') {
      return InvoiceChargeType.water;
    }
    return null;
  }

  InvoiceChargeType? _namedUtilityType(ServiceItem service) {
    final name = service.name.trim().toLowerCase();
    if (name.contains('điện') || name.contains('electricity')) {
      return InvoiceChargeType.electricity;
    }
    if (name.contains('nước') || name.contains('water')) {
      return InvoiceChargeType.water;
    }
    return null;
  }

  InvoiceChargeType? _invoiceUtilityServiceType(ServiceItem service) {
    final named = _namedUtilityType(service);
    if (named != null &&
        (service.billingType == ServiceBillingType.fixedPerRoom ||
            _personUtilityType(service) == named)) {
      return named;
    }
    return null;
  }

  bool _isUtilityService(ServiceItem service) =>
      _meteredUtilityType(service) != null ||
      _personUtilityType(service) != null ||
      (service.billingType == ServiceBillingType.fixedPerRoom &&
          _namedUtilityType(service) != null);

  String _utilityFeeLabel(InvoiceChargeType type) =>
      type == InvoiceChargeType.electricity ? 'tiền điện' : 'tiền nước';

  InvoiceChargeType? _personUtilityType(ServiceItem service) {
    if (service.billingType != ServiceBillingType.perUse) return null;
    final unit = service.unit.trim().toLowerCase();
    if (!const {'người', 'nguoi', 'person', 'people'}.contains(unit)) {
      return null;
    }
    final name = service.name.trim().toLowerCase();
    if (name.contains('điện') || name.contains('electricity')) {
      return InvoiceChargeType.electricity;
    }
    if (name.contains('nước') || name.contains('water')) {
      return InvoiceChargeType.water;
    }
    return null;
  }

  DateTime? _date(Object? value) => value is Timestamp ? value.toDate() : null;
  DateTime _parseStoredPeriod(Object? value) {
    if (value is! String) {
      throw const FormatException('Kỳ hóa đơn không hợp lệ.');
    }
    return _periodStart(value);
  }

  String _feeType(InvoiceChargeType type) => switch (type) {
    InvoiceChargeType.rent => 'RENT',
    InvoiceChargeType.electricity => 'ELECTRICITY',
    InvoiceChargeType.water => 'WATER',
    InvoiceChargeType.service => 'SERVICE',
    InvoiceChargeType.other => 'OTHER',
  };

  String _rentDescription(InvoiceRentCalculation calculation) {
    final range =
        '${formatDate(calculation.activeStart)}–${formatDate(calculation.activeEnd)}';
    if (calculation.method == RentCalculationMethod.fullMonth) {
      return 'Tiền thuê phòng · Tính trọn tháng · $range · ${formatVnd(calculation.monthlyRent)}/tháng';
    }
    return 'Tiền thuê phòng · Theo ngày thực tế · $range · ${calculation.daysCharged}/${calculation.daysInPeriod} ngày · ${formatVnd(calculation.monthlyRent)} × ${calculation.daysCharged} ÷ ${calculation.daysInPeriod}';
  }

  String? _storedRentDetail(Map<String, dynamic> data) {
    final method = data['rent_calculation_method'];
    final monthlyRent = data['monthly_rent_snapshot'];
    final days = data['rent_days'];
    final periodDays = data['rent_period_days'];
    final start = _date(data['rent_start_date']);
    final end = _date(data['rent_end_date']);
    if (method is! String ||
        monthlyRent is! int ||
        start == null ||
        end == null) {
      return null;
    }
    final range = '${formatDate(start)}–${formatDate(end)}';
    if (method == 'FULL_MONTH') {
      return 'Tính trọn tháng · Giá hợp đồng ${formatVnd(monthlyRent)}/tháng · Thời gian thuê $range';
    }
    if (method == 'ACTUAL_DAYS' && days is int && periodDays is int) {
      return 'Theo ngày thuê thực tế · Giá hợp đồng ${formatVnd(monthlyRent)}/tháng · $range · $days/$periodDays ngày · ${formatVnd(monthlyRent)} × $days ÷ $periodDays';
    }
    return null;
  }

  OwnerFeeType _ownerFeeType(Object? value) => switch (value) {
    'RENT' => OwnerFeeType.rent,
    'ELECTRICITY' => OwnerFeeType.electricity,
    'WATER' => OwnerFeeType.water,
    'SERVICE' => OwnerFeeType.service,
    _ => OwnerFeeType.other,
  };

  String _feeLabel(Object? value) => switch (value) {
    'RENT' => 'Tiền thuê phòng',
    'ELECTRICITY' => 'Tiền điện',
    'WATER' => 'Tiền nước',
    'SERVICE' => 'Dịch vụ',
    _ => 'Khoản phí khác',
  };
}

class _RoomUtilityCatalog {
  const _RoomUtilityCatalog({
    required this.charges,
    required this.rates,
    required this.previousReadings,
    required this.currentReadingTypes,
    required this.hasCurrentPeriodReading,
  });

  final List<InvoiceUtilityCharge> charges;
  final Map<InvoiceChargeType, InvoiceUtilityRate> rates;
  final Map<InvoiceChargeType, int> previousReadings;
  final Set<InvoiceChargeType> currentReadingTypes;
  final bool hasCurrentPeriodReading;
}
