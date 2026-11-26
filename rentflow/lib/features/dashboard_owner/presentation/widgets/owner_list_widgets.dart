import 'package:flutter/material.dart';

import '../../../room/presentation/widgets/room_ui.dart';

typedef OwnerPropertyChoice = ({String id, String name});

PreferredSizeWidget ownerAppBar(BuildContext context, String title) {
  final palette = RoomPalette.of(context);
  return AppBar(
    backgroundColor: palette.background,
    surfaceTintColor: Colors.transparent,
    centerTitle: true,
    title: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: palette.text,
        fontWeight: FontWeight.w800,
      ),
    ),
    leading: IconButton(
      tooltip: 'Quay lại',
      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
      onPressed: () => Navigator.of(context).maybePop(),
    ),
  );
}

/// Returns the chosen property id, an empty string for "all", or null when
/// the sheet is dismissed.
Future<String?> showOwnerPropertyPicker(
  BuildContext context, {
  required List<OwnerPropertyChoice> properties,
  required String? selectedId,
}) {
  final palette = RoomPalette.of(context);
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: palette.surface,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Lọc theo nhà trọ',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            for (final option in [
              (id: '', name: 'Tất cả nhà trọ'),
              ...properties,
            ])
              ListTile(
                title: Text(option.name, style: TextStyle(color: palette.text)),
                trailing: (selectedId ?? '') == option.id
                    ? Icon(Icons.check_rounded, color: palette.blue)
                    : null,
                onTap: () => Navigator.of(context).pop(option.id),
              ),
          ],
        ),
      ),
    ),
  );
}

class OwnerSearchRow extends StatelessWidget {
  const OwnerSearchRow({
    required this.controller,
    required this.hint,
    required this.filtered,
    required this.onChanged,
    required this.onFilter,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final bool filtered;
  final ValueChanged<String> onChanged;
  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color),
    );
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            style: TextStyle(color: palette.text),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: palette.muted),
              prefixIcon: Icon(Icons.search_rounded, color: palette.muted),
              filled: true,
              fillColor: palette.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: border(palette.border),
              enabledBorder: border(palette.border),
              focusedBorder: border(palette.blue),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: filtered
              ? palette.blue.withValues(alpha: .18)
              : palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: filtered ? palette.blue : palette.border),
          ),
          child: IconButton(
            tooltip: 'Lọc theo nhà trọ',
            onPressed: onFilter,
            icon: Icon(
              Icons.filter_alt_outlined,
              color: filtered ? palette.blue : palette.text,
            ),
          ),
        ),
      ],
    );
  }
}

class OwnerFilterChips<T> extends StatelessWidget {
  const OwnerFilterChips({
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              selected: options[i].$1 == selected,
              showCheckmark: false,
              label: Text(options[i].$2),
              labelStyle: TextStyle(
                color: options[i].$1 == selected ? Colors.white : palette.text,
                fontWeight: FontWeight.w700,
              ),
              selectedColor: palette.blue,
              backgroundColor: palette.surface,
              side: BorderSide(
                color: options[i].$1 == selected
                    ? palette.blue
                    : palette.border,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              onSelected: (_) => onSelected(options[i].$1),
            ),
          ],
        ],
      ),
    );
  }
}

class OwnerPill extends StatelessWidget {
  const OwnerPill({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Leading square icon used by list rows (document, wrench, ...).
class OwnerIconTile extends StatelessWidget {
  const OwnerIconTile({required this.icon, this.size = 50, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: palette.blue.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.blue.withValues(alpha: .3)),
      ),
      child: Icon(icon, color: palette.blue, size: size * .5),
    );
  }
}

/// Tappable list row: leading, title/subtitle lines, trailing, chevron.
class OwnerListTile extends StatelessWidget {
  const OwnerListTile({
    required this.leading,
    required this.title,
    required this.lines,
    required this.trailing,
    required this.onTap,
    super.key,
  });

  final Widget leading;
  final String title;
  final List<String> lines;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(17),
      onTap: onTap,
      child: RoomPanel(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [trailing],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: palette.muted),
          ],
        ),
      ),
    );
  }
}

/// Header card shared by detail screens: icon tile, title, subtitle, badge.
class OwnerDetailHeader extends StatelessWidget {
  const OwnerDetailHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget badge;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return RoomPanel(
      child: Row(
        children: [
          OwnerIconTile(icon: icon, size: 56),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          badge,
        ],
      ),
    );
  }
}

class OwnerPropertyTag extends StatelessWidget {
  const OwnerPropertyTag({
    required this.name,
    required this.onClear,
    super.key,
  });

  final String name;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: InputChip(
        avatar: Icon(Icons.home_work_outlined, size: 18, color: palette.blue),
        label: Text(name),
        labelStyle: TextStyle(color: palette.text, fontWeight: FontWeight.w700),
        backgroundColor: palette.blue.withValues(alpha: .12),
        side: BorderSide(color: palette.blue.withValues(alpha: .5)),
        onDeleted: onClear,
        deleteButtonTooltipMessage: 'Bỏ lọc nhà trọ',
      ),
    );
  }
}
