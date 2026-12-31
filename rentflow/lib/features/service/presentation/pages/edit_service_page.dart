import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/service_cubit.dart';
import '../bloc/service_state.dart';
import '../widgets/service_form.dart';

class EditServicePage extends StatelessWidget {
  const EditServicePage({required this.serviceId, super.key});

  final String serviceId;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServiceCubit, ServiceState>(
      builder: (context, state) {
        final service = context.read<ServiceCubit>().serviceById(serviceId);
        if (service == null) {
          if (state.isLoading) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return Scaffold(
            appBar: AppBar(title: const Text('Chỉnh sửa dịch vụ')),
            body: const Center(child: Text('Không tìm thấy dịch vụ này.')),
          );
        }

        return ServiceEntryForm(
          title: 'Chỉnh sửa dịch vụ',
          buttonLabel: 'Lưu thay đổi',
          showStepIndicator: false,
          initialService: service,
          onBack: () => Navigator.of(context).maybePop<void>(),
          onSubmit: (draft) async {
            try {
              await context.read<ServiceCubit>().updateService(
                service.copyWith(
                  name: draft.name,
                  billingType: draft.billingType,
                  priceVnd: draft.priceVnd,
                  unit: draft.unit,
                  description: draft.description,
                ),
              );
              if (!context.mounted) return;
              Navigator.of(context).pop<void>();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Đã cập nhật dịch vụ.')),
              );
            } on StateError catch (error) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(error.message)));
            }
          },
        );
      },
    );
  }
}
