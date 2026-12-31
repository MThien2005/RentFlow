import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';

class OtherFunctionsPage extends StatelessWidget {
  const OtherFunctionsPage({
    this.managerMode = false,
    this.managerPermissions = const {},
    this.bottomNavigation,
    super.key,
  });

  final bool managerMode;
  final Set<String> managerPermissions;
  final Widget? bottomNavigation;

  bool get _isManager => managerMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isIOS = theme.platform == TargetPlatform.iOS;
    final groups = _groups();
    final content = ListView(
      key: const ValueKey('other-functions-list'),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        for (final group in groups) ...[
          _FunctionGroup(group: group, isIOS: isIOS),
          const SizedBox(height: 20),
        ],
        _LogoutButton(onPressed: () => _confirmSignOut(context)),
      ],
    );

    if (isIOS) {
      return CupertinoTheme(
        data: CupertinoThemeData(
          brightness: theme.brightness,
          primaryColor: colors.primary,
        ),
        child: CupertinoPageScaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          navigationBar: CupertinoNavigationBar(
            middle: const Text('Chức năng khác'),
            backgroundColor: colors.surface.withValues(alpha: .96),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            leading: CupertinoNavigationBarBackButton(
              color: colors.onSurface,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          child: SafeArea(
            // CupertinoPageScaffold paints the body behind its translucent
            // navigation bar. Keep the scroll content below the top inset so
            // its first group does not start underneath the title bar.
            top: true,
            child: bottomNavigation != null
                ? Column(
                    children: [
                      Expanded(child: content),
                      bottomNavigation!,
                    ],
                  )
                : content,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        title: const Text('Chức năng khác'),
        leading: IconButton(
          tooltip: 'Quay lại',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(child: content),
      bottomNavigationBar: bottomNavigation,
    );
  }

  List<_FunctionGroupData> _groups() {
    final operations = <_FunctionItemData>[
      _item(
        'Dịch vụ',
        'Quản lý dịch vụ và đơn giá áp dụng',
        Icons.bolt_rounded,
        AppRoutes.services,
        iconColor: const Color(0xFFFFC344),
        managerRoute: AppRoutes.managerServices,
        permission: 'services',
      ),
      _item(
        'Ghi chỉ số điện nước',
        'Ghi nhận chỉ số điện, nước theo kỳ',
        Icons.water_drop_rounded,
        AppRoutes.rooms,
        iconColor: const Color(0xFF4AA5FF),
        managerRoute: AppRoutes.managerRooms,
        permission: 'utilityReadings',
      ),
      _item(
        'Hóa đơn',
        'Tạo, quản lý và theo dõi hóa đơn',
        Icons.receipt_long_rounded,
        AppRoutes.bills,
        iconColor: const Color(0xFFB18CFF),
        managerRoute: AppRoutes.managerBills,
        permission: 'bills',
      ),
      _item(
        'Yêu cầu sửa chữa',
        'Xử lý yêu cầu từ người thuê',
        Icons.build_rounded,
        AppRoutes.maintenance,
        iconColor: const Color(0xFFFFA34E),
        managerRoute: AppRoutes.managerMaintenance,
        permission: 'maintenance',
      ),
    ];
    final groups = <_FunctionGroupData>[
      _FunctionGroupData('Quản lý vận hành', Icons.layers_rounded, operations),
    ];

    if (!_isManager) {
      groups.add(
        _FunctionGroupData('Quản lý nhân sự', Icons.people_alt_rounded, [
          _item(
            'Nhân viên',
            'Quản lý tài khoản nhân viên',
            Icons.groups_rounded,
            AppRoutes.managers,
            iconColor: const Color(0xFF38C99A),
          ),
          _item(
            'Phân công & phân quyền',
            'Phân công nhà trọ và thiết lập quyền',
            Icons.admin_panel_settings_rounded,
            AppRoutes.managers,
            iconColor: const Color(0xFF4AA5FF),
          ),
        ]),
      );
      groups.add(
        _FunctionGroupData('Thống kê & báo cáo', Icons.bar_chart_rounded, [
          _item(
            'Doanh thu',
            'Thống kê doanh thu theo kỳ',
            Icons.stacked_bar_chart_rounded,
            AppRoutes.revenue,
            iconColor: const Color(0xFFAA82FF),
          ),
          _comingSoon(
            'Chi phí',
            'Quản lý và thống kê các khoản chi',
            Icons.payments_rounded,
            const Color(0xFFEC8096),
          ),
          _comingSoon(
            'Lợi nhuận',
            'Tổng hợp lợi nhuận từ hoạt động cho thuê',
            Icons.trending_up_rounded,
            const Color(0xFF38C99A),
          ),
        ]),
      );
    } else if (managerPermissions.contains('revenue')) {
      groups.add(
        _FunctionGroupData('Thống kê & báo cáo', Icons.bar_chart_rounded, [
          _item(
            'Doanh thu',
            'Thống kê doanh thu theo kỳ',
            Icons.stacked_bar_chart_rounded,
            AppRoutes.managerHome,
            iconColor: const Color(0xFFAA82FF),
            managerRoute: AppRoutes.managerHome,
            permission: 'revenue',
          ),
        ]),
      );
    }

    if (!_isManager) {
      groups.add(
        _FunctionGroupData('Thanh toán', Icons.account_balance_wallet_rounded, [
          _item(
            'Thiết lập thanh toán online',
            'Cấu hình phương thức nhận tiền thuê',
            Icons.credit_card_rounded,
            AppRoutes.paymentSetup,
            iconColor: const Color(0xFF38C99A),
          ),
        ]),
      );
      groups.add(
        _FunctionGroupData('Hồ sơ & tài liệu', Icons.folder_copy_rounded, [
          _item(
            'Tải lên hợp đồng',
            'Lưu trữ hợp đồng thuê đã ký',
            Icons.upload_file_rounded,
            AppRoutes.contractDocuments,
            iconColor: const Color(0xFF4AA5FF),
          ),
        ]),
      );
    }

    groups.add(
      _FunctionGroupData('Hỗ trợ & thông tin', Icons.support_agent_rounded, [
        _comingSoon(
          'Điều khoản sử dụng',
          'Xem điều khoản sử dụng RentFlow',
          Icons.description_outlined,
          const Color(0xFF4AA5FF),
        ),
        _comingSoon(
          'Trợ giúp',
          'Hướng dẫn sử dụng ứng dụng',
          Icons.help_outline_rounded,
          const Color(0xFFAA82FF),
        ),
        _comingSoon(
          'Liên hệ',
          'Thông tin liên hệ và hỗ trợ',
          Icons.contact_support_outlined,
          const Color(0xFF38C99A),
        ),
      ]),
    );

    return groups
        .map(
          (group) => group.copyWith(
            items: group.items.where((item) => _isAllowed(item)).toList(),
          ),
        )
        .where((group) => group.items.isNotEmpty)
        .toList();
  }

  bool _isAllowed(_FunctionItemData item) =>
      !_isManager ||
      item.permission == null ||
      managerPermissions.contains(item.permission);

  _FunctionItemData _item(
    String title,
    String description,
    IconData icon,
    String ownerRoute, {
    required Color iconColor,
    String? managerRoute,
    String? permission,
  }) => _FunctionItemData(
    title: title,
    description: description,
    icon: icon,
    iconColor: iconColor,
    route: _isManager ? (managerRoute ?? ownerRoute) : ownerRoute,
    permission: permission,
  );

  _FunctionItemData _comingSoon(
    String title,
    String description,
    IconData icon,
    Color iconColor,
  ) => _FunctionItemData(
    title: title,
    description: description,
    icon: icon,
    iconColor: iconColor,
    route: null,
  );

  Future<void> _confirmSignOut(BuildContext context) async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text('Bạn có chắc muốn đăng xuất khỏi RentFlow?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (shouldSignOut == true && context.mounted) {
      await context.read<AuthCubit>().signOut();
    }
  }
}

class _FunctionGroupData {
  const _FunctionGroupData(this.title, this.icon, this.items);

  final String title;
  final IconData icon;
  final List<_FunctionItemData> items;

  _FunctionGroupData copyWith({List<_FunctionItemData>? items}) =>
      _FunctionGroupData(title, icon, items ?? this.items);
}

class _FunctionItemData {
  const _FunctionItemData({
    required this.title,
    required this.description,
    required this.icon,
    required this.iconColor,
    required this.route,
    this.permission,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color iconColor;
  final String? route;
  final String? permission;
}

class _FunctionGroup extends StatelessWidget {
  const _FunctionGroup({required this.group, required this.isIOS});

  final _FunctionGroupData group;
  final bool isIOS;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 3, bottom: 10),
          child: Row(
            children: [
              Icon(group.icon, color: colors.primary, size: 23),
              const SizedBox(width: 10),
              Text(
                group.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              children: [
                for (var index = 0; index < group.items.length; index++) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant.withValues(alpha: .78),
                    ),
                  _FunctionItem(item: group.items[index], isIOS: isIOS),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FunctionItem extends StatelessWidget {
  const _FunctionItem({required this.item, required this.isIOS});

  final _FunctionItemData item;
  final bool isIOS;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final enabled = item.route != null;
    return InkWell(
      onTap: enabled
          ? () => Navigator.of(context).pushNamed(item.route!)
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: item.iconColor.withValues(
                  alpha: theme.brightness == Brightness.dark ? .17 : .10,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(item.icon, color: item.iconColor, size: 23),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                  if (!enabled) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Sắp ra mắt',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              enabled
                  ? (isIOS
                        ? CupertinoIcons.chevron_right
                        : Icons.chevron_right_rounded)
                  : Icons.lock_outline_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.logout_rounded),
      label: const Text('Đăng xuất'),
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.error,
        side: BorderSide(color: colors.error.withValues(alpha: .7)),
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
