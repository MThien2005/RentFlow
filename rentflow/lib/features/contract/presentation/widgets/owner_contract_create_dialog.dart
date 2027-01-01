import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/vn_format.dart'
    show VndInputFormatter, formatVndDigits, parseVndAmount;
import '../../../room/domain/entities/room_records.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_contract.dart';
import '../bloc/owner_contract_create_cubit.dart';

class OwnerContractCreateDialog extends StatefulWidget {
  const OwnerContractCreateDialog({
    required this.inventory,
    required this.initialRoom,
    super.key,
  });

  final RoomInventory inventory;
  final RoomRecord initialRoom;

  @override
  State<OwnerContractCreateDialog> createState() =>
      _OwnerContractCreateDialogState();
}

class _OwnerContractCreateDialogState extends State<OwnerContractCreateDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _rent = TextEditingController();
  final _deposit = TextEditingController();
  final _note = TextEditingController();
  late String _propertyId;
  String? _roomId;
  late DateTime _endDate;

  @override
  void initState() {
    super.initState();
    _propertyId = widget.initialRoom.propertyId;
    _roomId = widget.initialRoom.id;
    _rent.text = formatVndDigits(widget.initialRoom.rentVnd);
    final now = DateTime.now();
    _endDate = DateTime(now.year + 1, now.month, now.day);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _rent.dispose();
    _deposit.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _selectEndDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day + 1);
    final selected = await showDatePicker(
      context: context,
      initialDate: _endDate.isBefore(first) ? first : _endDate,
      firstDate: first,
      lastDate: DateTime(now.year + 50),
    );
    if (selected != null && mounted) setState(() => _endDate = selected);
  }

  Future<bool> _confirmTenant(ContractTenant tenant) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: RoomPalette.of(context).surface,
            title: const Text('Người thuê đã tồn tại'),
            content: Text(
              'Số điện thoại này thuộc hồ sơ ${tenant.name}. '
              'Dùng lại hồ sơ này cho hợp đồng?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Dùng lại'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false) || _roomId == null) return;
    context.read<OwnerContractCreateCubit>().save(
      ContractDraft(
        propertyId: _propertyId,
        roomId: _roomId!,
        tenantName: _name.text.trim(),
        tenantPhone: _phone.text.trim(),
        endDate: _endDate,
        monthlyRent: parseVndAmount(_rent.text)!,
        depositAmount: parseVndAmount(_deposit.text)!,
        note: _note.text.trim(),
      ),
      _confirmTenant,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rooms = widget.inventory.rooms
        .where(
          (room) =>
              room.propertyId == _propertyId &&
              room.status == RoomStatus.vacant &&
              !room.archived,
        )
        .toList();
    return BlocConsumer<OwnerContractCreateCubit, OwnerContractCreateState>(
      listener: (context, state) {
        if (state is OwnerContractCreateSuccess) {
          Navigator.of(context).pop(state.contractId);
        }
      },
      builder: (context, state) {
        final saving = state is OwnerContractCreateSaving;
        return PopScope(
          canPop: !saving,
          child: AlertDialog(
            backgroundColor: RoomPalette.of(context).surface,
            title: const Text('Tạo hợp đồng mới'),
            content: SingleChildScrollView(
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _propertyId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Nhà trọ'),
                      items: [
                        for (final property
                            in widget.inventory.properties.where(
                              (property) =>
                                  property.status == PropertyStatus.active,
                            ))
                          DropdownMenuItem(
                            value: property.id,
                            child: Text(
                              property.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: saving
                          ? null
                          : (value) => setState(() {
                              if (value == null) return;
                              _propertyId = value;
                              _roomId = null;
                              _rent.clear();
                            }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_propertyId),
                      initialValue: _roomId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Phòng trống',
                      ),
                      items: [
                        for (final room in rooms)
                          DropdownMenuItem(
                            value: room.id,
                            child: Text(
                              room.code,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      validator: (value) =>
                          value == null ? 'Chọn phòng trống.' : null,
                      onChanged: saving
                          ? null
                          : (value) => setState(() {
                              _roomId = value;
                              final selected = rooms.where(
                                (room) => room.id == value,
                              );
                              _rent.text = selected.isEmpty
                                  ? ''
                                  : formatVndDigits(selected.first.rentVnd);
                            }),
                    ),
                    const SizedBox(height: 12),
                    _field(
                      _name,
                      'Họ và tên',
                      saving,
                      validator: (value) => value.trim().length < 2
                          ? 'Vui lòng nhập họ và tên.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _field(
                      _phone,
                      'Số điện thoại',
                      saving,
                      keyboard: TextInputType.phone,
                      validator: (value) =>
                          RegExp(
                            r'^0\d{9}$',
                          ).hasMatch(value.replaceAll(RegExp(r'\s'), ''))
                          ? null
                          : 'Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.',
                    ),
                    const SizedBox(height: 12),
                    _field(_rent, 'Giá thuê (đ/tháng)', saving, currency: true),
                    const SizedBox(height: 12),
                    _field(_deposit, 'Tiền cọc (đ)', saving, currency: true),
                    const SizedBox(height: 12),
                    Text(
                      'Hiệu lực: ngay khi lưu',
                      style: TextStyle(
                        color: RoomPalette.of(context).secondary,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: saving ? null : _selectEndDate,
                      icon: const Icon(Icons.event_outlined),
                      label: Text('Ngày kết thúc: ${formatDate(_endDate)}'),
                    ),
                    _field(_note, 'Ghi chú', saving, optional: true),
                    if (state is OwnerContractCreateFailure) ...[
                      const SizedBox(height: 12),
                      Text(
                        state.message,
                        style: TextStyle(color: RoomPalette.of(context).red),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: saving ? null : _save,
                child: Text(saving ? 'Đang lưu...' : 'Tạo hợp đồng'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    bool saving, {
    TextInputType? keyboard,
    bool currency = false,
    bool optional = false,
    String? Function(String value)? validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !saving,
      keyboardType: currency ? TextInputType.number : keyboard,
      inputFormatters: currency ? const [VndInputFormatter()] : null,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        final text = value ?? '';
        if (validator != null) return validator(text);
        if (currency && parseVndAmount(text) == null) {
          return 'Vui lòng nhập số tiền hợp lệ.';
        }
        if (!optional && text.trim().isEmpty) return 'Vui lòng nhập $label.';
        return null;
      },
    );
  }
}
