import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/domain/entities/auth_user.dart';
import '../../domain/entities/manager_assignment.dart';
import '../../domain/usecases/manager_usecases.dart';

/// `create` runs info → permissions → confirm; the edit modes run one step.
enum ManagerFormMode { create, editInfo, editPermissions }

enum ManagerFormStep { info, permissions, confirm }

class ManagerFormState {
  const ManagerFormState({
    required this.mode,
    required this.step,
    required this.draft,
    required this.properties,
    this.loading = true,
    this.submitting = false,
    this.error,
    this.saved,
  });

  final ManagerFormMode mode;
  final ManagerFormStep step;
  final ManagerDraft draft;
  final List<ManagerProperty> properties;
  final bool loading;
  final bool submitting;
  final String? error;

  /// Set once the repository confirmed the write.
  final ManagerAssignment? saved;

  String get propertyName {
    for (final p in properties) {
      if (p.id == draft.propertyId) return p.name;
    }
    return '';
  }

  ManagerFormState copyWith({
    ManagerFormStep? step,
    ManagerDraft? draft,
    List<ManagerProperty>? properties,
    bool? loading,
    bool? submitting,
    String? error,
    bool clearError = false,
    ManagerAssignment? saved,
  }) => ManagerFormState(
    mode: mode,
    step: step ?? this.step,
    draft: draft ?? this.draft,
    properties: properties ?? this.properties,
    loading: loading ?? this.loading,
    submitting: submitting ?? this.submitting,
    error: clearError ? null : error ?? this.error,
    saved: saved ?? this.saved,
  );
}

class ManagerFormCubit extends Cubit<ManagerFormState> {
  ManagerFormCubit({
    required this.mode,
    required GetManager getManager,
    required GetManagers getManagers,
    required CreateManager createManager,
    required UpdateManagerInfo updateInfo,
    required UpdateManagerPermissions updatePermissions,
    required AuthUser actor,
    this.managerId,
  }) : _getManager = getManager,
       _getManagers = getManagers,
       _create = createManager,
       _updateInfo = updateInfo,
       _updatePermissions = updatePermissions,
       _actor = actor,
       super(
         ManagerFormState(
           mode: mode,
           step: mode == ManagerFormMode.editPermissions
               ? ManagerFormStep.permissions
               : ManagerFormStep.info,
           draft: const ManagerDraft(),
           properties: const [],
         ),
       );

  final ManagerFormMode mode;
  final String? managerId;
  final GetManager _getManager;
  final GetManagers _getManagers;
  final CreateManager _create;
  final UpdateManagerInfo _updateInfo;
  final UpdateManagerPermissions _updatePermissions;
  final AuthUser _actor;

  Future<void> load() async {
    try {
      final directory = await _getManagers(_actor);
      var draft = const ManagerDraft();
      if (managerId != null) {
        final m = await _getManager(_actor, managerId!);
        draft = ManagerDraft(
          fullName: m.fullName,
          email: m.email,
          phone: m.phone,
          propertyId: m.propertyId,
          propertyIds: m.assignedPropertyIds,
          permissions: Set.of(m.permissions),
        );
      }
      emit(
        state.copyWith(
          draft: draft,
          properties: directory.properties,
          loading: false,
        ),
      );
    } catch (error) {
      emit(state.copyWith(loading: false, error: '$error'));
    }
  }

  void updateDraft(ManagerDraft draft) =>
      emit(state.copyWith(draft: draft, clearError: true));

  void togglePermission(ManagerPermission permission, bool granted) {
    final next = Set.of(state.draft.permissions);
    granted ? next.add(permission) : next.remove(permission);
    emit(state.copyWith(draft: state.draft.copyWith(permissions: next)));
  }

  void goTo(ManagerFormStep step) =>
      emit(state.copyWith(step: step, clearError: true));

  void showError(String message) => emit(state.copyWith(error: message));

  Future<void> submit() async {
    if (state.submitting) return;
    emit(state.copyWith(submitting: true, clearError: true));
    try {
      final draft = state.draft;
      final saved = switch (mode) {
        ManagerFormMode.create => await _create(_actor, draft),
        ManagerFormMode.editInfo => await _updateInfo(
          _actor,
          managerId!,
          fullName: draft.fullName,
          email: draft.email,
          phone: draft.phone,
        ),
        ManagerFormMode.editPermissions => await _updatePermissions(
          _actor,
          managerId!,
          draft.permissions,
        ),
      };
      emit(state.copyWith(submitting: false, saved: saved));
    } catch (error) {
      emit(state.copyWith(submitting: false, error: '$error'));
    }
  }
}
