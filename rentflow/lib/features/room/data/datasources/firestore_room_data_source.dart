import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/room_records.dart';

class FirestoreRoomDataSource {
  FirestoreRoomDataSource(this._firestore, this._auth);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  static const _server = GetOptions(source: Source.server);

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
    }
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi. Vui lòng đăng nhập lại.');
    }
  }

  Future<void> _checkPropertyOwner(String propertyId, String uid) async {
    final snapshot = await _firestore
        .collection('Properties')
        .doc(propertyId)
        .get(_server);
    _checkSession(uid);
    if (!snapshot.exists || snapshot.data()?['owner_id'] != uid) {
      throw StateError('Không tìm thấy nhà trọ thuộc tài khoản hiện tại.');
    }
  }

  Future<RoomInventory> getProperties() async {
    final uid = _uid();
    final snapshot = await _firestore
        .collection('Properties')
        .where('owner_id', isEqualTo: uid)
        .get(_server);
    _checkSession(uid);
    return RoomInventory(
      properties: snapshot.docs.map(_property).toList(),
      rooms: const [],
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }

  Future<RoomInventory> getInventory() async {
    final uid = _uid();
    final properties = await _firestore
        .collection('Properties')
        .where('owner_id', isEqualTo: uid)
        .get(_server);
    final propertyRecords = properties.docs.map(_property).toList();
    final roomSnapshots = await Future.wait(
      propertyRecords.map(
        (property) => _firestore
            .collection('Rooms')
            .where('property_id', isEqualTo: property.id)
            .get(_server),
      ),
    );
    _checkSession(uid);
    return RoomInventory(
      properties: propertyRecords,
      rooms: roomSnapshots
          .expand((snapshot) => snapshot.docs.map(_room))
          .toList(),
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }

  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required int floorCount,
    required PropertyStatus status,
  }) async {
    final uid = _uid();
    final ref = _firestore.collection('Properties').doc();
    await ref.set({
      'owner_id': uid,
      'property_name': name.trim(),
      'address': address.trim(),
      'floor_count': floorCount,
      'contact_info': <String, dynamic>{},
      'note': '',
      'property_status': _propertyStatus(status),
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
    final created = await ref.get(_server);
    _checkSession(uid);
    return _property(created);
  }

  Future<void> updateProperty(PropertyRecord property) async {
    final uid = _uid();
    if (property.ownerId != uid) {
      throw StateError('Không có quyền sửa nhà trọ.');
    }
    await _firestore.collection('Properties').doc(property.id).update({
      'property_name': property.name.trim(),
      'address': property.address.trim(),
      if (property.floorCount != null) 'floor_count': property.floorCount,
      'property_status': _propertyStatus(property.status),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
  }

  Future<RoomRecord> addRoom({
    required String code,
    required String propertyId,
    required int floor,
    required double areaSqm,
    required int rentVnd,
    required String type,
  }) async {
    final uid = _uid();
    await _checkPropertyOwner(propertyId, uid);
    final ref = _firestore.collection('Rooms').doc();
    await ref.set({
      'property_id': propertyId,
      'room_number': code.trim(),
      'floor': floor,
      'area': areaSqm,
      'base_rent': rentVnd,
      'room_type': type,
      'room_status': 'AVAILABLE',
      'note': '',
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
    final created = await ref.get(_server);
    _checkSession(uid);
    return _room(created);
  }

  Future<void> updateRoom(RoomRecord room) async {
    final uid = _uid();
    final ref = _firestore.collection('Rooms').doc(room.id);
    final existing = _room(await ref.get(_server));
    _checkSession(uid);
    if (existing.propertyId != room.propertyId) {
      throw StateError('Không thể chuyển phòng sang nhà trọ khác.');
    }
    await _checkPropertyOwner(existing.propertyId, uid);
    await ref.update({
      'room_number': room.code.trim(),
      if (room.floor != null) 'floor': room.floor,
      'area': room.areaSqm,
      'base_rent': room.rentVnd,
      if (room.type != null) 'room_type': room.type,
      'room_status': _roomStatus(room.status),
      'note': room.note,
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
  }

  PropertyRecord _property(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (data == null ||
        data['property_name'] is! String ||
        data['address'] is! String ||
        data['owner_id'] is! String ||
        (data['created_at'] != null && data['created_at'] is! Timestamp) ||
        (data['note'] != null && data['note'] is! String) ||
        (data['floor_count'] != null && data['floor_count'] is! int)) {
      throw const FormatException('Dữ liệu nhà trọ không hợp lệ.');
    }
    final status = switch (data['property_status']) {
      'ACTIVE' => PropertyStatus.active,
      'INACTIVE' => PropertyStatus.inactive,
      _ => throw const FormatException('Trạng thái nhà trọ không hợp lệ.'),
    };
    return PropertyRecord(
      id: snapshot.id,
      name: data['property_name'] as String,
      address: data['address'] as String,
      ownerId: data['owner_id'] as String,
      floorCount: data['floor_count'] as int?,
      createdAt: (data['created_at'] as Timestamp?)?.toDate(),
      status: status,
      photoAssets: const [],
      note: data['note'] as String?,
    );
  }

  RoomRecord _room(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (data == null ||
        data['room_number'] is! String ||
        data['property_id'] is! String ||
        data['area'] is! num ||
        data['base_rent'] is! int ||
        data['note'] is! String ||
        (data['floor'] != null && data['floor'] is! int) ||
        (data['room_type'] != null && data['room_type'] is! String)) {
      throw const FormatException('Dữ liệu phòng không hợp lệ.');
    }
    final status = switch (data['room_status']) {
      'AVAILABLE' => RoomStatus.vacant,
      'OCCUPIED' => RoomStatus.occupied,
      'MAINTENANCE' => RoomStatus.maintenance,
      _ => throw const FormatException('Trạng thái phòng không hợp lệ.'),
    };
    return RoomRecord(
      id: snapshot.id,
      code: data['room_number'] as String,
      propertyId: data['property_id'] as String,
      floor: data['floor'] as int?,
      areaSqm: (data['area'] as num).toDouble(),
      rentVnd: data['base_rent'] as int,
      type: data['room_type'] as String?,
      status: status,
      photoAsset: '',
      note: data['note'] as String,
    );
  }

  String _propertyStatus(PropertyStatus status) => switch (status) {
    PropertyStatus.active => 'ACTIVE',
    PropertyStatus.inactive => 'INACTIVE',
  };

  String _roomStatus(RoomStatus status) => switch (status) {
    RoomStatus.vacant => 'AVAILABLE',
    RoomStatus.occupied => 'OCCUPIED',
    RoomStatus.maintenance => 'MAINTENANCE',
  };
}
