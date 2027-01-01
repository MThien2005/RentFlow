import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/app_theme_cubit.dart';
import '../../domain/entities/auth_user.dart';
import '../bloc/auth_cubit.dart';
import '../bloc/auth_state.dart';
import '../widgets/login_form.dart';
import '../widgets/registration_pending_form.dart';
import '../widgets/rentflow_logo.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelColor = isDark
        ? RentFlowPalette.darkPanel
        : RentFlowPalette.lightPanel;
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthAuthenticated) {
          Navigator.of(context).pushNamedAndRemoveUntil(
            switch (state.user.role) {
              UserRole.tenant => AppRoutes.tenantHome,
              UserRole.manager => AppRoutes.managerHome,
              UserRole.owner => AppRoutes.ownerDashboard,
            },
            (_) => false,
          );
        } else if (state is AuthUnauthenticated && state.errorMessage != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                backgroundColor: const Color(0xFF8E2635),
                content: Text(state.errorMessage!),
              ),
            );
        }
      },
      builder: (context, authState) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: panelColor,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: panelColor,
          resizeToAvoidBottomInset: true,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final screenHeight = MediaQuery.sizeOf(context).height;
              final keepFooterAtBottom =
                  authState is AuthRegistrationPending &&
                  authState.needsVerification;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: keepFooterAtBottom
                        ? MainAxisAlignment.spaceBetween
                        : MainAxisAlignment.start,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _HeroArtwork(
                            isDark: isDark,
                            minHeight: (screenHeight * .36).clamp(240.0, 340.0),
                          ),
                          SafeArea(
                            top: false,
                            bottom: false,
                            minimum: const EdgeInsets.fromLTRB(23, 4, 23, 0),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 470,
                                ),
                                child: authState is AuthTenantPending
                                    ? const TenantLinkPending()
                                    : authState is AuthRegistrationPending
                                    ? RegistrationPendingForm(state: authState)
                                    : Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          LoginForm(
                                            isDark: isDark,
                                            isSubmitting:
                                                authState is AuthLoading,
                                            onSignIn:
                                                (username, password, role) =>
                                                    context
                                                        .read<AuthCubit>()
                                                        .signIn(
                                                          username,
                                                          password,
                                                          role,
                                                        ),
                                            onAuthIntent: (intent) =>
                                                _showAuthUnavailable(
                                                  context,
                                                  intent,
                                                ),
                                            onRegister:
                                                context
                                                    .read<AuthCubit>()
                                                    .supportsSession
                                                ? (
                                                    name,
                                                    email,
                                                    phone,
                                                    password,
                                                    role,
                                                  ) => context
                                                      .read<AuthCubit>()
                                                      .register(
                                                        email,
                                                        password,
                                                        RegistrationDraft(
                                                          role: role,
                                                          fullName: name,
                                                          phoneNumber: phone,
                                                        ),
                                                      )
                                                : null,
                                            onResetPassword:
                                                context
                                                    .read<AuthCubit>()
                                                    .supportsSession
                                                ? context
                                                      .read<AuthCubit>()
                                                      .resetPassword
                                                : null,
                                          ),
                                          if (authState is AuthUnauthenticated)
                                            TextButton.icon(
                                              onPressed: () =>
                                                  Navigator.of(
                                                    context,
                                                  ).pushNamed(
                                                    AppRoutes.managerActivation,
                                                  ),
                                              icon: const Icon(
                                                Icons.badge_outlined,
                                              ),
                                              label: const Text(
                                                'Kích hoạt tài khoản nhân viên',
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                        ],
                      ),
                      _LoginFooter(isDark: isDark),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _showAuthUnavailable(BuildContext context, AuthIntent intent) {
    final message = switch (intent) {
      AuthIntent.google => 'Google Sign-In chưa được cấu hình trong dự án.',
      AuthIntent.phone =>
        'Đăng nhập bằng số điện thoại chưa được cấu hình trong dự án.',
    };
    final isDark = Theme.of(context).brightness == Brightness.dark;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isDark
              ? const Color(0xFF17263A)
              : const Color(0xFF20334A),
          content: Text(message),
        ),
      );
  }
}

class _HeroArtwork extends StatelessWidget {
  const _HeroArtwork({required this.isDark, required this.minHeight});

  final bool isDark;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final panel = isDark
        ? RentFlowPalette.darkPanel
        : RentFlowPalette.lightPanel;
    final topPadding = MediaQuery.paddingOf(context).top;
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  isDark ? const Color(0xFF071A33) : const Color(0xFFD8EBFF),
                  panel,
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, constraints) => ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Colors.transparent, Colors.white],
                  stops: [.30, .65],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: Transform.translate(
                  offset: Offset(constraints.maxWidth * .20, 0),
                  child: Image.asset(
                    isDark
                        ? 'assets/images/tenant_building_night.png'
                        : 'assets/images/tenant_building_day.png',
                    key: const ValueKey('login-hero-image'),
                    fit: BoxFit.fitHeight,
                    alignment: Alignment.bottomRight,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: isDark
                    ? [
                        panel.withValues(alpha: .68),
                        panel.withValues(alpha: .35),
                        Colors.transparent,
                      ]
                    : [
                        panel.withValues(alpha: .25),
                        panel.withValues(alpha: .15),
                        Colors.transparent,
                      ],
                stops: const [0, .38, 1],
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, topPadding + 12, 18, 38),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    RentFlowLogo(size: 44, lightOnDark: isDark),
                    const Spacer(),
                    const _ThemeToggle(),
                  ],
                ),
                const SizedBox(height: 26),
                _WelcomeHeading(isDark: isDark),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 215),
                  child: Text(
                    'Đăng nhập để tiếp tục quản lý nhà trọ của bạn',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: isDark
                          ? RentFlowPalette.darkText
                          : colors.onSurface,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 28,
          child: CustomPaint(painter: _HeroWavePainter(panel, colors.primary)),
        ),
      ],
    );
  }
}

class _HeroWavePainter extends CustomPainter {
  const _HeroWavePainter(this.background, this.accent);

  final Color background;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    Path wave(double offset) => Path()
      ..moveTo(0, size.height * .45 + offset)
      ..cubicTo(
        size.width * .3,
        -size.height * .5 + offset,
        size.width * .65,
        size.height * 1.25 + offset,
        size.width,
        size.height * .25 + offset,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(wave(0), Paint()..color = accent.withValues(alpha: .45));
    canvas.drawPath(wave(8), Paint()..color = background);
  }

  @override
  bool shouldRepaint(_HeroWavePainter oldDelegate) =>
      background != oldDelegate.background || accent != oldDelegate.accent;
}

class _LoginFooter extends StatelessWidget {
  const _LoginFooter({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRect(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _FooterWavePainter(
                accent: colors.primary,
                isDark: isDark,
              ),
            ),
          ),
          Positioned(
            left: 12,
            bottom: 18 + MediaQuery.paddingOf(context).bottom,
            child: ExcludeSemantics(
              child: Icon(
                Icons.location_city_rounded,
                size: 72,
                color: colors.primary.withValues(alpha: isDark ? .26 : .20),
              ),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 32, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(width: 20, height: 2, color: colors.primary),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        'RentFlow',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(width: 20, height: 2, color: colors.primary),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Nền tảng quản lý nhà trọ thông minh',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.onSurface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterWavePainter extends CustomPainter {
  const _FooterWavePainter({required this.accent, required this.isDark});

  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final first = Path()
      ..moveTo(0, size.height * .18)
      ..cubicTo(
        size.width * .2,
        0,
        size.width * .35,
        size.height * .7,
        size.width * .57,
        size.height * .6,
      )
      ..cubicTo(
        size.width * .75,
        size.height * .5,
        size.width * .8,
        0,
        size.width,
        size.height * .2,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    final second = Path()
      ..moveTo(0, size.height * .4)
      ..cubicTo(
        size.width * .2,
        size.height * .75,
        size.width * .35,
        size.height * .55,
        size.width * .54,
        size.height * .78,
      )
      ..cubicTo(
        size.width * .74,
        size.height * .95,
        size.width * .82,
        size.height * .2,
        size.width,
        size.height * .45,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      first,
      Paint()..color = accent.withValues(alpha: isDark ? .12 : .10),
    );
    canvas.drawPath(
      second,
      Paint()..color = accent.withValues(alpha: isDark ? .10 : .08),
    );
  }

  @override
  bool shouldRepaint(_FooterWavePainter oldDelegate) =>
      accent != oldDelegate.accent || isDark != oldDelegate.isDark;
}

class _WelcomeHeading extends StatelessWidget {
  const _WelcomeHeading({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final role = Theme.of(context).textTheme.headlineMedium;
    final style = role?.copyWith(
      fontFamily: RentFlowTypography.display,
      height: 1.15,
      fontWeight: FontWeight.w800,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 3, 38, 3),
      child: Semantics(
        header: true,
        child: Text(
          'Chào mừng!',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: style?.copyWith(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ),
    );
  }
}

class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final tooltip = isDark
        ? 'Chuyển sang giao diện sáng'
        : 'Chuyển sang giao diện tối';
    void onPressed() {
      final nextIsDark = !isDark;
      context.read<AppThemeCubit>().toggleTheme();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: nextIsDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: nextIsDark
                ? Brightness.dark
                : Brightness.light,
            systemNavigationBarColor: nextIsDark
                ? RentFlowPalette.darkPanel
                : RentFlowPalette.lightPanel,
            systemNavigationBarIconBrightness: nextIsDark
                ? Brightness.light
                : Brightness.dark,
          ),
        );
      });
    }

    final foreground = isDark ? Colors.white : RentFlowPalette.lightText;
    final controlSurface = isDark
        ? const Color(0xB3091728)
        : Colors.white.withValues(alpha: .78);
    final icon = Icon(
      isDark
          ? isIOS
                ? CupertinoIcons.sun_max
                : Icons.light_mode_outlined
          : isIOS
          ? CupertinoIcons.moon
          : Icons.dark_mode_outlined,
      color: foreground,
      size: 20,
    );

    if (isIOS) {
      return Semantics(
        button: true,
        label: tooltip,
        child: CupertinoButton(
          minimumSize: const Size.square(48),
          padding: EdgeInsets.zero,
          color: controlSurface,
          borderRadius: BorderRadius.circular(24),
          onPressed: onPressed,
          child: icon,
        ),
      );
    }

    return Material(
      color: controlSurface,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: icon,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        padding: EdgeInsets.zero,
      ),
    );
  }
}
