import 'package:flutter/material.dart';

class RoomSelectionTile extends StatelessWidget {
  const RoomSelectionTile({
    required this.code,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final String code;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CheckboxListTile.adaptive(
      value: selected,
      onChanged: (value) => onChanged(value ?? false),
      activeColor: colors.primary,
      controlAffinity: ListTileControlAffinity.trailing,
      dense: true,
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
      secondary: Icon(
        Icons.bed_outlined,
        size: 18,
        color: colors.onSurfaceVariant,
      ),
      title: Text(
        'Phòng $code',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: colors.onSurface),
      ),
    );
  }
}
