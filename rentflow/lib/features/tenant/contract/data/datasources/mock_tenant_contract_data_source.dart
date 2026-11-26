/// Mock rows shaped like the Firestore `Contracts` collection plus the related
/// documents needed to resolve display names. Replace with Firestore later.
class MockTenantContractDataSource {
  static final List<Map<String, dynamic>> contracts = [
    {
      'contract_id': 'HD0018',
      'contract_status': 'ACTIVE',
      'representative_tenant_id': 'demo-tenant',
      'room_id': 'tenant-room-a302',
      'move_in_date': DateTime(2026),
      'end_date': DateTime(2026, 12, 31),
      'move_out_date': null,
      'monthly_rent': 4500000,
      'deposit_amount': 4500000,
      'signed_at': DateTime(2025, 12, 28),
      'created_by': 'demo-owner',
      'created_at': DateTime(2025, 12, 28),
      'note': 'Hợp đồng dữ liệu mẫu của RentFlow',
    },
    {
      'contract_id': 'HD0007',
      'contract_status': 'ENDED',
      'representative_tenant_id': 'demo-tenant',
      'room_id': 'tenant-room-a302',
      'move_in_date': DateTime(2024),
      'end_date': DateTime(2024, 12, 31),
      'move_out_date': DateTime(2024, 12, 30),
      'monthly_rent': 4200000,
      'deposit_amount': 4200000,
      'signed_at': DateTime(2023, 12, 20),
      'created_by': 'demo-owner',
      'created_at': DateTime(2023, 12, 20),
      'note': null,
    },
  ];

  static const tenantNames = {'demo-tenant': 'Nguyễn Văn A'};
  static const userNames = {'demo-owner': 'Chủ sở hữu'};
  static const rooms = {
    'tenant-room-a302': {
      'room_code': 'A302',
      'property_name': 'Nhà trọ An Phúc',
      'address': '123 Lê Lợi, P. Hòa Bình, Q. Ninh Kiều',
      'photo': 'assets/images/room_sample.png',
    },
  };

  Future<List<Map<String, dynamic>>> contractsOfTenant(String tenantId) async =>
      contracts
          .where((doc) => doc['representative_tenant_id'] == tenantId)
          .toList();
}
