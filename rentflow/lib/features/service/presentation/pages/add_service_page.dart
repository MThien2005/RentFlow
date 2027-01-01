import 'package:flutter/material.dart';

import '../../../../app/router/app_routes.dart';
import '../../domain/entities/service_records.dart';
import '../widgets/service_form.dart';
import 'service_scope_page.dart';

class AddServicePage extends StatelessWidget {
  const AddServicePage({
    this.scopeRoute = AppRoutes.serviceScope,
    this.returnServiceToCaller = false,
    this.initialRoomId,
    this.allowedScopes = ServiceScopeType.values,
    super.key,
  });

  final String scopeRoute;
  final bool returnServiceToCaller;
  final String? initialRoomId;
  final List<ServiceScopeType> allowedScopes;

  @override
  Widget build(BuildContext context) {
    return ServiceEntryForm(
      title: 'Tạo dịch vụ',
      buttonLabel: 'Tiếp tục',
      onBack: () => Navigator.of(context).maybePop<ServiceItem>(),
      onSubmit: (draft) async {
        final arguments = returnServiceToCaller
            ? ServiceScopePageArguments(
                draft: draft,
                initialRoomId: initialRoomId,
                returnToCaller: true,
                allowedScopes: allowedScopes,
              )
            : draft;
        final service = await Navigator.of(
          context,
        ).pushNamed<ServiceItem>(scopeRoute, arguments: arguments);
        if (returnServiceToCaller && service != null && context.mounted) {
          Navigator.of(context).pop<ServiceItem>(service);
        }
      },
    );
  }
}

class AddServicePageArguments {
  const AddServicePageArguments({
    this.initialRoomId,
    this.returnServiceToCaller = false,
    this.allowedScopes = ServiceScopeType.values,
  });

  final String? initialRoomId;
  final bool returnServiceToCaller;
  final List<ServiceScopeType> allowedScopes;
}
