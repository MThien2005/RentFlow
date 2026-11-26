import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/auth_user.dart';

class AccountProfileCard extends StatelessWidget {
  const AccountProfileCard({
    required this.user,
    required this.isDark,
    super.key,
  });

  final AuthUser user;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final text = isDark ? RentFlowPalette.darkText : RentFlowPalette.lightText;
    final background = isDark
        ? const [Color(0xFF0C1A2B), Color(0xFF12365C)]
        : const [Color(0xFFF2F8FF), Color(0xFFDDEBFC)];
    final border = isDark ? const Color(0xFF1E4267) : const Color(0xFFC7DDF7);

    return Container(
      constraints: const BoxConstraints(minHeight: 108),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: background,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF142B43) : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: RentFlowPalette.accentBright, width: 2),
            ),
            child: Icon(
              Icons.person_rounded,
              size: 38,
              color: isDark ? const Color(0xFFB8D8FF) : RentFlowPalette.accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: RentFlowPalette.accent.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: RentFlowPalette.accent.withValues(alpha: .2),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.workspace_premium_rounded,
                          color: Color(0xFFE9B949),
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Owner',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: isDark
                                    ? RentFlowPalette.darkText
                                    : RentFlowPalette.accent,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
