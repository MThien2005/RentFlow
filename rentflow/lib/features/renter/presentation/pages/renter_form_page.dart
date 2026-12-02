import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/vn_format.dart'
    show VndInputFormatter, formatVndDigits, parseVndAmount;
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/renter_records.dart';
import '../../domain/usecases/save_renter.dart';
import '../bloc/renter_form_cubit.dart';
import '../widgets/renter_widgets.dart';

class RenterFormPage extends StatefulWidget {
  const RenterFormPage({super.key});

  @override
  State<RenterFormPage> createState() => _RenterFormPageState();
}

class _RenterFormPageState extends State<RenterFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _nationalId = TextEditingController();
  final _hometown = TextEditingController();
  final _deposit = TextEditingController();
  DateTime? _birthDate;
  RenterGender _gender = RenterGender.male;
  String? _roomId;
  bool _birthDateError = false;
  bool _prefilled = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _nationalId.dispose();
    _hometown.dispose();
    _deposit.dispose();
    super.dispose();
  }

  void _prefill(RenterProfile profile) {
    if (_prefilled) return;
    _prefilled = true;
    _name.text = profile.fullName;
    _phone.text = profile.phone;
    _email.text = profile.email;
    _nationalId.text = profile.nationalId;
    _hometown.text = profile.hometown;
    _birthDate = profile.birthDate;
    _gender = profile.gender;
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 25),
      firstDate: DateTime(1940),
      lastDate: now,
      helpText: 'Chọn ngày sinh',
    );
    if (picked != null) {
      setState(() {
        _birthDate = picked;
        _birthDateError = false;
      });
    }
  }

  void _submit(RenterFormCubit cubit) {
    final valid = _formKey.currentState!.validate();
    final birthError = SaveRenter.validateBirthDate(_birthDate);
    setState(() => _birthDateError = birthError != null);
    if (!valid || birthError != null) return;
    cubit.save(
      RenterDraft(
        fullName: _name.text,
        phone: _phone.text,
        email: _email.text,
        birthDate: _birthDate!,
        gender: _gender,
        nationalId: _nationalId.text,
        hometown: _hometown.text,
        roomId: _roomId,
        depositVnd: parseVndAmount(_deposit.text) ?? 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final cubit = context.read<RenterFormCubit>();
    return BlocConsumer<RenterFormCubit, RenterFormState>(
      listener: (context, state) {
        final initial = state.initial;
        if (state.status == RenterFormStatus.ready && initial != null) {
          setState(() => _prefill(initial));
        }
        if (state.status == RenterFormStatus.saved) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                cubit.isEditing
                    ? 'Đã cập nhật thông tin người thuê.'
                    : 'Đã thêm người thuê.',
              ),
            ),
          );
          Navigator.of(context).pop(true);
        } else if (state.status == RenterFormStatus.failure) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text(state.message ?? 'Không thể lưu.')),
            );
        }
      },
      builder: (context, state) {
        final saving = state.status == RenterFormStatus.saving;
        return Scaffold(
          backgroundColor: palette.background,
          appBar: AppBar(
            backgroundColor: palette.background,
            surfaceTintColor: Colors.transparent,
            centerTitle: true,
            title: Text(
              cubit.isEditing ? 'Chỉnh sửa người thuê' : 'Thêm người thuê',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w800,
              ),
            ),
            leading: IconButton(
              tooltip: 'Quay lại',
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          body: switch (state.status) {
            RenterFormStatus.loading => Center(
              child: CircularProgressIndicator(color: palette.blue),
            ),
            RenterFormStatus.loadFailed => RenterMessage(
              icon: Icons.error_outline_rounded,
              title: state.message ?? 'Không thể tải biểu mẫu.',
              actionLabel: 'Thử lại',
              onAction: cubit.load,
            ),
            _ => _form(context, state, cubit, palette, saving),
          },
        );
      },
    );
  }

  Widget _form(
    BuildContext context,
    RenterFormState state,
    RenterFormCubit cubit,
    RoomPalette palette,
    bool saving,
  ) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: RenterAvatar(
                      name: _name.text.isEmpty ? '?' : _name.text,
                      size: 76,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const RenterGroupTitle(
                    icon: Icons.person_outline_rounded,
                    title: 'Thông tin cá nhân',
                  ),
                  _field(
                    palette,
                    controller: _name,
                    label: 'Họ và tên',
                    icon: Icons.badge_outlined,
                    capitalization: TextCapitalization.words,
                    validator: (v) => SaveRenter.validateName(v ?? ''),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  _field(
                    palette,
                    controller: _phone,
                    label: 'Số điện thoại',
                    icon: Icons.phone_outlined,
                    keyboard: TextInputType.phone,
                    validator: (v) => SaveRenter.validatePhone(v ?? ''),
                  ),
                  const SizedBox(height: 12),
                  _field(
                    palette,
                    controller: _email,
                    label: 'Email',
                    icon: Icons.mail_outline_rounded,
                    keyboard: TextInputType.emailAddress,
                    validator: (v) => SaveRenter.validateEmail(v ?? ''),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickBirthDate,
                    child: InputDecorator(
                      decoration:
                          _decoration(
                            palette,
                            'Ngày sinh',
                            Icons.cake_outlined,
                          ).copyWith(
                            errorText: _birthDateError
                                ? SaveRenter.validateBirthDate(_birthDate)
                                : null,
                          ),
                      child: Text(
                        _birthDate == null
                            ? 'Chọn ngày sinh'
                            : formatDate(_birthDate!),
                        style: TextStyle(
                          color: _birthDate == null
                              ? palette.muted
                              : palette.text,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Giới tính',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: palette.secondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final gender in RenterGender.values) ...[
                        if (gender != RenterGender.values.first)
                          const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceChip(
                            selected: _gender == gender,
                            showCheckmark: false,
                            label: SizedBox(
                              width: double.infinity,
                              child: Text(
                                renterGenderLabel(gender),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            labelStyle: TextStyle(
                              color: _gender == gender
                                  ? Colors.white
                                  : palette.text,
                              fontWeight: FontWeight.w700,
                            ),
                            selectedColor: palette.blue,
                            backgroundColor: palette.surface,
                            side: BorderSide(
                              color: _gender == gender
                                  ? palette.blue
                                  : palette.border,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            onSelected: (_) => setState(() => _gender = gender),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  _field(
                    palette,
                    controller: _nationalId,
                    label: 'CCCD',
                    icon: Icons.credit_card_outlined,
                    keyboard: TextInputType.number,
                    validator: (v) => SaveRenter.validateNationalId(v ?? ''),
                  ),
                  const SizedBox(height: 12),
                  _field(
                    palette,
                    controller: _hometown,
                    label: 'Quê quán',
                    icon: Icons.location_on_outlined,
                    capitalization: TextCapitalization.words,
                    validator: (v) => SaveRenter.validateHometown(v ?? ''),
                  ),
                  if (!cubit.isEditing) ...[
                    const SizedBox(height: 24),
                    const RenterGroupTitle(
                      icon: Icons.home_outlined,
                      title: 'Thông tin thuê',
                    ),
                    if (state.vacantRooms.isEmpty)
                      RoomPanel(
                        child: Text(
                          'Hiện không còn phòng trống để thêm người thuê.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: palette.secondary,
                          ),
                        ),
                      )
                    else ...[
                      DropdownButtonFormField<String>(
                        initialValue: _roomId,
                        isExpanded: true,
                        dropdownColor: palette.surface,
                        style: TextStyle(color: palette.text),
                        decoration: _decoration(
                          palette,
                          'Phòng trống',
                          Icons.meeting_room_outlined,
                        ),
                        validator: (v) =>
                            v == null ? 'Vui lòng chọn phòng trống.' : null,
                        items: [
                          for (final room in state.vacantRooms)
                            DropdownMenuItem(
                              value: room.roomId,
                              child: Text(
                                '${room.label} · ${formatVnd(room.rentVnd)} đ/tháng',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) => setState(() {
                          _roomId = value;
                          final room = state.vacantRooms.firstWhere(
                            (item) => item.roomId == value,
                          );
                          _deposit.text = formatVndDigits(room.rentVnd * 2);
                        }),
                      ),
                      const SizedBox(height: 12),
                      _field(
                        palette,
                        controller: _deposit,
                        label: 'Tiền đặt cọc (đ)',
                        icon: Icons.layers_outlined,
                        keyboard: TextInputType.number,
                        formatters: const [VndInputFormatter()],
                      ),
                    ],
                  ],
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed:
                        saving ||
                            (!cubit.isEditing && state.vacantRooms.isEmpty)
                        ? null
                        : () => _submit(cubit),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.blue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                    ),
                    child: saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            cubit.isEditing
                                ? 'Lưu thay đổi'
                                : 'Thêm người thuê',
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    RoomPalette palette, {
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? formatters,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    textCapitalization: capitalization,
    inputFormatters: formatters,
    validator: validator,
    onChanged: onChanged,
    style: TextStyle(color: palette.text),
    decoration: _decoration(palette, label, icon),
  );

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
      labelStyle: TextStyle(color: palette.muted),
      prefixIcon: Icon(icon, color: palette.muted, size: 20),
      filled: true,
      fillColor: palette.surface,
      border: border(palette.border),
      enabledBorder: border(palette.border),
      focusedBorder: border(palette.blue),
      errorBorder: border(palette.red),
      focusedErrorBorder: border(palette.red),
    );
  }
}
