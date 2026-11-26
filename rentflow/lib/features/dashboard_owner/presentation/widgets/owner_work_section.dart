import 'package:flutter/material.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/owner_dashboard_snapshot.dart';

class OwnerWorkSection extends StatelessWidget {
  const OwnerWorkSection({
    required this.tasks,
    required this.taskCount,
    super.key,
  });

  final List<OwnerTask> tasks;
  final int taskCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            final heading = Row(
              children: [
                Flexible(
                  child: Text(
                    'Công việc cần xử lý',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE94250),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Center(
                    child: Text(
                      '$taskCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            );
            final viewAll = TextButton(
              onPressed: () => Navigator.of(context).pushNamed(AppRoutes.tasks),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                foregroundColor: RentFlowPalette.accentBright,
              ),
              child: const Text('Xem tất cả'),
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  Align(alignment: Alignment.centerRight, child: viewAll),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                viewAll,
              ],
            );
          },
        ),
        const SizedBox(height: 9),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 350;
              return Column(
                children: [
                  for (var index = 0; index < tasks.length; index++) ...[
                    _TaskRow(task: tasks[index], compact: compact),
                    if (index < tasks.length - 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 58),
                        child: Divider(
                          height: 1,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.compact});

  final OwnerTask task;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(task.kind);
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(
            context,
          ).pushNamed(style.route, arguments: style.arguments),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    style.icon,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        task.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (compact) ...[
                        const SizedBox(height: 5),
                        _TaskStatus(label: task.status, color: style.color),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                if (compact)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  )
                else ...[
                  _TaskStatus(label: task.status, color: style.color),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskStatus extends StatelessWidget {
  const _TaskStatus({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 106),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .2),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TaskStyle {
  const _TaskStyle(this.icon, this.color, this.route, [this.arguments]);

  final IconData icon;
  final Color color;
  final String route;
  final Object? arguments;
}

_TaskStyle _styleFor(OwnerTaskKind kind) => switch (kind) {
  OwnerTaskKind.unpaidInvoices => const _TaskStyle(
    Icons.receipt_long_outlined,
    Color(0xFFFF838A),
    AppRoutes.bills,
  ),
  OwnerTaskKind.vacantRooms => const _TaskStyle(
    Icons.bed_outlined,
    Color(0xFF66AFFF),
    AppRoutes.rooms,
    RoomListRouteArguments(vacantOnly: true),
  ),
  OwnerTaskKind.expiringContracts => const _TaskStyle(
    Icons.assignment_outlined,
    Color(0xFFFFC15C),
    AppRoutes.contracts,
  ),
};
