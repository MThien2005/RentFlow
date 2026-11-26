import 'package:flutter/material.dart';

import '../../../../auth/presentation/widgets/rentflow_logo.dart';

class TenantDashboardHeader extends StatelessWidget {
  const TenantDashboardHeader({
    required this.name,
    required this.unreadNotifications,
    required this.onNotifications,
    required this.onAccount,
    super.key,
  });

  final String name;
  final int unreadNotifications;
  final VoidCallback onNotifications;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return TenantBanner(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14 + MediaQuery.viewPaddingOf(context).top,
          20,
          30,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: RentFlowLogo(size: 44, lightOnDark: dark),
                  ),
                ),
                const Spacer(),
                _CircleButton(
                  tooltip: 'Thông báo',
                  onTap: onNotifications,
                  child: Badge(
                    isLabelVisible: unreadNotifications > 0,
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                ),
                const SizedBox(width: 10),
                Tooltip(
                  message: 'Tài khoản',
                  child: InkResponse(
                    onTap: onAccount,
                    radius: 26,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF2878F0), Color(0xFF16C7C2)],
                        ),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            FractionallySizedBox(
              widthFactor: .62,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chào mừng! 👋',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Chúc bạn có trải nghiệm tuyệt vời cùng RentFlow!',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared sky/night banner (gradient, building photo and wave) for Tenant pages.
class TenantBanner extends StatelessWidget {
  const TenantBanner({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [const Color(0xFF0B1B3A), theme.scaffoldBackgroundColor]
              : const [Color(0xFFDCEBFF), Color(0xFFF4F8FF)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -70,
            bottom: 0,
            width: 340,
            height: 200,
            child: ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.white, Colors.white],
                stops: [0, .2, 1],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Colors.transparent, Colors.white, Colors.white],
                  stops: [0, .4, .75],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: Image.asset(
                  dark
                      ? 'assets/images/tenant_building_night.png'
                      : 'assets/images/tenant_building_day.png',
                  fit: BoxFit.cover,
                  alignment: Alignment.centerRight,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          if (dark)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 40,
              child: CustomPaint(
                painter: _WavePainter(theme.scaffoldBackgroundColor),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surface.withValues(alpha: .7),
        shape: CircleBorder(side: BorderSide(color: colors.outlineVariant)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.base);

  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    Path wave(double top, double amp) => Path()
      ..moveTo(0, size.height)
      ..lineTo(0, top + amp)
      ..cubicTo(
        size.width * .3,
        top - amp,
        size.width * .6,
        top + amp * 2,
        size.width,
        top - amp,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      wave(size.height * .35, 10),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x552878F0), Color(0xAA16C7C2)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(wave(size.height * .6, 8), Paint()..color = base);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
