import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/tenant_active_contract.dart';
import '../../domain/repositories/tenant_contract_repository.dart';
import '../models/tenant_contract_model.dart';

class FirestoreTenantContractRepository implements TenantContractRepository {
  FirestoreTenantContractRepository(this._db);
  final FirebaseFirestore _db;

  @override
  Future<TenantActiveContract?> getActiveContract(String userDocumentId) async {
    final contracts = await getActiveContracts(userDocumentId);
    return contracts.isEmpty ? null : contracts.first;
  }

  @override
  Future<List<TenantActiveContract>> getActiveContracts(
    String userDocumentId,
  ) async => (await getContracts(userDocumentId)).contracts
      .where(
        (contract) => contract.contractStatus == TenantContractStatus.active,
      )
      .toList();

  @override
  Future<TenantContractsOverview> getContracts(String userDocumentId) async {
    final profiles = await _db
        .collection('Tenants')
        .where('user_id', isEqualTo: userDocumentId)
        .where('link_status', isEqualTo: 'LINKED')
        .get(const GetOptions(source: Source.server));
    final contracts =
        <({String id, Map<String, dynamic> data, String tenantName})>[];
    for (final profile in profiles.docs) {
      final tenantName = profile.data()['full_name'] as String;
      final ownerId = profile.data()['owner_id'] as String;
      final rows = await _db
          .collection('Contracts')
          .where('tenant_id', isEqualTo: profile.id)
          .where('owner_id', isEqualTo: ownerId)
          .get(const GetOptions(source: Source.server));
      contracts.addAll(
        rows.docs.map(
          (doc) => (id: doc.id, data: doc.data(), tenantName: tenantName),
        ),
      );
    }
    contracts.sort((a, b) {
      final aDate =
          (a.data['created_at'] as Timestamp?)?.toDate() ?? DateTime(1970);
      final bDate =
          (b.data['created_at'] as Timestamp?)?.toDate() ?? DateTime(1970);
      return bDate.compareTo(aDate);
    });
    final result = contracts.map((selected) {
      final data = selected.data;
      return TenantContractModel.fromMap(
        data,
        contractId: selected.id,
        tenantName: selected.tenantName,
        createdByName: 'Chưa có quyền xem',
        roomCode: 'Chưa có quyền xem',
        propertyName: 'Chưa có quyền xem nhà trọ',
        address: 'Chưa có quyền xem địa chỉ',
        photoAsset: '',
      );
    }).toList();
    return TenantContractsOverview(
      hasLinkedProfile: profiles.docs.isNotEmpty,
      contracts: result,
    );
  }
}
