/// Permission groups an Owner can grant (`AssignmentPermissions`).
enum ManagerPermission {
  rooms('Quản lý phòng', 'Xem và cập nhật trạng thái phòng'),
  tenants('Quản lý người thuê', 'Xem, thêm, sửa thông tin người thuê'),
  contracts('Quản lý hợp đồng', 'Xem và quản lý hợp đồng thuê'),
  bills('Quản lý hóa đơn', 'Tạo, cập nhật và theo dõi hóa đơn'),
  maintenance('Xử lý yêu cầu sửa chữa', 'Tiếp nhận và cập nhật tiến độ'),
  revenue('Xem doanh thu', 'Xem thống kê doanh thu của nhà trọ'),
  services('Quản lý dịch vụ', 'Tạo và áp dụng dịch vụ cho phòng được giao'),
  utilityReadings(
    'Ghi chỉ số điện nước',
    'Ghi nhận và điều chỉnh chỉ số của phòng được giao',
  );

  const ManagerPermission(this.title, this.summary);

  final String title;
  final String summary;
}

enum ManagerStatus {
  /// Assigned but the login account has not been created yet.
  pending('Chờ kích hoạt'),
  active('Đang hoạt động'),
  suspended('Tạm khóa'),
  revoked('Đã thu hồi');

  const ManagerStatus(this.label);

  final String label;
}

class ManagerAssignment {
  const ManagerAssignment({
    required this.id,
    required this.ownerId,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.propertyId,
    this.propertyIds = const {},
    required this.permissions,
    required this.status,
    required this.createdAt,
    this.isInvitation = false,
    this.activationCode,
  });

  final String id;
  final String ownerId;
  final String fullName;
  final String email;
  final String phone;

  /// `propertyId` is retained as the primary-property compatibility field.
  final String propertyId;
  final Set<String> propertyIds;
  final Set<ManagerPermission> permissions;
  final ManagerStatus status;
  final DateTime createdAt;

  /// True when this record is still a ManagerInvitation awaiting activation.
  final bool isInvitation;

  /// Returned once after invitation creation; never persisted in Firestore.
  final String? activationCode;

  Set<String> get assignedPropertyIds =>
      propertyIds.isEmpty && propertyId.isNotEmpty ? {propertyId} : propertyIds;

  /// A suspended or pending manager holds no effective access.
  bool can(ManagerPermission permission, String forPropertyId) =>
      status == ManagerStatus.active &&
      assignedPropertyIds.contains(forPropertyId) &&
      permissions.contains(permission);

  ManagerAssignment copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? propertyId,
    Set<String>? propertyIds,
    Set<ManagerPermission>? permissions,
    ManagerStatus? status,
    String? activationCode,
  }) {
    final nextPropertyIds =
        propertyIds ?? (propertyId == null ? this.propertyIds : {propertyId});
    return ManagerAssignment(
      id: id,
      ownerId: ownerId,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      propertyId: propertyId ?? nextPropertyIds.firstOrNull ?? this.propertyId,
      propertyIds: nextPropertyIds,
      permissions: permissions ?? this.permissions,
      status: status ?? this.status,
      createdAt: createdAt,
      isInvitation: isInvitation,
      activationCode: activationCode ?? this.activationCode,
    );
  }
}

class ManagerProperty {
  const ManagerProperty({required this.id, required this.name});

  final String id;
  final String name;
}

class ManagerDirectory {
  const ManagerDirectory({required this.managers, required this.properties});

  final List<ManagerAssignment> managers;
  final List<ManagerProperty> properties;

  String propertyName(String id) {
    for (final property in properties) {
      if (property.id == id) return property.name;
    }
    return 'Nhà trọ đã xóa';
  }

  String propertyNames(ManagerAssignment manager) =>
      manager.assignedPropertyIds.isEmpty
      ? 'Chưa phân công nhà trọ'
      : manager.assignedPropertyIds.map(propertyName).join(', ');
}

class ManagerDraft {
  const ManagerDraft({
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.propertyId,
    this.propertyIds = const {},
    this.permissions = const {},
  });

  final String fullName;
  final String email;
  final String phone;
  final String? propertyId;
  final Set<String> propertyIds;
  final Set<ManagerPermission> permissions;

  Set<String> get assignedPropertyIds =>
      propertyIds.isEmpty && propertyId != null && propertyId!.isNotEmpty
      ? {propertyId!}
      : propertyIds;

  ManagerDraft copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? propertyId,
    Set<String>? propertyIds,
    Set<ManagerPermission>? permissions,
  }) => ManagerDraft(
    fullName: fullName ?? this.fullName,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    propertyId: propertyId ?? this.propertyId,
    propertyIds: propertyIds ?? this.propertyIds,
    permissions: permissions ?? this.permissions,
  );
}

class ManagerException implements Exception {
  const ManagerException(this.message);

  final String message;

  @override
  String toString() => message;
}
