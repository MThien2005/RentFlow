import 'package:flutter/material.dart';

import '../../domain/entities/service_records.dart';
import 'room_selection_tile.dart';

class PropertySelectionCard extends StatelessWidget {
  const PropertySelectionCard({
    required this.property,
    required this.selectProperties,
    required this.selected,
    required this.expanded,
    required this.selectedRoomIds,
    required this.onPropertyChanged,
    required this.onExpansionChanged,
    required this.onRoomChanged,
    super.key,
  });

  final ServicePropertyOption property;
  final bool selectProperties;
  final bool selected;
  final bool expanded;
  final Set<String> selectedRoomIds;
  final ValueChanged<bool> onPropertyChanged;
  final ValueChanged<bool> onExpansionChanged;
  final void Function(String roomId, bool selected) onRoomChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: selected && selectProperties
              ? colors.primary
              : colors.outlineVariant,
        ),
      ),
      child: selectProperties
          ? CheckboxListTile.adaptive(
              value: selected,
              onChanged: (value) => onPropertyChanged(value ?? false),
              activeColor: colors.primary,
              controlAffinity: ListTileControlAffinity.trailing,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              secondary: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.home_work_outlined,
                  color: colors.primary,
                  size: 20,
                ),
              ),
              title: Text(
                property.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text('${property.roomCount} phòng'),
            )
          : Column(
              children: [
                InkWell(
                  onTap: () => onExpansionChanged(!expanded),
                  borderRadius: BorderRadius.circular(15),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            Icons.home_work_outlined,
                            color: colors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                property.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${property.roomCount} phòng',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                if (expanded) ...[
                  Divider(height: 1, color: colors.outlineVariant),
                  for (final room in property.rooms)
                    RoomSelectionTile(
                      code: room.code,
                      selected: selectedRoomIds.contains(room.id),
                      onChanged: (value) => onRoomChanged(room.id, value),
                    ),
                ],
              ],
            ),
    );
  }
}
