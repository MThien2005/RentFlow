import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/app_theme_cubit.dart';
import '../bloc/auth_cubit.dart';
import '../bloc/auth_state.dart';
import '../widgets/login_form.dart';
import '../widgets/rentflow_logo.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelColor = isDark
        ? RentFlowPalette.darkPanel
        : RentFlowPalette.lightPanel;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthAuthenticated) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil(AppRoutes.ownerDashboard, (_) => false);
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
              final height = constraints.maxHeight;
              final topInset = MediaQuery.paddingOf(context).top;
              final textScale = MediaQuery.textScalerOf(context).scale(1);
              final compactHero = textScale >= 1.3 || height < 720;
              final panelTopFactor = keyboardVisible
                  ? .14
                  : compactHero
                  ? .31
                  : .36;
              final heroHeightFactor = keyboardVisible
                  ? .22
                  : compactHero
                  ? .36
                  : .43;
              final panelTop = height * panelTopFactor;
              final heroHeight = height * heroHeightFactor;

              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: heroHeight,
                    child: _HeroArtwork(isDark: isDark),
                  ),
                  if (!keyboardVisible) ...[
                    Positioned(
                      top: topInset + 15,
                      left: 24,
                      child: RentFlowLogo(size: 56, lightOnDark: isDark),
                    ),
                    Positioned(
                      top: topInset + 9,
                      right: 18,
                      child: const _ThemeToggle(),
                    ),
                    if (!compactHero)
                      Positioned(
                        top: topInset + 83,
                        left: 25,
                        right: 25,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _WelcomeHeading(isDark: isDark),
                        ),
                      ),
                  ],
                  Positioned(
                    top: panelTop,
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: panelColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(32),
                        ),
                        border: Border(
                          top: BorderSide(
                            color: isDark
                                ? const Color(0xFF223247)
                                : const Color(0xFFE6EBF2),
                          ),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(23, 16, 23, 8),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 470),
                              child: LoginForm(
                                isDark: isDark,
                                isSubmitting: authState is AuthLoading,
                                onSignIn: (username, password) => context
                                    .read<AuthCubit>()
                                    .signIn(username, password),
                                onAuthIntent: (intent) =>
                                    _showAuthUnavailable(context, intent),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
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
  const _HeroArtwork({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final panel = isDark
        ? RentFlowPalette.darkPanel
        : RentFlowPalette.lightPanel;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          isDark
              ? 'assets/images/rentflow_login_hero.png'
              : 'assets/images/rentflow_login_hero_day.png',
          fit: BoxFit.cover,
          alignment: const Alignment(0, -.18),
          errorBuilder: (context, error, stackTrace) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF102A48), Color(0xFF050B14)]
                    : const [Color(0xFFDCEBFA), Color(0xFFF5F7FA)],
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      const Color(0xFF03101E).withValues(alpha: .42),
                      const Color(0xFF03101E).withValues(alpha: .24),
                      const Color(0xFF03101E).withValues(alpha: .60),
                      panel.withValues(alpha: .97),
                    ]
                  : [
                      Colors.transparent,
                      Colors.transparent,
                      const Color(0xFFF5F7FA).withValues(alpha: .12),
                      panel.withValues(alpha: .98),
                    ],
              stops: isDark ? const [0, .34, .72, 1] : const [0, .62, .86, 1],
            ),
          ),
        ),
      ],
    );
  }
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

    return DecoratedBox(
      decoration: isDark
          ? const BoxDecoration()
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.white.withValues(alpha: .72),
                  Colors.white.withValues(alpha: .42),
                  Colors.transparent,
                ],
                stops: const [0, .68, 1],
              ),
            ),
      child: Padding(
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
