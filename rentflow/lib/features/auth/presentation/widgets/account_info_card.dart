import 'package:flutter/material.dart';

class AccountInfoCard extends StatelessWidget {
  const AccountInfoCard({
    required this.username,
    required this.email,
    required this.phone,
    required this.onCopyAccount,
    super.key,
  });

  final String username;
  final String? email;
  final String? phone;
  final VoidCallback onCopyAccount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          _AccountInfoRow(
            icon: Icons.person_outline_rounded,
            label: 'Tài khoản',
            value: username,
            onAction: onCopyAccount,
            actionLabel: 'Sao chép tài khoản',
          ),
          Divider(height: 1, indent: 46, color: colors.outlineVariant),
          _AccountInfoRow(
            icon: Icons.mail_outline_rounded,
            label: 'Email',
            value: email ?? 'Chưa cập nhật',
            isAvailable: email != null,
          ),
          Divider(height: 1, indent: 46, color: colors.outlineVariant),
          _AccountInfoRow(
            icon: Icons.call_outlined,
            label: 'Số điện thoại',
            value: phone ?? 'Chưa cập nhật',
            isAvailable: phone != null,
            unavailableColor: muted,
          ),
        ],
      ),
    );
  }
}

class _AccountInfoRow extends StatelessWidget {
  const _AccountInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onAction,
    this.actionLabel,
    this.isAvailable = true,
    this.unavailableColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onAction;
  final String? actionLabel;
  final bool isAvailable;
  final Color? unavailableColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final valueColor = isAvailable
        ? colors.onSurface
        : unavailableColor ?? colors.onSurfaceVariant;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            const SizedBox(width: 14),
            Icon(icon, color: colors.onSurface, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: colors.onSurface),
              ),
            ),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: valueColor,
                  fontWeight: isAvailable ? FontWeight.w600 : null,
                ),
              ),
            ),
            if (onAction != null)
              IconButton(
                tooltip: actionLabel,
                onPressed: onAction,
                icon: Icon(
                  Icons.copy_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
              )
            else
              const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }
}
