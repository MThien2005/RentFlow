import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/auth/operation_context.dart';
import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/service_records.dart';
import '../models/service_model.dart';

class FirestoreServiceDataSource {
  FirestoreServiceDataSource(
    this._firestore,
    this._auth,
    this._rooms, {
    OperationContext? operationContext,
  }) : _operationContext = operationContext;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirestoreRoomDataSource _rooms;
  final OperationContext? _operationContext;
  bool get _isManager => _operationContext?.role == OperationRole.manager;
  String get _ownerId => _operationContext?.ownerUid ?? _uid();
  void _requireAssignedProperties(Iterable<String> ids) {
    if (!_isManager) return;
    for (final id in ids) {
      _operationContext!.require(id, 'services');
    }
  }

  static const _server = GetOptions(source: Source.server);

  Future<RoomInventory> _inventory() => _isManager
      ? _rooms.getInventoryForProperties(_operationContext!.propertyIds)
      : _rooms.getInventory();

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Vui lòng đăng nhập lại.');
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
  }

  Future<ServiceCatalog> getCatalog() async {
    final uid = _uid();
    final ownerId = _ownerId;
    final inventory = await _inventory();
    final List<DocumentSnapshot<Map<String, dynamic>>> serviceDocs;
    if (_isManager) {
      final context = _operationContext!;
      _requireAssignedProperties(context.propertyIds);
      final applicationQueries = await Future.wait(
        context.propertyIds.map(
          (propertyId) => _firestore
              .collection('AppliedServices')
              .where('property_id', isEqualTo: propertyId)
              .where('owner_id', isEqualTo: ownerId)
              .get(_server),
        ),
      );
      final serviceIds = applicationQueries
          .expand((query) => query.docs)
          .map((doc) => doc.data()['service_id'])
          .whereType<String>()
          .toSet();
      final snapshots = await Future.wait(
        serviceIds.map((id) async {
          try {
            return await _firestore.collection('Services').doc(id).get(_server);
          } on FirebaseException catch (error) {
            // An Owner-wide or cross-property service is intentionally
            // invisible to this Manager. Ignore only that per-document
            // denial while keeping operational failures visible.
            if (error.code == 'permission-denied') return null;
            rethrow;
          }
        }),
      );
      serviceDocs = snapshots
          .whereType<DocumentSnapshot<Map<String, dynamic>>>()
          .where((doc) => doc.exists && doc.data()?['owner_id'] == ownerId)
          .toList();
    } else {
      serviceDocs =
          (await _firestore
                  .collection('Services')
                  .where('owner_id', isEqualTo: ownerId)
                  .get(_server))
              .docs;
    }
    final serviceIds = serviceDocs.map((service) => service.id).toList();
    var applicationsByService = await _applicationsByService(
      serviceIds,
      propertyIds: _isManager ? _operationContext!.propertyIds : null,
    );
    if (!_isManager &&
        await _ensureApplications(
          uid: uid,
          ownerId: ownerId,
          services: serviceDocs,
          inventory: inventory,
          applicationsByService: applicationsByService,
        )) {
      applicationsByService = await _applicationsByService(serviceIds);
    }
    final properties = [
      for (final property in inventory.properties)
        ServicePropertyOption(
          id: property.id,
          name: property.name,
          rooms: [
            for (final room in inventory.rooms.where(
              (room) => room.propertyId == property.id,
            ))
              ServiceRoomOption(
                id: room.id,
                code: room.code,
                propertyId: property.id,
              ),
          ],
        ),
    ];
    final items = serviceDocs
        .map((service) {
          final applications =
              applicationsByService[service.id] ??
              const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final activeRoomIds = applications
              .where((doc) => doc.data()['effective_to'] == null)
              .map((doc) => doc.data()['room_id'])
              .whereType<String>()
              .toSet();
          return ServiceModel.fromMap(
            id: service.id,
            data: service.data()!,
            activeRoomCount: activeRoomIds.length,
          );
        })
        .toList(growable: false);
    _checkSession(uid);
    return ServiceCatalog(services: items, properties: properties);
  }

  Future<ServiceItem?> getService(String id) async {
    final uid = _uid();
    final ownerId = _ownerId;
    final doc = await _firestore.collection('Services').doc(id).get(_server);
    _checkSession(uid);
    if (!doc.exists || doc.data()?['owner_id'] != ownerId) return null;
    final applications = await _applicationsFor(id);
    final activeRoomIds = applications
        .where((item) => item.data()['effective_to'] == null)
        .map((item) => item.data()['room_id'])
        .whereType<String>()
        .toSet();
    _checkSession(uid);
    return ServiceModel.fromMap(
      id: doc.id,
      data: doc.data()!,
      activeRoomCount: activeRoomIds.length,
    );
  }

  Future<ServiceItem> saveService(ServiceItem service) async {
    final uid = _uid();
    final ownerId = _ownerId;
    _validate(service);
    final inventory = await _inventory();
    final propertyById = {for (final p in inventory.properties) p.id: p};
    final targetRooms = _targetRooms(service, inventory);

    if (service.scopeType == ServiceScopeType.selectedProperties &&
        (service.propertyIds.isEmpty ||
            service.propertyIds.any((id) => !propertyById.containsKey(id)))) {
      throw StateError('Phạm vi chứa nhà trọ ngoài quyền sở hữu.');
    }
    if (service.scopeType == ServiceScopeType.selectedRooms &&
        (service.roomIds.isEmpty ||
            targetRooms.length != service.roomIds.toSet().length)) {
      throw StateError('Phạm vi chứa phòng ngoài quyền sở hữu.');
    }
    if (_isManager) {
      _requireAssignedProperties(
        service.scopeType == ServiceScopeType.selectedProperties
            ? service.propertyIds
            : targetRooms.map((room) => room.propertyId),
      );
      final assignedProperties = _operationContext!.propertyIds;
      if (service.scopeType == ServiceScopeType.entireSystem ||
          targetRooms.isEmpty ||
          targetRooms.any(
            (room) => !assignedProperties.contains(room.propertyId),
          )) {
        throw StateError(
          'Manager chỉ có thể áp dụng dịch vụ trong phạm vi được giao.',
        );
      }
    }
    final ref = service.id.isEmpty
        ? _firestore.collection('Services').doc()
        : _firestore.collection('Services').doc(service.id);
    final newRecord = service.id.isEmpty;
    final serviceBefore = newRecord ? null : await ref.get(_server);
    if (!newRecord &&
        (!serviceBefore!.exists ||
            serviceBefore.data()?['owner_id'] != ownerId)) {
      throw StateError('Không tìm thấy dịch vụ thuộc tài khoản hiện tại.');
    }
    final syncApplications =
        newRecord || service.priceVnd != _int(serviceBefore!.data()?['price']);
    final currentApps = newRecord || !syncApplications
        ? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]
        : await _currentApplications(ref.id);
    final activeRoomIds = currentApps
        .map((app) => app.data()['room_id'])
        .whereType<String>()
        .toSet();
    final priceChangeRooms = targetRooms
        .where((room) => newRecord || activeRoomIds.contains(room.id))
        .toList();
    if (newRecord) {
      _checkAtomicScopeLimit(targetRooms);
    } else if (syncApplications) {
      _checkAtomicScopeLimit(targetRooms);
      _checkAtomicScopeLimit(
        priceChangeRooms,
        applicationWriteCount: priceChangeRooms.length * 2,
      );
    }
    final newAppRefs = List.generate(
      newRecord ? targetRooms.length : priceChangeRooms.length,
      (_) => _firestore.collection('AppliedServices').doc(),
    );

    await _firestore.runTransaction((transaction) async {
      final previous = newRecord ? null : await transaction.get(ref);
      if (!newRecord &&
          (!previous!.exists || previous.data()?['owner_id'] != ownerId)) {
        throw StateError('Không tìm thấy dịch vụ thuộc tài khoản hiện tại.');
      }
      if (!newRecord &&
          previous!.data()?['updated_at'] !=
              serviceBefore!.data()?['updated_at']) {
        throw StateError(
          'Dịch vụ vừa được thay đổi. Tải lại dữ liệu trước khi lưu.',
        );
      }
      final List<DocumentSnapshot<Map<String, dynamic>>> appSnapshots =
          await Future.wait(
            currentApps.map(
              (application) => transaction.get(application.reference),
            ),
          );
      if (syncApplications) {
        for (final room in targetRooms) {
          final propertyRef = _firestore
              .collection('Properties')
              .doc(room.propertyId);
          final roomRef = _firestore.collection('Rooms').doc(room.id);
          final property = await transaction.get(propertyRef);
          final roomSnapshot = await transaction.get(roomRef);
          if (property.data()?['owner_id'] != ownerId ||
              roomSnapshot.data()?['property_id'] != room.propertyId) {
            throw StateError(
              'Phạm vi dịch vụ đã thay đổi. Tải lại và thử lại.',
            );
          }
        }
      }
      if (newRecord) {
        transaction.set(ref, {
          ...ServiceModel.toCreateMap(
            service: service,
            ownerId: ownerId,
            propertyIds:
                service.scopeType == ServiceScopeType.selectedProperties
                ? service.propertyIds
                : const [],
            billingPropertyIds: targetRooms
                .map((room) => room.propertyId)
                .toSet()
                .toList(growable: false),
            roomIds: service.scopeType == ServiceScopeType.selectedRooms
                ? service.roomIds
                : const [],
          ),
          'created_by': uid,
          'created_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      } else {
        if (previous!.data()?['owner_id'] != ownerId) {
          throw StateError('Không có quyền cập nhật dịch vụ.');
        }
        transaction.update(ref, {
          ...ServiceModel.toUpdateMap(service),
          'billing_property_ids': targetRooms
              .map((room) => room.propertyId)
              .toSet()
              .toList(growable: false),
          'updated_by': uid,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
      if (!newRecord && syncApplications) {
        for (final app in appSnapshots.where(
          (item) => item.data()?['effective_to'] == null,
        )) {
          transaction.update(app.reference, {
            'effective_to': FieldValue.serverTimestamp(),
          });
        }
        for (var index = 0; index < priceChangeRooms.length; index++) {
          final room = priceChangeRooms[index];
          transaction.set(
            newAppRefs[index],
            _applicationMap(
              serviceId: ref.id,
              ownerId: ownerId,
              room: room,
              price: service.priceVnd,
            ),
          );
        }
      } else if (newRecord) {
        for (var index = 0; index < targetRooms.length; index++) {
          transaction.set(
            newAppRefs[index],
            _applicationMap(
              serviceId: ref.id,
              ownerId: ownerId,
              room: targetRooms[index],
              price: service.priceVnd,
            ),
          );
        }
      }
    });
    _checkSession(uid);
    return service.copyWith(id: ref.id);
  }

  Future<ServiceItem> setStatus(String serviceId, ServiceStatus status) async {
    final uid = _uid();
    final ownerId = _ownerId;
    final inventory = await _inventory();
    final ref = _firestore.collection('Services').doc(serviceId);
    final serviceBefore = await ref.get(_server);
    if (!serviceBefore.exists || serviceBefore.data()?['owner_id'] != ownerId) {
      throw StateError('Không tìm thấy dịch vụ thuộc tài khoản hiện tại.');
    }
    if (_isManager) {
      final data = serviceBefore.data()!;
      if (data['scope_type'] != 'SELECTED_PROPERTIES' ||
          data['property_ids'] is! List) {
        throw StateError('Manager không thể thay đổi dịch vụ dùng chung.');
      }
      _requireAssignedProperties(
        (data['property_ids'] as List).whereType<String>(),
      );
    }
    final apps = await _applicationsFor(serviceId);
    final rooms = {for (final room in inventory.rooms) room.id: room};
    final targetRooms = _targetRoomsFromData(
      serviceBefore.data()!,
      inventory,
      apps,
      rooms,
    );
    final activeRoomIds = apps
        .where((item) => item.data()['effective_to'] == null)
        .map((item) => item.data()['room_id'])
        .whereType<String>()
        .toSet();
    final roomsToResume = targetRooms
        .where((room) => !activeRoomIds.contains(room.id))
        .toList();
    _checkAtomicScopeLimit(
      status == ServiceStatus.active
          ? targetRooms
          : apps
                .where((item) => item.data()['effective_to'] == null)
                .map((item) => rooms[item.data()['room_id']])
                .whereType<RoomRecord>()
                .toList(),
      applicationWriteCount: status == ServiceStatus.active
          ? roomsToResume.length
          : activeRoomIds.length,
    );
    final newRefs = List.generate(
      roomsToResume.length,
      (_) => _firestore.collection('AppliedServices').doc(),
    );
    await _firestore.runTransaction((transaction) async {
      final service = await transaction.get(ref);
      final List<DocumentSnapshot<Map<String, dynamic>>> snapshots =
          await Future.wait(
            apps.map((application) => transaction.get(application.reference)),
          );
      final data = service.data();
      if (!service.exists || data?['owner_id'] != ownerId) {
        throw StateError('Không tìm thấy dịch vụ thuộc tài khoản hiện tại.');
      }
      if (data?['updated_at'] != serviceBefore.data()?['updated_at']) {
        throw StateError(
          'Dịch vụ vừa được thay đổi. Tải lại dữ liệu trước khi tiếp tục.',
        );
      }
      for (final room
          in status == ServiceStatus.active
              ? targetRooms
              : const <RoomRecord>[]) {
        final property = await transaction.get(
          _firestore.collection('Properties').doc(room.propertyId),
        );
        final currentRoom = await transaction.get(
          _firestore.collection('Rooms').doc(room.id),
        );
        if (property.data()?['owner_id'] != ownerId ||
            currentRoom.data()?['property_id'] != room.propertyId) {
          throw StateError('Không thể khôi phục dịch vụ ngoài phạm vi.');
        }
      }
      if (status == ServiceStatus.paused) {
        for (final app in snapshots.where(
          (item) => item.data()?['effective_to'] == null,
        )) {
          transaction.update(app.reference, {
            'effective_to': FieldValue.serverTimestamp(),
          });
        }
      } else {
        for (var index = 0; index < roomsToResume.length; index++) {
          final room = roomsToResume[index];
          transaction.set(
            newRefs[index],
            _applicationMap(
              serviceId: serviceId,
              ownerId: ownerId,
              room: room,
              price: _int(data?['price']),
            ),
          );
        }
      }
      transaction.update(ref, {
        'service_status': status == ServiceStatus.active ? 'ACTIVE' : 'PAUSED',
        'updated_by': uid,
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
    _checkSession(uid);
    final result = await getService(serviceId);
    if (result == null) throw StateError('Không tìm thấy dịch vụ.');
    return result;
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _applicationsFor(
    String serviceId,
  ) async {
    if (_isManager) {
      final List<QuerySnapshot<Map<String, dynamic>>> queries =
          await Future.wait(
            _operationContext!.propertyIds.map(
              (propertyId) => _firestore
                  .collection('AppliedServices')
                  .where('service_id', isEqualTo: serviceId)
                  .where('property_id', isEqualTo: propertyId)
                  .where('owner_id', isEqualTo: _ownerId)
                  .get(_server),
            ),
          );
      return queries.expand((query) => query.docs).toList(growable: false);
    }
    return (await _firestore
            .collection('AppliedServices')
            .where('service_id', isEqualTo: serviceId)
            .get(_server))
        .docs;
  }

  Future<Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>>
  _applicationsByService(
    List<String> serviceIds, {
    Set<String>? propertyIds,
  }) async {
    final result =
        <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    for (final serviceId in serviceIds) {
      if (propertyIds == null) {
        final query = await _firestore
            .collection('AppliedServices')
            .where('service_id', isEqualTo: serviceId)
            .get(_server);
        result[serviceId] = query.docs;
      } else {
        final queries = await Future.wait(
          propertyIds.map(
            (propertyId) => _firestore
                .collection('AppliedServices')
                .where('service_id', isEqualTo: serviceId)
                .where('property_id', isEqualTo: propertyId)
                .where('owner_id', isEqualTo: _ownerId)
                .get(_server),
          ),
        );
        result[serviceId] = queries.expand((query) => query.docs).toList();
      }
    }
    return result;
  }

  Future<bool> _ensureApplications({
    required String uid,
    required String ownerId,
    required List<DocumentSnapshot<Map<String, dynamic>>> services,
    required RoomInventory inventory,
    required Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>
    applicationsByService,
  }) async {
    var changed = false;
    for (final serviceSnapshot in services) {
      final existing =
          applicationsByService[serviceSnapshot.id] ??
          const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      final activeRoomIds = existing
          .where((app) => app.data()['effective_to'] == null)
          .map((app) => app.data()['room_id'])
          .whereType<String>()
          .toSet();
      final service = ServiceModel.fromMap(
        id: serviceSnapshot.id,
        data: serviceSnapshot.data()!,
        activeRoomCount: activeRoomIds.length,
      );
      if (service.status != ServiceStatus.active) continue;

      final missingRooms = _targetRooms(service, inventory)
          .where((room) => !activeRoomIds.contains(room.id))
          .toList(growable: false);
      if (missingRooms.isEmpty) continue;
      _checkAtomicScopeLimit(missingRooms);
      final serviceRef = _firestore
          .collection('Services')
          .doc(serviceSnapshot.id);
      final applicationRefs = List.generate(
        missingRooms.length,
        (_) => _firestore.collection('AppliedServices').doc(),
      );

      await _firestore.runTransaction((transaction) async {
        final currentService = await transaction.get(serviceRef);
        if (!currentService.exists ||
            currentService.data()?['owner_id'] != uid ||
            currentService.data()?['service_status'] != 'ACTIVE' ||
            currentService.data()?['updated_at'] !=
                serviceSnapshot.data()!['updated_at']) {
          throw StateError(
            'Dịch vụ hoặc phạm vi phòng vừa thay đổi. Tải lại dữ liệu.',
          );
        }
        for (final room in missingRooms) {
          final property = await transaction.get(
            _firestore.collection('Properties').doc(room.propertyId),
          );
          final roomSnapshot = await transaction.get(
            _firestore.collection('Rooms').doc(room.id),
          );
          if (property.data()?['owner_id'] != uid ||
              roomSnapshot.data()?['property_id'] != room.propertyId) {
            throw StateError(
              'Không thể áp dụng dịch vụ ngoài phạm vi của bạn.',
            );
          }
        }
        for (var index = 0; index < missingRooms.length; index++) {
          transaction.set(
            applicationRefs[index],
            _applicationMap(
              serviceId: service.id,
              ownerId: ownerId,
              room: missingRooms[index],
              price: service.priceVnd,
            ),
          );
        }
        transaction.update(serviceRef, {
          'updated_by': uid,
          'updated_at': FieldValue.serverTimestamp(),
        });
      });
      changed = true;
    }
    _checkSession(uid);
    return changed;
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _currentApplications(String serviceId) async => (await _applicationsFor(
    serviceId,
  )).where((doc) => doc.data()['effective_to'] == null).toList();

  Map<String, dynamic> _applicationMap({
    required String serviceId,
    required String ownerId,
    required RoomRecord room,
    required int price,
  }) => {
    'owner_id': ownerId,
    'service_id': serviceId,
    'property_id': room.propertyId,
    'room_id': room.id,
    'price': price,
    'effective_from': FieldValue.serverTimestamp(),
    'effective_to': null,
  };

  List<RoomRecord> _targetRooms(ServiceItem service, RoomInventory inventory) {
    final properties = {
      for (final property in inventory.properties) property.id,
    };
    final rooms = {for (final room in inventory.rooms) room.id: room};
    return switch (service.scopeType) {
      ServiceScopeType.entireSystem => inventory.rooms,
      ServiceScopeType.selectedProperties =>
        inventory.rooms
            .where((room) => service.propertyIds.contains(room.propertyId))
            .toList(),
      ServiceScopeType.selectedRooms =>
        service.roomIds
            .where(rooms.containsKey)
            .map((id) => rooms[id]!)
            .where((room) => properties.contains(room.propertyId))
            .toList(),
    };
  }

  List<RoomRecord> _targetRoomsFromData(
    Map<String, dynamic> data,
    RoomInventory inventory,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> applications,
    Map<String, RoomRecord> rooms,
  ) {
    final scope = switch (data['scope_type']) {
      'ENTIRE_SYSTEM' => ServiceScopeType.entireSystem,
      'SELECTED_PROPERTIES' => ServiceScopeType.selectedProperties,
      'SELECTED_ROOMS' => ServiceScopeType.selectedRooms,
      _ => null,
    };
    if (scope == ServiceScopeType.entireSystem) return inventory.rooms;
    if (scope == ServiceScopeType.selectedProperties) {
      final ids = (data['property_ids'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toSet();
      return inventory.rooms
          .where((room) => ids.contains(room.propertyId))
          .toList();
    }
    final ids = scope == ServiceScopeType.selectedRooms
        ? (data['room_ids'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toSet()
        : applications
              .map((item) => item.data()['room_id'])
              .whereType<String>()
              .toSet();
    return ids.map((id) => rooms[id]).whereType<RoomRecord>().toList();
  }

  void _validate(ServiceItem service) {
    if (service.name.trim().isEmpty ||
        service.name.trim().length > 60 ||
        service.priceVnd < 0 ||
        service.priceVnd > 1000000000000 ||
        service.unit.trim().isEmpty ||
        service.unit.trim().length > 32 ||
        service.description.trim().length > 200) {
      throw const FormatException('Thông tin dịch vụ không hợp lệ.');
    }
  }

  void _checkAtomicScopeLimit(
    List<RoomRecord> rooms, {
    int? applicationWriteCount,
  }) {
    final propertyCount = rooms.map((room) => room.propertyId).toSet().length;
    if ((applicationWriteCount ?? rooms.length) + propertyCount + 3 > 20) {
      throw StateError(
        'Phạm vi quá lớn cho giao dịch Firestore an toàn. '
        'Giảm số phòng áp dụng trước khi lưu.',
      );
    }
  }

  int _int(Object? value) {
    if (value is int) return value;
    throw const FormatException('Đơn giá dịch vụ không hợp lệ.');
  }
}
