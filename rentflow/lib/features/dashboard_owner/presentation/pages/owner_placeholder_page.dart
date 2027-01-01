import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_sections.dart';
import '../../../../app/theme/app_theme.dart';
import 'other_functions_page.dart';
import 'owner_notifications_page.dart';

class OwnerPlaceholderPage extends StatelessWidget {
  const OwnerPlaceholderPage({required this.section, super.key});

  final OwnerSection section;

  @override
  Widget build(BuildContext context) {
    if (section.route == AppRoutes.notifications) {
      return const OwnerNotificationsPage();
    }
    if (section.route == AppRoutes.more) {
      return const OtherFunctionsPage();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isIOS = theme.platform == TargetPlatform.iOS;
    final body = _PageBody(section: section);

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
  const _PageBody({required this.section});

  final OwnerSection section;

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    if (section.isDirectory) {
      return ListView(
        key: const ValueKey('owner-more-directory'),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          for (final group in OwnerSections.directoryGroups) ...[
            _DirectoryGroup(group: group, isIOS: isIOS),
            const SizedBox(height: 20),
          ],
        ],
      );
    }

    final links = section.route == AppRoutes.tasks
        ? OwnerSections.taskLinks
        : const <OwnerSection>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        _SectionSummaryCard(section: section),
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
    );
  }
}

class _DirectoryGroup extends StatelessWidget {
  const _DirectoryGroup({required this.group, required this.isIOS});

  final OwnerSectionGroup group;
  final bool isIOS;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            group.title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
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
                for (var index = 0; index < group.sections.length; index++) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant.withValues(alpha: .72),
                    ),
                  _DirectoryItem(
                    section: group.sections[index],
                    isIOS: isIOS,
                    onTap: () => Navigator.of(
                      context,
                    ).pushNamed(group.sections[index].route),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DirectoryItem extends StatelessWidget {
  const _DirectoryItem({
    required this.section,
    required this.isIOS,
    required this.onTap,
  });

  final OwnerSection section;
  final bool isIOS;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(section.icon, color: colors.primary, size: 22),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    section.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              isIOS ? CupertinoIcons.chevron_right : Icons.chevron_right,
              size: 19,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionSummaryCard extends StatelessWidget {
  const _SectionSummaryCard({required this.section});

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
            section.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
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
