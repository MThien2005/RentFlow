import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../domain/entities/service_records.dart';
import '../bloc/service_cubit.dart';
import '../widgets/service_step_indicator.dart';
import '../widgets/service_status_badge.dart';
import '../widgets/service_ui.dart';

class ServiceCompletePage extends StatelessWidget {
  const ServiceCompletePage({required this.serviceId, super.key});

  final String serviceId;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<ServiceCubit>().serviceById(serviceId);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Quay lại danh sách',
          onPressed: () => _backToList(context),
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Hoàn tất'),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ServiceStepIndicator(currentStep: 3),
                  const SizedBox(height: 35),
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ServiceVisuals.teal.withValues(alpha: .14),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 42,
                      color: ServiceVisuals.teal,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Dịch vụ đã sẵn sàng',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Thông tin dịch vụ đã được lưu thành công.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (service != null) ...[
                    const SizedBox(height: 26),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            ServiceVisuals.iconForName(service.name),
                            color: ServiceVisuals.colorForName(service.name),
                            size: 30,
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  service.name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: colors.onSurface,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${service.billingType.label} · ${formatServicePrice(service.priceVnd)} đ/${service.unit}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          ServiceStatusBadge(status: service.status),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 26),
                  FilledButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pushReplacementNamed<void, void>(
                          AppRoutes.serviceDetails,
                          arguments: serviceId,
                        ),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Xem chi tiết dịch vụ'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => _backToList(context),
                    child: const Text('Về danh sách dịch vụ'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _backToList(BuildContext context) {
    Navigator.of(context).popUntil(
      (route) => route.settings.name == AppRoutes.services || route.isFirst,
    );
  }
}
