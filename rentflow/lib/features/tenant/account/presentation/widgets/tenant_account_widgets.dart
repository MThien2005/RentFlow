import 'dart:io';

import 'package:flutter/material.dart';

import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';

class TenantAvatar extends StatelessWidget {
  const TenantAvatar({
    required this.path,
    this.size = 96,
    this.onCameraTap,
    super.key,
  });

  final String? path;
  final double size;
  final VoidCallback? onCameraTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: colors.primary, width: 2),
              ),
              clipBehavior: Clip.antiAlias,
              child: path == null
                  ? Icon(
                      Icons.person_rounded,
                      size: size * .6,
                      color: const Color(0xFFB8C4D6),
                    )
                  : Image.file(
                      File(path!),
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.person_rounded,
                        size: size * .6,
                        color: const Color(0xFFB8C4D6),
                      ),
                    ),
            ),
          ),
          if (onCameraTap != null)
            Positioned(
              right: -2,
              bottom: -2,
              child: Semantics(
                button: true,
                label: 'Đổi ảnh đại diện',
                child: GestureDetector(
                  onTap: onCameraTap,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.surface,
                      border: Border.all(color: colors.primary),
                    ),
                    child: Icon(
                      Icons.photo_camera_rounded,
                      size: 17,
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A titled panel whose rows are separated by dividers.
class TenantAccountGroup extends StatelessWidget {
  const TenantAccountGroup({required this.children, this.title, super.key});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(
              title!,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        TenantPanel(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, color: theme.colorScheme.outlineVariant),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class TenantAccountRow extends StatelessWidget {
  const TenantAccountRow({
    required this.icon,
    required this.label,
    this.value,
    this.onTap,
    this.switchValue,
    this.onSwitch,
    super.key,
  });

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSwitch = switchValue != null;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: isSwitch ? () => onSwitch?.call(!switchValue!) : onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Icon(icon, color: colors.onSurface),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (value != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      value!,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              if (isSwitch)
                Switch(value: switchValue!, onChanged: onSwitch)
              else if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
