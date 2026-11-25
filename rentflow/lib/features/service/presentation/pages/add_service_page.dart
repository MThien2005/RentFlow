import 'package:flutter/material.dart';

import '../../../../app/router/app_routes.dart';
import '../widgets/service_form.dart';

class AddServicePage extends StatelessWidget {
  const AddServicePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ServiceEntryForm(
      title: 'Tạo dịch vụ',
      buttonLabel: 'Tiếp tục',
      onBack: () => Navigator.of(context).maybePop(),
      onSubmit: (draft) => Navigator.of(
        context,
      ).pushNamed(AppRoutes.serviceScope, arguments: draft),
    );
  }
}
