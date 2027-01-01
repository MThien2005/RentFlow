import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/tenant_dashboard.dart';
import '../../domain/repositories/tenant_dashboard_repository.dart';

class FirestoreTenantDashboardRepository implements TenantDashboardRepository {
  FirestoreTenantDashboardRepository(this._db);
  final FirebaseFirestore _db;
  static const _server = GetOptions(source: Source.server);

  @override
  Future<TenantDashboard?> getDashboard(String userDocumentId) async {
    final dashboards = await getDashboards(userDocumentId);
    return dashboards.isEmpty ? null : dashboards.first;
  }

  @override
  Future<List<TenantDashboard>> getDashboards(String userDocumentId) async {
    final profiles = await _db
        .collection('Tenants')
        .where('user_id', isEqualTo: userDocumentId)
        .where('link_status', isEqualTo: 'LINKED')
        .get(_server);
    final activeContracts =
        <
          ({
            String id,
            String tenantId,
            String tenantName,
            Map<String, dynamic> data,
            DateTime startDate,
            DateTime endDate,
            DateTime createdAt,
          })
        >[];
    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);

    for (final profile in profiles.docs) {
      final profileData = profile.data();
      final ownerId = profileData['owner_id'];
      if (profileData['tenant_id'] != profile.id ||
          profileData['user_id'] != userDocumentId ||
          profileData['link_status'] != 'LINKED' ||
          ownerId is! String ||
          ownerId.isEmpty ||
          profileData['full_name'] is! String) {
        continue;
      }
      final contracts = await _db
          .collection('Contracts')
          .where('tenant_id', isEqualTo: profile.id)
          .where('owner_id', isEqualTo: ownerId)
          .get(_server);
      for (final contract in contracts.docs) {
        final data = contract.data();
        final startDate =
            _date(data['move_in_date']) ?? _date(data['start_date']);
        final endDate = _date(data['end_date']);
        final createdAt = _date(data['created_at']) ?? startDate;
        if (data['owner_id'] != ownerId ||
            data['tenant_id'] != profile.id ||
            data['representative_tenant_id'] != profile.id ||
            data['contract_status'] != 'ACTIVE' ||
            data['room_id'] is! String ||
            (data['room_id'] as String).isEmpty ||
            data['property_id'] is! String ||
            (data['property_id'] as String).isEmpty ||
            startDate == null ||
            endDate == null ||
            createdAt == null ||
            startDate.isAfter(today) ||
            endDate.isBefore(startOfToday)) {
          continue;
        }
        activeContracts.add((
          id: contract.id,
          tenantId: profile.id,
          tenantName: profileData['full_name'] as String,
          data: data,
          startDate: startDate,
          endDate: endDate,
          createdAt: createdAt,
        ));
      }
    }

    if (activeContracts.isEmpty) return const [];
    activeContracts.sort((a, b) {
      final byStart = b.startDate.compareTo(a.startDate);
      return byStart != 0 ? byStart : b.createdAt.compareTo(a.createdAt);
    });
    return List.unmodifiable(
      activeContracts.map((selected) {
        final data = selected.data;
        final roomId = data['room_id'] as String;
        final propertyId = data['property_id'] as String;
        final roomNumber = _firstNonEmpty([
          data['room_number_snapshot'],
          data['room_code'],
          data['room_number'],
        ]);
        final propertyName = _firstNonEmpty([
          data['property_name_snapshot'],
          data['property_name'],
        ]);
        final propertyAddress = _firstNonEmpty([
          data['property_address_snapshot'],
          data['property_address'],
        ]);

        return TenantDashboard(
          property: TenantProperty(
            id: propertyId,
            name: propertyName,
            address: propertyAddress,
          ),
          room: TenantRoom(
            id: roomId,
            propertyId: propertyId,
            number: roomNumber,
            photoAsset: null,
          ),
          contract: TenantContract(
            id: selected.id,
            code:
                _firstNonEmpty([
                  data['contract_code'],
                  data['contract_number'],
                ]) ??
                selected.id,
            tenantId: selected.tenantId,
            roomId: roomId,
            startDate: selected.startDate,
            endDate: selected.endDate,
          ),
          invoice: null,
          unreadNotifications: 0,
        );
      }),
    );
  }

  @override
  Future<bool> hasLinkedProfile(String userDocumentId) async {
    final result = await _db
        .collection('Tenants')
        .where('user_id', isEqualTo: userDocumentId)
        .where('link_status', isEqualTo: 'LINKED')
        .limit(1)
        .get(_server);
    return result.docs.isNotEmpty;
  }

  static DateTime? _date(Object? value) => switch (value) {
    Timestamp timestamp => timestamp.toDate(),
    DateTime date => date,
    _ => null,
  };

  static String? _firstNonEmpty(List<Object?> values) {
    for (final value in values) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }
}
