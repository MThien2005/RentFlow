import 'package:flutter/material.dart';

import '../../domain/entities/service_records.dart';

Future<void> showServiceFilterSheet(
  BuildContext context, {
  required ServiceBillingType? current,
  required ValueChanged<ServiceBillingType?> onApply,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) =>
        _ServiceFilterSheet(current: current, onApply: onApply),
  );
}

class _ServiceFilterSheet extends StatefulWidget {
  const _ServiceFilterSheet({required this.current, required this.onApply});

  final ServiceBillingType? current;
  final ValueChanged<ServiceBillingType?> onApply;

  @override
  State<_ServiceFilterSheet> createState() => _ServiceFilterSheetState();
}

class _ServiceFilterSheetState extends State<_ServiceFilterSheet> {
  late ServiceBillingType? _selected = widget.current;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lọc dịch vụ',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Loại tính phí',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('Tất cả'),
                selected: _selected == null,
                onSelected: (_) => setState(() => _selected = null),
              ),
              for (final type in ServiceBillingType.values)
                FilterChip(
                  label: Text(type.label),
                  selected: _selected == type,
                  onSelected: (_) => setState(() => _selected = type),
                ),
            ],
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  widget.onApply(null);
                  Navigator.of(context).pop();
                },
                child: const Text('Xóa lọc'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  widget.onApply(_selected);
                  Navigator.of(context).pop();
                },
                child: const Text('Áp dụng'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
