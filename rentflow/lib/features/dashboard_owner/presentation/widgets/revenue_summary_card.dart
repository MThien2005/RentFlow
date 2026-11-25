import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/owner_dashboard_snapshot.dart';

class RevenueSummaryCard extends StatelessWidget {
  const RevenueSummaryCard({required this.snapshot, super.key});

  final OwnerDashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: RentFlowPalette.accentBright.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: RentFlowPalette.accentBright,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Doanh thu tháng này',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final chart = SizedBox(
                width: 132,
                height: 92,
                child: Semantics(
                  label: 'Biểu đồ đường doanh thu gần đây, dữ liệu minh họa',
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      painter: _RevenueChartPainter(snapshot.revenueTrendVnd),
                    ),
                  ),
                ),
              );
              final summary = _RevenueText(snapshot: snapshot);

              if (constraints.maxWidth < 310) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    summary,
                    const SizedBox(height: 8),
                    SizedBox(height: 88, child: chart),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: summary),
                  const SizedBox(width: 8),
                  chart,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RevenueText extends StatelessWidget {
  const _RevenueText({required this.snapshot});

  final OwnerDashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${_formatVnd(snapshot.monthlyRevenueVnd)} đ',
            maxLines: 1,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          snapshot.totalRevenueVnd == null
              ? 'Tổng doanh thu: Chưa tổng hợp'
              : 'Tổng doanh thu: ${_formatVnd(snapshot.totalRevenueVnd!)} đ',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 7,
          runSpacing: 4,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF07593F),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '↑ ${snapshot.growthPercent.toStringAsFixed(1)}%',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: const Color(0xFF85F3C2),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'so với tháng trước',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RevenueChartPainter extends CustomPainter {
  const _RevenueChartPainter(this.values);

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;

    final minValue = values.reduce((a, b) => a < b ? a : b).toDouble();
    final maxValue = values.reduce((a, b) => a > b ? a : b).toDouble();
    final range = math.max(1.0, maxValue - minValue).toDouble();
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final normalized = (values[index] - minValue) / range;
      final y = size.height - 9 - normalized * (size.height - 22);
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }
    final areaPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x663687FF), Color(0x003687FF)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = const Color(0xFF3687FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
    for (final point in points) {
      canvas.drawCircle(
        point,
        2.2,
        Paint()
          ..color = const Color(0xFFBBDDFF)
          ..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueChartPainter oldDelegate) =>
      oldDelegate.values != values;
}

String _formatVnd(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
}
