import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/utils/vn_format.dart';
import '../../domain/entities/owner_dashboard_snapshot.dart';
import '../../domain/repositories/owner_dashboard_repository.dart';

/// Builds the existing Owner dashboard from documents belonging to the
/// currently authenticated Owner. It never substitutes demo values on read
/// failure.
class FirestoreOwnerDashboardRepository implements OwnerDashboardRepository {
  FirestoreOwnerDashboardRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  @override
  Future<OwnerDashboardSnapshot> getSnapshot() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Phiên Owner đã kết thúc.');
    }
    debugPrint(
      'Owner dashboard session project=${_db.app.options.projectId} '
      'uidPrefix=${uid.substring(0, uid.length < 6 ? uid.length : 6)}',
    );

    const server = GetOptions(source: Source.server);
    final propertySnapshot = await _read(
      'owned-properties query',
      () => _db
          .collection('Properties')
          .where('owner_id', isEqualTo: uid)
          .get(server),
    );
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }

    final roomSnapshots = await Future.wait(
      propertySnapshot.docs.map(
        (property) => _read(
          'rooms query',
          () => _db
              .collection('Rooms')
              .where('property_id', isEqualTo: property.id)
              .get(server),
        ),
      ),
    );
    final rooms = roomSnapshots.expand((snapshot) => snapshot.docs).toList();
    final occupied = rooms
        .where((room) => room.data()['room_status'] == 'OCCUPIED')
        .length;
    final vacant = rooms
        .where((room) => room.data()['room_status'] == 'AVAILABLE')
        .length;

    final invoiceSnapshots = <QuerySnapshot<Map<String, dynamic>>>[];
    for (var offset = 0; offset < rooms.length; offset += 10) {
      final roomBatch = rooms.skip(offset).take(10);
      invoiceSnapshots.addAll(
        await Future.wait(
          roomBatch.map(
            (room) => _read(
              'room-scoped invoices query',
              () => _db
                  .collection('Invoices')
                  .where('owner_id', isEqualTo: uid)
                  .where('room_id', isEqualTo: room.id)
                  .get(server),
            ),
          ),
        ),
      );
    }
    final invoiceDocuments = invoiceSnapshots
        .expand((snapshot) => snapshot.docs)
        .toList(growable: false);
    final contractSnapshots = <QuerySnapshot<Map<String, dynamic>>>[];
    for (var offset = 0; offset < rooms.length; offset += 10) {
      final roomBatch = rooms.skip(offset).take(10);
      contractSnapshots.addAll(
        await Future.wait(
          roomBatch.map(
            (room) => _read(
              'room-scoped contracts query',
              () => _db
                  .collection('Contracts')
                  .where('owner_id', isEqualTo: uid)
                  .where('room_id', isEqualTo: room.id)
                  .get(server),
            ),
          ),
        ),
      );
    }
    final contractDocuments = contractSnapshots
        .expand((snapshot) => snapshot.docs)
        .toList(growable: false);

    final now = DateTime.now();
    final monthStarts = List.generate(7, (index) {
      final distance = 6 - index;
      return DateTime(now.year, now.month - distance);
    });
    final revenueByMonth = <String, int>{
      for (final month in monthStarts) _monthKey(month): 0,
    };
    var totalRevenue = 0;
    var unpaidCount = 0;
    var unpaidTotal = 0;

    for (final document in invoiceDocuments) {
      final data = document.data();
      if (data['invoice_status'] == 'DRAFT') continue;
      final paid = _amount(data['paid_amount']);
      totalRevenue += paid;
      final issuedMonth = _invoiceMonth(data);
      if (issuedMonth != null && revenueByMonth.containsKey(issuedMonth)) {
        revenueByMonth[issuedMonth] = revenueByMonth[issuedMonth]! + paid;
      }
      if (data['invoice_status'] == 'CANCELLED') continue;
      final remaining = _amount(data['remaining_amount']);
      if (remaining > 0) {
        unpaidCount++;
        unpaidTotal += remaining;
      }
    }

    final monthlyRevenue = revenueByMonth[_monthKey(monthStarts.last)] ?? 0;
    final previousRevenue = revenueByMonth[_monthKey(monthStarts[5])] ?? 0;
    final growth = previousRevenue == 0
        ? (monthlyRevenue == 0 ? 0.0 : 100.0)
        : (monthlyRevenue - previousRevenue) * 100 / previousRevenue;

    final today = DateTime(now.year, now.month, now.day);
    final expiring = contractDocuments.where((document) {
      final data = document.data();
      final endDate = _date(data['end_date']);
      return data['contract_status'] == 'ACTIVE' &&
          endDate != null &&
          !endDate.isBefore(today) &&
          !endDate.isAfter(today.add(const Duration(days: 30)));
    }).length;

    final tasks = <OwnerTask>[];
    if (unpaidCount > 0) {
      tasks.add(
        OwnerTask(
          kind: OwnerTaskKind.unpaidInvoices,
          title: 'Hóa đơn chưa thanh toán',
          summary: '$unpaidCount hóa đơn  ·  Tổng ${formatVnd(unpaidTotal)}',
          count: unpaidCount,
          status: 'Cần xử lý',
        ),
      );
    }
    if (vacant > 0) {
      tasks.add(
        OwnerTask(
          kind: OwnerTaskKind.vacantRooms,
          title: 'Phòng trống',
          summary: '$vacant phòng cần tạo hợp đồng',
          count: vacant,
          status: 'Tạo hợp đồng',
        ),
      );
    }
    if (expiring > 0) {
      tasks.add(
        OwnerTask(
          kind: OwnerTaskKind.expiringContracts,
          title: 'Hợp đồng sắp hết hạn',
          summary: '$expiring hợp đồng sắp hết hạn trong 30 ngày',
          count: expiring,
          status: 'Sắp hết hạn',
        ),
      );
    }

    final userDocumentId = await _userDocumentId(uid, server);
    final unread = await _read(
      'unread-notifications query',
      () => _db
          .collection('Notifications')
          .where('recipient_user_id', isEqualTo: userDocumentId)
          .where('is_read', isEqualTo: false)
          .get(server),
    );

    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    return OwnerDashboardSnapshot(
      propertyCount: propertySnapshot.size,
      roomCount: rooms.length,
      occupiedRoomCount: occupied,
      vacantRoomCount: vacant,
      monthlyRevenueVnd: monthlyRevenue,
      totalRevenueVnd: totalRevenue,
      growthPercent: growth,
      revenueTrendVnd: List.unmodifiable(
        monthStarts.map((month) => revenueByMonth[_monthKey(month)] ?? 0),
      ),
      unreadNotifications: unread.size,
      tasks: List.unmodifiable(tasks),
    );
  }

  Future<String> _userDocumentId(String uid, GetOptions server) async {
    final mapping = await _read(
      'auth UID mapping lookup',
      () => _db.collection('AuthUidMappings').doc(uid).get(server),
    );
    final id = mapping.data()?['user_document_id'];
    if (id is! String || id.isEmpty || id.contains('/')) {
      throw StateError('Không thể xác minh tài khoản Owner.');
    }
    return id;
  }

  static int _amount(Object? value) =>
      value is num && value >= 0 ? value.toInt() : 0;

  Future<T> _read<T>(String label, Future<T> Function() operation) async {
    try {
      return await operation();
    } on FirebaseException catch (error) {
      debugPrint('Owner dashboard $label failed: ${error.code}');
      rethrow;
    }
  }

  static DateTime? _date(Object? value) => switch (value) {
    Timestamp timestamp => timestamp.toDate(),
    DateTime date => date,
    _ => null,
  };

  static String? _invoiceMonth(Map<String, dynamic> data) {
    final period = data['billing_period'];
    if (period is String) {
      final match = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(period);
      if (match != null) {
        final month = int.tryParse(match.group(1)!);
        final year = int.tryParse(match.group(2)!);
        if (month != null && month >= 1 && month <= 12 && year != null) {
          return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
        }
      }
    }
    final issuedAt = _date(data['issued_at']) ?? _date(data['created_at']);
    return issuedAt == null ? null : _monthKey(issuedAt);
  }

  static String _monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
}
