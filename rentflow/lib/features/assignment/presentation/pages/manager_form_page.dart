import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_assignment.dart';
import '../../domain/usecases/manager_usecases.dart';
import '../bloc/manager_form_cubit.dart';
import '../widgets/manager_widgets.dart';

class ManagerFormPage extends StatefulWidget {
  const ManagerFormPage({super.key});

  @override
  State<ManagerFormPage> createState() => _ManagerFormPageState();
}

class _ManagerFormPageState extends State<ManagerFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _prefilled = false;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _prefill(ManagerDraft draft) {
    if (_prefilled) return;
    _prefilled = true;
    _email.text = draft.email;
    _name.text = draft.fullName;
    _phone.text = draft.phone;
  }

  void _syncInfo(ManagerFormCubit cubit) => cubit.updateDraft(
    cubit.state.draft.copyWith(
      email: _email.text,
      fullName: _name.text,
      phone: _phone.text,
    ),
  );

  void _next(ManagerFormCubit cubit, ManagerFormState state) {
    if (state.step == ManagerFormStep.info) {
      if (!_formKey.currentState!.validate()) return;
      _syncInfo(cubit);
      if (state.mode == ManagerFormMode.editInfo) {
        _save(cubit, 'Lưu thay đổi thông tin quản lý viên?');
      } else {
        if (state.draft.assignedPropertyIds.isEmpty) {
          cubit.showError('Chọn ít nhất một nhà trọ được phân công.');
          return;
        }
        cubit.goTo(ManagerFormStep.permissions);
      }
    } else if (state.step == ManagerFormStep.permissions) {
      state.mode == ManagerFormMode.editPermissions
          ? _save(cubit, 'Cập nhật quyền của quản lý viên?')
          : cubit.goTo(ManagerFormStep.confirm);
    } else {
      _save(cubit, 'Xác nhận phân công quản lý viên này?');
    }
  }

  Future<void> _save(ManagerFormCubit cubit, String message) async {
    if (await confirmManagerAction(
      context,
      title: 'Xác nhận',
      message: message,
    )) {
      cubit.submit();
    }
  }

  void _onSaved(BuildContext context, ManagerFormState state) {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final saved = state.saved!;
    if (state.mode == ManagerFormMode.create) {
      final code = saved.activationCode;
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Đã tạo lời mời kích hoạt. Gửi mã này cho nhân viên; mã hết hạn sau 7 ngày.',
          ),
          duration: Duration(seconds: 12),
        ),
      );
      if (code != null && code.isNotEmpty) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: SelectableText('Mã kích hoạt: $code'),
            duration: const Duration(minutes: 2),
            action: SnackBarAction(
              label: 'Sao chép',
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            ),
          ),
        );
      }
      navigator.pushReplacementNamed(
        AppRoutes.managerDetails,
        arguments: saved.id,
      );
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('Đã lưu thay đổi.')));
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return BlocConsumer<ManagerFormCubit, ManagerFormState>(
      listenWhen: (previous, current) =>
          previous.saved == null && current.saved != null ||
          previous.loading && !current.loading,
      listener: (context, state) {
        if (state.saved != null) {
          _onSaved(context, state);
        } else {
          _prefill(state.draft);
        }
      },
      builder: (context, state) {
        final cubit = context.read<ManagerFormCubit>();
        final title = switch (state.mode) {
          ManagerFormMode.create => 'Thêm quản lý viên',
          ManagerFormMode.editInfo => 'Chỉnh sửa thông tin',
          ManagerFormMode.editPermissions => 'Phân quyền quản lý viên',
        };
        final single = state.mode != ManagerFormMode.create;
        final isLast = state.step == ManagerFormStep.confirm || single;
        return Scaffold(
          backgroundColor: palette.background,
          appBar: ownerAppBar(context, title),
          body: state.loading
              ? Center(child: CircularProgressIndicator(color: palette.blue))
              : SafeArea(
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (!single) ...[
                                    _Steps(current: state.step),
                                    const SizedBox(height: 18),
                                  ],
                                  switch (state.step) {
                                    ManagerFormStep.info => _info(
                                      context,
                                      state,
                                      cubit,
                                    ),
                                    ManagerFormStep.permissions => _perms(
                                      state,
                                      cubit,
                                    ),
                                    ManagerFormStep.confirm => _confirm(
                                      context,
                                      state,
                                    ),
                                  },
                                  if (state.error != null) ...[
                                    const SizedBox(height: 14),
                                    Text(
                                      state.error!,
                                      style: TextStyle(color: palette.red),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                        child: Row(
                          children: [
                            if (state.step != ManagerFormStep.info &&
                                !single) ...[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: state.submitting
                                      ? null
                                      : () => cubit.goTo(
                                          state.step == ManagerFormStep.confirm
                                              ? ManagerFormStep.permissions
                                              : ManagerFormStep.info,
                                        ),
                                  style: _buttonShape(palette, outlined: true),
                                  child: const Text('Quay lại'),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              flex: 2,
                              child: FilledButton(
                                onPressed: state.submitting
                                    ? null
                                    : () => _next(cubit, state),
                                style: _buttonShape(palette),
                                child: state.submitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        !isLast
                                            ? 'Tiếp tục'
                                            : state.mode ==
                                                  ManagerFormMode.create
                                            ? 'Xác nhận phân công'
                                            : 'Lưu thay đổi',
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  ButtonStyle _buttonShape(RoomPalette palette, {bool outlined = false}) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(26),
    );
    return outlined
        ? OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: shape,
            foregroundColor: palette.text,
            side: BorderSide(color: palette.border),
          )
        : FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: shape,
            backgroundColor: palette.blue,
            foregroundColor: Colors.white,
          );
  }

  InputDecoration _decoration(
    RoomPalette palette,
    String label,
    IconData icon,
  ) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: palette.secondary),
      prefixIcon: Icon(icon, color: palette.muted),
      filled: true,
      fillColor: palette.surface,
      border: border(palette.border),
      enabledBorder: border(palette.border),
      focusedBorder: border(palette.blue),
      errorBorder: border(palette.red),
      focusedErrorBorder: border(palette.red),
    );
  }

  Widget _info(
    BuildContext context,
    ManagerFormState state,
    ManagerFormCubit cubit,
  ) {
    final palette = RoomPalette.of(context);
    final create = state.mode == ManagerFormMode.create;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RenterGroupTitle(
            icon: Icons.badge_outlined,
            title: 'Thông tin tài khoản',
          ),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(color: palette.text),
            decoration: _decoration(
              palette,
              'Email tài khoản *',
              Icons.mail_outline_rounded,
            ),
            validator: (v) => ManagerValidator.email(v ?? ''),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            style: TextStyle(color: palette.text),
            decoration: _decoration(
              palette,
              'Họ và tên *',
              Icons.person_outline_rounded,
            ),
            validator: (v) => ManagerValidator.name(v ?? ''),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            style: TextStyle(color: palette.text),
            decoration: _decoration(
              palette,
              'Số điện thoại',
              Icons.call_outlined,
            ),
            validator: (v) => ManagerValidator.phone(v ?? ''),
          ),
          if (create) ...[
            const SizedBox(height: 22),
            const RenterGroupTitle(
              icon: Icons.apartment_rounded,
              title: 'Phân công quản lý',
            ),
            RoomPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Nhà trọ được quản lý *',
                    style: TextStyle(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Có thể phân công nhiều nhà trọ. Quyền nghiệp vụ áp dụng trong phạm vi đã chọn.',
                    style: TextStyle(color: palette.secondary),
                  ),
                  for (final property in state.properties)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeColor: palette.blue,
                      checkColor: palette.text,
                      title: Text(
                        property.name,
                        style: TextStyle(color: palette.text),
                      ),
                      value: state.draft.assignedPropertyIds.contains(
                        property.id,
                      ),
                      onChanged: (selected) {
                        final next = Set<String>.of(
                          state.draft.assignedPropertyIds,
                        );
                        selected == true
                            ? next.add(property.id)
                            : next.remove(property.id);
                        cubit.updateDraft(
                          state.draft.copyWith(
                            propertyIds: next,
                            propertyId: next.firstOrNull ?? '',
                          ),
                        );
                      },
                    ),
                  if (state.properties.isEmpty)
                    Text(
                      'Bạn chưa có nhà trọ để phân công.',
                      style: TextStyle(color: palette.secondary),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _perms(ManagerFormState state, ManagerFormCubit cubit) {
    final palette = RoomPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RenterGroupTitle(
          icon: Icons.shield_outlined,
          title: 'Thiết lập quyền hạn',
        ),
        Text(
          'Chọn các chức năng quản lý viên được phép sử dụng.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 12),
        RoomPanel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final permission in ManagerPermission.values)
                ManagerPermissionSwitch(
                  permission: permission,
                  value: state.draft.permissions.contains(permission),
                  onChanged: (v) => cubit.togglePermission(permission, v),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _confirm(BuildContext context, ManagerFormState state) {
    final palette = RoomPalette.of(context);
    final draft = state.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RenterGroupTitle(
          icon: Icons.fact_check_outlined,
          title: 'Xác nhận phân công',
        ),
        RenterInfoGroup(
          rows: [
            RenterInfoRow(
              icon: Icons.person_outline_rounded,
              label: 'Họ và tên',
              value: draft.fullName.trim(),
            ),
            RenterInfoRow(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: draft.email.trim(),
            ),
            RenterInfoRow(
              icon: Icons.call_outlined,
              label: 'Số điện thoại',
              value: draft.phone.trim().isEmpty
                  ? 'Chưa có'
                  : draft.phone.trim(),
            ),
            RenterInfoRow(
              icon: Icons.apartment_rounded,
              label: 'Nhà trọ',
              value: draft.assignedPropertyIds.isEmpty
                  ? 'Chưa chọn'
                  : state.properties
                        .where(
                          (property) =>
                              draft.assignedPropertyIds.contains(property.id),
                        )
                        .map((property) => property.name)
                        .join(', '),
            ),
            RenterInfoRow(
              icon: Icons.shield_outlined,
              label: 'Quyền được cấp',
              value: draft.permissions.isEmpty
                  ? 'Chưa cấp quyền nào'
                  : draft.permissions.map((p) => p.title).join(', '),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Lời mời cần được kích hoạt bằng email đã xác minh trước ngày hết hạn.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.amber),
        ),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.current});

  final ManagerFormStep current;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    const labels = ['Thông tin', 'Phân quyền', 'Xác nhận'];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0)
            Expanded(
              child: Divider(
                color: i <= current.index ? palette.blue : palette.border,
              ),
            ),
          Column(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: i <= current.index
                    ? palette.blue
                    : palette.surface,
                child: i < current.index
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: Colors.white,
                      )
                    : Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: i == current.index
                              ? Colors.white
                              : palette.muted,
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                labels[i],
                style: theme.textTheme.labelSmall?.copyWith(
                  color: i <= current.index ? palette.text : palette.muted,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
