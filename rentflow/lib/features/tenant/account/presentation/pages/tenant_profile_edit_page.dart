import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../contract/presentation/widgets/tenant_contract_card.dart';
import '../../domain/entities/tenant_profile.dart';
import '../../domain/usecases/update_tenant_profile.dart';
import '../bloc/tenant_account_cubit.dart';
import '../widgets/tenant_account_widgets.dart';

typedef AvatarPicker = Future<String?> Function();

Future<String?> pickAvatar() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    imageQuality: 85,
  );
  return file?.path;
}

class TenantProfileEditPage extends StatefulWidget {
  const TenantProfileEditPage({this.pickAvatarImage = pickAvatar, super.key});

  final AvatarPicker pickAvatarImage;

  @override
  State<TenantProfileEditPage> createState() => _TenantProfileEditPageState();
}

class _TenantProfileEditPageState extends State<TenantProfileEditPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  DateTime? _birthDate;
  TenantGender? _gender = TenantGender.male;
  String? _avatarPath;
  bool _extendedFieldsEditable = true;
  bool _filled = false;
  bool _submitted = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _fill(TenantProfile profile) {
    if (_filled) return;
    _filled = true;
    _name.text = profile.fullName;
    _phone.text = profile.phone;
    _birthDate = profile.birthDate;
    _gender = profile.gender;
    _avatarPath = profile.avatarPath;
    _extendedFieldsEditable = profile.extendedFieldsEditable;
  }

  Future<void> _pickAvatar() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await widget.pickAvatarImage();
      if (path != null && mounted) setState(() => _avatarPath = path);
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Không thể truy cập thư viện ảnh.')),
        );
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(2000),
      firstDate: DateTime(1940),
      lastDate: now,
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  void _save(TenantProfile profile) {
    setState(() => _submitted = true);
    if (UpdateTenantProfile.validateName(_name.text) != null ||
        UpdateTenantProfile.validatePhone(_phone.text) != null ||
        (profile.extendedFieldsEditable && _birthDate == null)) {
      return;
    }
    context.read<TenantAccountCubit>().save(
      profile.copyWith(
        fullName: _name.text,
        phone: _phone.text,
        birthDate: _birthDate,
        gender: _gender,
        avatarPath: _avatarPath,
      ),
    );
  }

  void _onState(BuildContext context, TenantAccountState state) {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (state.status == TenantAccountStatus.saved) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã lưu thay đổi thành công.')),
      );
      Navigator.of(context).maybePop();
    } else if (state.status == TenantAccountStatus.failure &&
        state.profile != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(state.message ?? 'Không thể lưu thay đổi.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Chỉnh sửa thông tin',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<TenantAccountCubit, TenantAccountState>(
          listener: _onState,
          builder: (context, state) {
            final profile = state.profile;
            if (profile == null) {
              return Center(
                child: state.status == TenantAccountStatus.failure
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(state.message ?? 'Không thể tải hồ sơ.'),
                          TextButton(
                            onPressed: () =>
                                context.read<TenantAccountCubit>().load(
                                  context.read<AuthCubit>().currentUser!.id,
                                ),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(),
              );
            }
            _fill(profile);
            return _form(context, state, profile);
          },
        ),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    TenantAccountState state,
    TenantProfile profile,
  ) {
    final theme = Theme.of(context);
    final saving = state.status == TenantAccountStatus.saving;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: TenantAvatar(
                        path: _avatarPath,
                        size: 104,
                        onCameraTap: saving || !profile.avatarEditable
                            ? null
                            : _pickAvatar,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _label(
                      context,
                      Icons.person_outline_rounded,
                      'Họ và tên',
                      true,
                    ),
                    TextField(
                      controller: _name,
                      enabled: !saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        errorText: _submitted
                            ? UpdateTenantProfile.validateName(_name.text)
                            : null,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _label(
                      context,
                      Icons.phone_outlined,
                      'Số điện thoại',
                      true,
                    ),
                    TextField(
                      controller: _phone,
                      enabled: !saving,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        errorText: _submitted
                            ? UpdateTenantProfile.validatePhone(_phone.text)
                            : null,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _label(context, Icons.mail_outline_rounded, 'Email', false),
                    TextFormField(initialValue: profile.email, enabled: false),
                    const SizedBox(height: 14),
                    _label(context, Icons.cake_outlined, 'Ngày sinh', false),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: saving || !_extendedFieldsEditable
                          ? null
                          : _pickDate,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          suffixIcon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                          ),
                          errorText:
                              _submitted &&
                                  _birthDate == null &&
                                  _extendedFieldsEditable
                              ? 'Vui lòng chọn ngày sinh.'
                              : null,
                        ),
                        child: Text(
                          profile.birthDateConflict
                              ? 'Thông tin không thống nhất'
                              : _birthDate == null
                              ? 'Chưa cập nhật'
                              : formatDate(_birthDate!),
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _label(context, Icons.wc_rounded, 'Giới tính', false),
                    Row(
                      children: [
                        for (final entry in const [
                          (TenantGender.male, 'Nam'),
                          (TenantGender.female, 'Nữ'),
                        ])
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: entry.$1 == TenantGender.male ? 10 : 0,
                              ),
                              child: _GenderOption(
                                label: entry.$2,
                                selected: _gender == entry.$1,
                                onTap: saving || !_extendedFieldsEditable
                                    ? null
                                    : () => setState(() => _gender = entry.$1),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (!_extendedFieldsEditable && _gender == null) ...[
                      const SizedBox(height: 4),
                      Text(
                        profile.genderConflict
                            ? 'Thông tin không thống nhất'
                            : 'Chưa cập nhật',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: TenantGradientButton(
                label: 'Lưu thay đổi',
                icon: Icons.save_outlined,
                loading: saving,
                onPressed: () => _save(profile),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(
    BuildContext context,
    IconData icon,
    String text,
    bool required,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Text.rich(
            TextSpan(
              text: text,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              children: [
                if (required)
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GenderOption extends StatelessWidget {
  const _GenderOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected
            ? colors.primary.withValues(alpha: .14)
            : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle, size: 18, color: colors.primary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
