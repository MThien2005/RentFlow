import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_sections.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../auth/domain/entities/auth_user.dart';

class OwnerPlaceholderPage extends StatelessWidget {
  const OwnerPlaceholderPage({
    required this.section,
    required this.user,
    required this.onSignOut,
    super.key,
  });

  final OwnerSection section;
  final AuthUser user;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isIOS = theme.platform == TargetPlatform.iOS;
    final body = _PageBody(section: section, user: user, onSignOut: onSignOut);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: colors.surface,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: isIOS
          ? CupertinoTheme(
              data: CupertinoThemeData(
                brightness: theme.brightness,
                primaryColor: colors.primary,
              ),
              child: CupertinoPageScaffold(
                backgroundColor: theme.scaffoldBackgroundColor,
                navigationBar: CupertinoNavigationBar(
                  middle: Text(section.title),
                  backgroundColor: colors.surface.withValues(alpha: .96),
                  border: const Border(
                    bottom: BorderSide(color: Colors.transparent),
                  ),
                  leading: CupertinoNavigationBarBackButton(
                    color: colors.onSurface,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
                child: SafeArea(top: false, child: body),
              ),
            )
          : Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              appBar: AppBar(
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
                title: Text(section.title),
                leading: IconButton(
                  tooltip: 'Quay lại',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
              body: SafeArea(child: body),
            ),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({
    required this.section,
    required this.user,
    required this.onSignOut,
  });

  final OwnerSection section;
  final AuthUser user;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final links = section.isDirectory
        ? OwnerSections.directory
        : section.route == AppRoutes.tasks
        ? OwnerSections.taskLinks
        : const <OwnerSection>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        if (section.isProfile)
          _ProfileContent(user: user, onSignOut: onSignOut)
        else ...[
          _PlaceholderMessage(section: section),
          if (links.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              section.isDirectory ? 'Truy cập nhanh' : 'Mở khu vực liên quan',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            for (final link in links)
              _SectionLink(
                section: link,
                isIOS: isIOS,
                onTap: () => Navigator.of(context).pushNamed(link.route),
              ),
          ],
        ],
      ],
    );
  }
}

class _PlaceholderMessage extends StatelessWidget {
  const _PlaceholderMessage({required this.section});

  final OwnerSection section;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: RentFlowPalette.accentBright.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              section.icon,
              color: RentFlowPalette.accentBright,
              size: 28,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Đang hoàn thiện',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            section.description,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 13),
          Text(
            'Đây là màn hình chờ để nối nghiệp vụ trong bước phát triển tiếp theo.',
            style: TextStyle(color: colors.onSurfaceVariant, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({required this.user, required this.onSignOut});

  final AuthUser user;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: const BoxDecoration(
            color: Color(0xFF2F75C9),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.person_rounded,
            color: Colors.white,
            size: 42,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          user.displayName,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(user.role.label, style: TextStyle(color: colors.onSurfaceVariant)),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            children: [
              _ProfileRow(label: 'Tài khoản demo', value: user.username),
              Divider(height: 1, color: colors.outlineVariant),
              _ProfileRow(label: 'Vai trò', value: user.role.label),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () async => onSignOut(),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF7A2936),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
            ),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Đăng xuất'),
          ),
        ),
      ],
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLink extends StatelessWidget {
  const _SectionLink({
    required this.section,
    required this.isIOS,
    required this.onTap,
  });

  final OwnerSection section;
  final bool isIOS;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(section.icon, color: RentFlowPalette.accentBright),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    section.title,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  isIOS ? CupertinoIcons.chevron_right : Icons.chevron_right,
                  size: 19,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
