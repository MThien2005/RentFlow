import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../domain/entities/service_records.dart';
import '../bloc/service_cubit.dart';
import '../bloc/service_state.dart';
import '../widgets/property_selection_card.dart';
import '../widgets/service_scope_card.dart';
import '../widgets/service_step_indicator.dart';
import '../widgets/service_ui.dart';

class ServiceScopePage extends StatefulWidget {
  const ServiceScopePage({
    required this.draft,
    this.initialRoomId,
    this.returnToCaller = false,
    this.allowedScopes = ServiceScopeType.values,
    super.key,
  });

  final ServiceDraft draft;
  final String? initialRoomId;
  final bool returnToCaller;
  final List<ServiceScopeType> allowedScopes;

  @override
  State<ServiceScopePage> createState() => _ServiceScopePageState();
}

class ServiceScopePageArguments {
  const ServiceScopePageArguments({
    required this.draft,
    this.initialRoomId,
    this.returnToCaller = false,
    this.allowedScopes = ServiceScopeType.values,
  });

  final ServiceDraft draft;
  final String? initialRoomId;
  final bool returnToCaller;
  final List<ServiceScopeType> allowedScopes;
}

class _ServiceScopePageState extends State<ServiceScopePage> {
  late ServiceScopeType _scope;
  final Set<String> _selectedPropertyIds = {};
  final Set<String> _selectedRoomIds = {};
  String? _expandedPropertyId;
  String? _errorMessage;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _scope = widget.allowedScopes.contains(ServiceScopeType.selectedRooms)
        ? ServiceScopeType.selectedRooms
        : widget.allowedScopes.first;
    final initialRoomId = widget.initialRoomId;
    if (initialRoomId != null) _selectedRoomIds.add(initialRoomId);
  }

  void _selectScope(ServiceScopeType scope) {
    setState(() {
      _scope = scope;
      _selectedPropertyIds.clear();
      _selectedRoomIds.clear();
      _errorMessage = null;
    });
  }

  Future<void> _continue() async {
    if (_scope == ServiceScopeType.selectedProperties &&
        _selectedPropertyIds.isEmpty) {
      setState(() => _errorMessage = 'Chọn ít nhất một nhà trọ.');
      return;
    }
    if (_scope == ServiceScopeType.selectedRooms && _selectedRoomIds.isEmpty) {
      setState(() => _errorMessage = 'Chọn ít nhất một phòng.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      final service = await context.read<ServiceCubit>().createService(
        draft: widget.draft,
        scopeType: _scope,
        propertyIds: _scope == ServiceScopeType.selectedProperties
            ? _selectedPropertyIds.toList()
            : const [],
        roomIds: _scope == ServiceScopeType.selectedRooms
            ? _selectedRoomIds.toList()
            : const [],
        reloadAfterSave: !widget.returnToCaller,
      );
      if (!mounted) return;
      if (widget.returnToCaller) {
        Navigator.of(context).pop<ServiceItem>(service);
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil<void>(
        AppRoutes.serviceComplete,
        (route) => route.settings.name == AppRoutes.services,
        arguments: service.id,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'Chưa thể tạo dịch vụ: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _ScopeHeader(
              onBack: () => Navigator.of(context).maybePop<ServiceItem>(),
            ),
            Expanded(
              child: BlocBuilder<ServiceCubit, ServiceState>(
                builder: (context, state) {
                  final properties = state.catalog?.properties ?? const [];
                  if (state.catalog == null && state.isLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const ServiceStepIndicator(currentStep: 2),
                            const SizedBox(height: 22),
                            Text(
                              'Phạm vi áp dụng',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Chọn những nhà trọ hoặc phòng được sử dụng dịch vụ này.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 16),
                            for (final scope in widget.allowedScopes) ...[
                              ServiceScopeCard(
                                scope: scope,
                                selected: _scope == scope,
                                onTap: () => _selectScope(scope),
                              ),
                              const SizedBox(height: 9),
                            ],
                            if (_scope == ServiceScopeType.selectedProperties &&
                                properties.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              _SectionHeading(
                                title: 'Chọn nhà trọ',
                                detail:
                                    '${_selectedPropertyIds.length} đã chọn',
                              ),
                              const SizedBox(height: 9),
                              for (final property in properties) ...[
                                PropertySelectionCard(
                                  property: property,
                                  selectProperties: true,
                                  selected: _selectedPropertyIds.contains(
                                    property.id,
                                  ),
                                  expanded: false,
                                  selectedRoomIds: _selectedRoomIds,
                                  onPropertyChanged: (selected) => setState(() {
                                    if (selected) {
                                      _selectedPropertyIds.add(property.id);
                                    } else {
                                      _selectedPropertyIds.remove(property.id);
                                    }
                                    _errorMessage = null;
                                  }),
                                  onExpansionChanged: (_) {},
                                  onRoomChanged: (_, __) {},
                                ),
                                const SizedBox(height: 8),
                              ],
                            ],
                            if (_scope == ServiceScopeType.selectedRooms &&
                                properties.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              _SectionHeading(
                                title: 'Chọn phòng',
                                detail: '${_selectedRoomIds.length} đã chọn',
                              ),
                              const SizedBox(height: 9),
                              for (final property in properties) ...[
                                PropertySelectionCard(
                                  property: property,
                                  selectProperties: false,
                                  selected: false,
                                  expanded:
                                      _expandedPropertyId == property.id ||
                                      (_expandedPropertyId == null &&
                                          widget.initialRoomId != null &&
                                          property.rooms.any(
                                            (room) =>
                                                room.id == widget.initialRoomId,
                                          )),
                                  selectedRoomIds: _selectedRoomIds,
                                  onPropertyChanged: (_) {},
                                  onExpansionChanged: (expanded) =>
                                      setState(() {
                                        _expandedPropertyId = expanded
                                            ? property.id
                                            : null;
                                      }),
                                  onRoomChanged: (roomId, selected) =>
                                      setState(() {
                                        if (selected) {
                                          _selectedRoomIds.add(roomId);
                                        } else {
                                          _selectedRoomIds.remove(roomId);
                                        }
                                        _errorMessage = null;
                                      }),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ],
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 5),
                              Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Quay lại'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isSaving ? null : _continue,
                        icon: _isSaving
                            ? const SizedBox.square(
                                dimension: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.arrow_forward_rounded),
                        label: Text(_isSaving ? 'Đang lưu' : 'Tiếp tục'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScopeHeader extends StatelessWidget {
  const _ScopeHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Quay lại',
              onPressed: onBack,
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: colors.onSurface,
              ),
            ),
            Expanded(
              child: Text(
                'Tạo dịch vụ',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          detail,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: ServiceVisuals.teal,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
