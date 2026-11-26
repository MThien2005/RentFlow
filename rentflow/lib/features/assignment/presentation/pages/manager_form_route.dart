import '../bloc/manager_form_cubit.dart';

class ManagerFormRouteArguments {
  const ManagerFormRouteArguments({
    this.mode = ManagerFormMode.create,
    this.managerId,
  });

  final ManagerFormMode mode;
  final String? managerId;
}
