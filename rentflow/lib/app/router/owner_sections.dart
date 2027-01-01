import 'package:flutter/material.dart';

import 'app_routes.dart';

class OwnerSection {
  const OwnerSection({
    required this.route,
    required this.title,
    required this.description,
    required this.icon,
    this.isDirectory = false,
  });

  final String route;
  final String title;
  final String description;
  final IconData icon;
  final bool isDirectory;
}

class OwnerSectionGroup {
  const OwnerSectionGroup({required this.title, required this.sections});

  final String title;
  final List<OwnerSection> sections;
}

abstract final class OwnerSections {
  static const houses = OwnerSection(
    route: AppRoutes.houses,
    title: 'Nhà trọ',
    description: 'Quản lý danh sách và thông tin các nhà trọ của bạn.',
    icon: Icons.apartment_rounded,
  );
  static const rooms = OwnerSection(
    route: AppRoutes.rooms,
    title: 'Phòng',
    description: 'Danh sách phòng, tình trạng thuê và thông tin liên quan.',
    icon: Icons.bed_rounded,
  );
  static const services = OwnerSection(
    route: AppRoutes.services,
    title: 'Dịch vụ',
    description: 'Quản lý dịch vụ tính phí và phạm vi áp dụng cho phòng thuê.',
    icon: Icons.tune_rounded,
  );
  static const tenants = OwnerSection(
    route: AppRoutes.tenants,
    title: 'Người thuê',
    description: 'Hồ sơ người thuê sẽ được quản lý tại đây.',
    icon: Icons.groups_rounded,
  );
  static const managers = OwnerSection(
    route: AppRoutes.managers,
    title: 'Quản lý viên',
    description: 'Phân công nhà trọ và quản lý quyền hạn của quản lý viên.',
    icon: Icons.manage_accounts_outlined,
  );
  static const contracts = OwnerSection(
    route: AppRoutes.contracts,
    title: 'Hợp đồng',
    description: 'Theo dõi hợp đồng và các mốc sắp hết hạn.',
    icon: Icons.description_outlined,
  );
  static const bills = OwnerSection(
    route: AppRoutes.bills,
    title: 'Hóa đơn',
    description: 'Quản lý hóa đơn và trạng thái thanh toán.',
    icon: Icons.receipt_long_outlined,
  );
  static const revenue = OwnerSection(
    route: AppRoutes.revenue,
    title: 'Doanh thu',
    description: 'Báo cáo doanh thu sẽ hiển thị tại đây.',
    icon: Icons.bar_chart_rounded,
  );
  static const maintenance = OwnerSection(
    route: AppRoutes.maintenance,
    title: 'Sửa chữa',
    description: 'Theo dõi yêu cầu bảo trì và tiến độ xử lý.',
    icon: Icons.build_outlined,
  );
  static const notifications = OwnerSection(
    route: AppRoutes.notifications,
    title: 'Thông báo',
    description: 'Thông báo mới sẽ được tập hợp tại đây.',
    icon: Icons.notifications_none_rounded,
  );
  static const profile = OwnerSection(
    route: AppRoutes.profile,
    title: 'Tài khoản',
    description: 'Thông tin hồ sơ và vai trò đăng nhập.',
    icon: Icons.person_outline_rounded,
  );
  static const tasks = OwnerSection(
    route: AppRoutes.tasks,
    title: 'Công việc cần xử lý',
    description: 'Các việc cần ưu tiên được tóm tắt trên trang chủ.',
    icon: Icons.task_alt_rounded,
  );
  static const more = OwnerSection(
    route: AppRoutes.more,
    title: 'Chức năng khác',
    description: 'Mở nhanh các khu vực quản lý của RentFlow.',
    icon: Icons.grid_view_rounded,
    isDirectory: true,
  );

  static const management = <OwnerSection>[
    houses,
    rooms,
    tenants,
    contracts,
    bills,
    revenue,
    maintenance,
    more,
  ];

  static const directoryGroups = <OwnerSectionGroup>[
    OwnerSectionGroup(
      title: 'Vận hành',
      sections: <OwnerSection>[tenants, contracts, maintenance],
    ),
    OwnerSectionGroup(title: 'Tài chính', sections: <OwnerSection>[bills]),
    OwnerSectionGroup(title: 'Nhân sự', sections: <OwnerSection>[managers]),
  ];

  static const taskLinks = <OwnerSection>[bills, maintenance, contracts];

  static const byRoute = <String, OwnerSection>{
    AppRoutes.houses: houses,
    AppRoutes.rooms: rooms,
    AppRoutes.services: services,
    AppRoutes.tenants: tenants,
    AppRoutes.managers: managers,
    AppRoutes.contracts: contracts,
    AppRoutes.bills: bills,
    AppRoutes.revenue: revenue,
    AppRoutes.maintenance: maintenance,
    AppRoutes.notifications: notifications,
    AppRoutes.profile: profile,
    AppRoutes.tasks: tasks,
    AppRoutes.more: more,
  };
}
