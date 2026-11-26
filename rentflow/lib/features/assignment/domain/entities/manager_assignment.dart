/// Permission groups an Owner can grant (`AssignmentPermissions`).
enum ManagerPermission {
  rooms('Quản lý phòng', 'Xem và cập nhật trạng thái phòng'),
  tenants('Quản lý người thuê', 'Xem, thêm, sửa thông tin người thuê'),
  contracts('Quản lý hợp đồng', 'Xem và quản lý hợp đồng thuê'),
  bills('Quản lý hóa đơn', 'Tạo, cập nhật và theo dõi hóa đơn'),
  maintenance('Xử lý yêu cầu sửa chữa', 'Tiếp nhận và cập nhật tiến độ'),
  revenue('Xem doanh thu', 'Xem thống kê doanh thu của nhà trọ');

  const ManagerPermission(this.title, this.summary);

  final String title;
  final String summary;
}

enum ManagerStatus {
  /// Assigned but the login account has not been created yet.
  pending('Chờ kích hoạt'),
  active('Đang hoạt động'),
  suspended('Tạm khóa');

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
    required this.permissions,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String ownerId;
  final String fullName;
  final String email;
  final String phone;
  final String propertyId;
  final Set<ManagerPermission> permissions;
  final ManagerStatus status;
  final DateTime createdAt;

  /// A suspended or pending manager holds no effective access.
  bool can(ManagerPermission permission, String forPropertyId) =>
      status == ManagerStatus.active &&
      forPropertyId == propertyId &&
      permissions.contains(permission);

  ManagerAssignment copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? propertyId,
    Set<ManagerPermission>? permissions,
    ManagerStatus? status,
  }) => ManagerAssignment(
    id: id,
    ownerId: ownerId,
    fullName: fullName ?? this.fullName,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    propertyId: propertyId ?? this.propertyId,
    permissions: permissions ?? this.permissions,
    status: status ?? this.status,
    createdAt: createdAt,
  );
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
}

class ManagerDraft {
  const ManagerDraft({
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.propertyId,
    this.permissions = const {},
  });

  final String fullName;
  final String email;
  final String phone;
  final String? propertyId;
  final Set<ManagerPermission> permissions;

  ManagerDraft copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? propertyId,
    Set<ManagerPermission>? permissions,
  }) => ManagerDraft(
    fullName: fullName ?? this.fullName,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    propertyId: propertyId ?? this.propertyId,
    permissions: permissions ?? this.permissions,
  );
}

class ManagerException implements Exception {
  const ManagerException(this.message);

  final String message;

  @override
  String toString() => message;
}
