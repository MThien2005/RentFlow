import 'package:flutter/material.dart';

import '../../../../core/utils/vn_format.dart';
import '../../domain/entities/room_records.dart';
import 'room_ui.dart';

class RoomFormData {
  const RoomFormData({
    required this.code,
    required this.propertyId,
    required this.floor,
    required this.areaSqm,
    required this.rentVnd,
    required this.type,
  });

  final String code;
  final String propertyId;
  final int floor;
  final double areaSqm;
  final int rentVnd;
  final String type;
}

class RoomEditorDialog extends StatefulWidget {
  const RoomEditorDialog({
    required this.properties,
    this.initialPropertyId,
    this.room,
    super.key,
  });

  final List<PropertyRecord> properties;
  final String? initialPropertyId;
  final RoomRecord? room;

  @override
  State<RoomEditorDialog> createState() => _RoomEditorDialogState();
}

class _RoomEditorDialogState extends State<RoomEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _floorController;
  late final TextEditingController _areaController;
  late final TextEditingController _rentController;
  late String _propertyId;
  late String _type;

  @override
  void initState() {
    super.initState();
    final room = widget.room;
    _codeController = TextEditingController(text: room?.code);
    _floorController = TextEditingController(text: '${room?.floor ?? 1}');
    _areaController = TextEditingController(
      text: room == null ? '' : room.areaSqm.toStringAsFixed(0),
    );
    _rentController = TextEditingController(
      text: room == null ? '' : formatVndDigits(room.rentVnd),
    );
    _propertyId =
        room?.propertyId ??
        widget.initialPropertyId ??
        widget.properties.first.id;
    _type = room?.type ?? 'Phòng đơn';
  }

  @override
  void dispose() {
    _codeController.dispose();
    _floorController.dispose();
    _areaController.dispose();
    _rentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.room != null;
    return AlertDialog(
      backgroundColor: RoomPalette.of(context).surface,
      surfaceTintColor: Colors.transparent,
      title: Text(
        editing ? 'Chỉnh sửa phòng' : 'Thêm phòng',
        style: TextStyle(color: RoomPalette.of(context).text),
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(
                  _codeController,
                  'Mã phòng',
                  required: true,
                  capitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _propertyId,
                  decoration: _decoration('Nhà trọ'),
                  dropdownColor: RoomPalette.of(context).surfaceRaised,
                  items: [
                    for (final property in widget.properties)
                      DropdownMenuItem(
                        value: property.id,
                        child: Text(property.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _propertyId = value);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _type,
                  decoration: _decoration('Loại phòng'),
                  dropdownColor: RoomPalette.of(context).surfaceRaised,
                  items: const [
                    DropdownMenuItem(
                      value: 'Phòng đơn',
                      child: Text('Phòng đơn'),
                    ),
                    DropdownMenuItem(
                      value: 'Phòng có gác',
                      child: Text('Phòng có gác'),
                    ),
                    DropdownMenuItem(value: 'Studio', child: Text('Studio')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _type = value);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        _floorController,
                        'Tầng',
                        number: true,
                        required: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        _areaController,
                        'Diện tích (m²)',
                        number: true,
                        required: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _field(
                  _rentController,
                  'Giá thuê mỗi tháng (đ)',
                  number: true,
                  required: true,
                  currency: true,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: RoomPalette.of(context).blue,
          ),
          child: Text(editing ? 'Lưu thay đổi' : 'Thêm phòng'),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    bool number = false,
    bool currency = false,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    return TextFormField(
      controller: controller,
      textCapitalization: capitalization,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      inputFormatters: currency ? const [VndInputFormatter()] : null,
      style: TextStyle(color: RoomPalette.of(context).text),
      decoration: _decoration(label),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return 'Vui lòng nhập $label.';
        if (currency && text.isNotEmpty && parseVndAmount(text) == null) {
          return 'Vui lòng nhập số tiền hợp lệ.';
        }
        if (number &&
            !currency &&
            text.isNotEmpty &&
            num.tryParse(text) == null) {
          return 'Vui lòng nhập số hợp lệ.';
        }
        if (number &&
            text.isNotEmpty &&
            (currency
                ? (parseVndAmount(text) ?? 0) <= 0
                : num.parse(text) <= 0)) {
          return 'Giá trị phải lớn hơn 0.';
        }
        return null;
      },
    );
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: RoomPalette.of(context).muted),
    filled: true,
    fillColor: RoomPalette.of(context).background,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: RoomPalette.of(context).border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: RoomPalette.of(context).border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: RoomPalette.of(context).blue),
    ),
  );

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      RoomFormData(
        code: _codeController.text.trim(),
        propertyId: _propertyId,
        floor: int.parse(_floorController.text),
        areaSqm: double.parse(_areaController.text),
        rentVnd: parseVndAmount(_rentController.text)!,
        type: _type,
      ),
    );
  }
}
