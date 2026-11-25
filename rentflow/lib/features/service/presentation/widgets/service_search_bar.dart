import 'package:flutter/material.dart';

class ServiceSearchBar extends StatelessWidget {
  const ServiceSearchBar({
    required this.onChanged,
    required this.onFilter,
    required this.hasFilters,
    super.key,
  });

  final ValueChanged<String> onChanged;
  final VoidCallback onFilter;
  final bool hasFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        Expanded(
          child: TextField(
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Tìm tên dịch vụ…',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: colors.primary, width: 1.5),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Badge(
          isLabelVisible: hasFilters,
          smallSize: 8,
          child: IconButton.filledTonal(
            tooltip: 'Lọc dịch vụ',
            onPressed: onFilter,
            icon: const Icon(Icons.tune_rounded),
            style: IconButton.styleFrom(
              fixedSize: const Size(52, 52),
              backgroundColor: colors.surfaceContainerHighest,
              foregroundColor: colors.onSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(color: colors.outlineVariant),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
