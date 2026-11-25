import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../auth/domain/entities/auth_user.dart';
import '../../../auth/presentation/widgets/rentflow_logo.dart';

class OwnerDashboardHeader extends StatelessWidget {
  const OwnerDashboardHeader({
    required this.user,
    required this.notificationCount,
    required this.onNotifications,
    required this.onProfile,
    super.key,
  });

  final AuthUser user;
  final int notificationCount;
  final VoidCallback onNotifications;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;

    return SizedBox(
      height: 216 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            isDark
                ? 'assets/images/rentflow_login_hero.png'
                : 'assets/images/rentflow_login_hero_day.png',
            fit: BoxFit.cover,
            alignment: const Alignment(.52, -.16),
            errorBuilder: (context, error, stackTrace) =>
                ColoredBox(color: theme.scaffoldBackgroundColor),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: isDark
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: [0, .38, .76, 1],
                      colors: [
                        Color(0xEA050B14),
                        Color(0xB8050B14),
                        Color(0x65050B14),
                        Color(0xFF050B14),
                      ],
                    )
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .48, .76, 1],
                      colors: [
                        Colors.transparent,
                        Colors.transparent,
                        theme.scaffoldBackgroundColor.withValues(alpha: .58),
                        theme.scaffoldBackgroundColor,
                      ],
                    ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      RentFlowLogo(size: isDark ? 56 : 72, lightOnDark: isDark),
                      const Spacer(),
                      _HeaderAction(
                        tooltip: 'Thông báo',
                        onPressed: onNotifications,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              size: 24,
                            ),
                            if (notificationCount > 0)
                              Positioned(
                                right: -5,
                                top: -5,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 18,
                                    minHeight: 18,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFEF4350),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      notificationCount > 9
                                          ? '9+'
                                          : '$notificationCount',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Semantics(
                        button: true,
                        label: 'Tài khoản',
                        child: Material(
                          color: const Color(0xFF2F75C9),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onProfile,
                            child: const SizedBox.square(
                              dimension: 48,
                              child: Icon(
                                Icons.person_rounded,
                                color: Color(0xFFEAF3FF),
                                size: 29,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Xin chào,',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: isDark
                          ? const Color(0xFFDCE8F8)
                          : RentFlowPalette.deepBlueOnLightImage,
                      fontWeight: isDark ? FontWeight.w500 : FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${user.displayName}!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontFamily: RentFlowTypography.display,
                      color: isDark
                          ? theme.colorScheme.onSurface
                          : RentFlowPalette.accent,
                      fontWeight: isDark ? FontWeight.w700 : FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(
                      'Quản lý nhà trọ của bạn dễ dàng và hiệu quả hơn.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: isDark
                            ? const Color(0xFFD0DCEE)
                            : RentFlowPalette.deepBlueOnLightImage,
                        fontWeight: isDark ? null : FontWeight.w600,
                        height: 1.32,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: .92),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(dimension: 48, child: Center(child: child)),
        ),
      ),
    );
  }
}
