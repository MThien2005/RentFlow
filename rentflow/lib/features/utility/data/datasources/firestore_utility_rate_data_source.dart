import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../domain/entities/utility_rate.dart';
import '../models/utility_rate_model.dart';

class FirestoreUtilityRateDataSource {
  FirestoreUtilityRateDataSource(this._firestore, this._auth, this._rooms);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirestoreRoomDataSource _rooms;
  static const _server = GetOptions(source: Source.server);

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

  Future<List<UtilityRate>> getRates(String propertyId) async {
    final uid = _uid();
    final inventory = await _rooms.getInventory();
    if (!inventory.properties.any((property) => property.id == propertyId)) {
      throw StateError('Không tìm thấy nhà trọ thuộc tài khoản hiện tại.');
    }
    final snapshot = await _firestore
        .collection('UtilityRates')
        .where('property_id', isEqualTo: propertyId)
        .get(_server);
    _checkSession(uid);
    final rates = snapshot.docs.map(UtilityRateModel.fromSnapshot).toList()
      ..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));
    _validatePeriods(rates);
    return List.unmodifiable(rates);
  }

  Future<UtilityRate> setRate({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
  }) async {
    if (unitPrice < 0 || unitPrice > 1000000000000) {
      throw const FormatException('Đơn giá tiện ích không hợp lệ.');
    }
    final uid = _uid();
    final inventory = await _rooms.getInventory();
    if (!inventory.properties.any((property) => property.id == propertyId)) {
      throw StateError('Không tìm thấy nhà trọ thuộc tài khoản hiện tại.');
    }
    final propertyRef = _firestore.collection('Properties').doc(propertyId);
    final rateCollection = _firestore.collection('UtilityRates');
    final existing = await rateCollection
        .where('property_id', isEqualTo: propertyId)
        .get(_server);
    final rates = existing.docs.map(UtilityRateModel.fromSnapshot).toList();
    _validatePeriods(rates);
    final current = existing.docs
        .where(
          (document) =>
              document.data()['utility_type'] == type.firestoreValue &&
              document.data()['effective_to'] == null,
        )
        .toList();
    if (current.length > 1) {
      throw StateError(
        'Có nhiều đơn giá hiện hành. Cần rà soát dữ liệu trước.',
      );
    }
    if (current.length == 1 &&
        current.single.data()['unit_price'] == unitPrice) {
      _checkSession(uid);
      return UtilityRateModel.fromSnapshot(current.single);
    }

    final lockRef = propertyRef
        .collection('UtilityRateLocks')
        .doc(type.firestoreValue);
    final newRateRef = rateCollection.doc();
    await _firestore.runTransaction((transaction) async {
      final property = await transaction.get(propertyRef);
      final lock = await transaction.get(lockRef);
      final currentSnapshots = await Future.wait(
        current.map((document) => transaction.get(document.reference)),
      );
      if (!property.exists || property.data()?['owner_id'] != uid) {
        throw StateError('Không tìm thấy nhà trọ thuộc tài khoản hiện tại.');
      }
      final active = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final snapshot in currentSnapshots) {
        if (snapshot.data()?['effective_to'] == null) active.add(snapshot);
      }
      if (active.length != current.length) {
        throw StateError('Đơn giá vừa được thay đổi. Tải lại trước khi lưu.');
      }
      if (lock.exists) {
        final lockData = lock.data()!;
        if (lockData['owner_id'] != uid ||
            lockData['property_id'] != propertyId ||
            lockData['utility_type'] != type.firestoreValue ||
            (active.isEmpty && lockData['current_rate_id'] != null) ||
            (active.isNotEmpty &&
                lockData['current_rate_id'] != active.single.id)) {
          throw StateError('Đơn giá vừa được thay đổi. Tải lại trước khi lưu.');
        }
      }
      final rateData = UtilityRateModel.createData(
        propertyId: propertyId,
        type: type,
        unitPrice: unitPrice,
        ownerId: uid,
      );
      if (active.isNotEmpty) {
        transaction.update(active.single.reference, {
          'effective_to': FieldValue.serverTimestamp(),
        });
      }
      transaction.set(newRateRef, rateData);
      transaction.set(lockRef, {
        'owner_id': uid,
        'property_id': propertyId,
        'utility_type': type.firestoreValue,
        'current_rate_id': newRateRef.id,
        'previous_rate_id': active.isEmpty ? null : active.single.id,
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
    _checkSession(uid);
    final created = await newRateRef.get(_server);
    _checkSession(uid);
    if (!created.exists) throw StateError('Không thể tải đơn giá vừa tạo.');
    return UtilityRateModel.fromMap(created.id, created.data()!);
  }

  void _validatePeriods(List<UtilityRate> rates) {
    for (final type in UtilityType.values) {
      final periods = rates.where((rate) => rate.type == type).toList()
        ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
      for (var index = 0; index < periods.length; index++) {
        final current = periods[index];
        if (current.effectiveTo != null &&
            !current.effectiveTo!.isAfter(current.effectiveFrom)) {
          throw StateError(
            'Kỳ đơn giá ${type.label} có thời gian không hợp lệ.',
          );
        }
        if (index == 0) continue;
        final previous = periods[index - 1];
        if (previous.effectiveTo == null ||
            current.effectiveFrom.isBefore(previous.effectiveTo!)) {
          throw StateError('Lịch sử đơn giá ${type.label} đang bị chồng lấn.');
        }
      }
    }
  }
}
