import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/room_records.dart';
import '../../../../core/utils/vn_format.dart';
import 'room_ui.dart';

class FormHeader extends StatelessWidget {
  const FormHeader({required this.title, required this.onBack, super.key});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(4, topInset + 2, 8, 5),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: RoomPalette.of(context).border),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Quay lại',
            onPressed: onBack,
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: RoomPalette.of(context).text,
              size: 19,
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: RoomPalette.of(context).text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class PhotoPicker extends StatelessWidget {
  const PhotoPicker({super.key});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chọn ảnh là placeholder — chưa lưu ảnh.'),
          ),
        );
      },
      borderRadius: BorderRadius.circular(15),
      child: Container(
        height: 130,
        width: double.infinity,
        decoration: BoxDecoration(
          color: RoomPalette.of(context).surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: RoomPalette.of(context).border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: RoomPalette.of(context).blue.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.image_outlined,
                color: RoomPalette.of(context).blue,
                size: 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Thêm ảnh phòng',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: RoomPalette.of(context).secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PropertyField extends StatelessWidget {
  const PropertyField({
    required this.properties,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final List<PropertyRecord> properties;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final safeValue = properties.any((property) => property.id == value)
        ? value
        : null;
    return DropdownButtonFormField<String>(
      initialValue: safeValue,
      decoration: roomFieldDecoration(context, 'Nhà trọ'),
      dropdownColor: RoomPalette.of(context).surfaceRaised,
      items: [
        for (final property in properties)
          DropdownMenuItem(value: property.id, child: Text(property.name)),
      ],
      onChanged: (newValue) {
        if (newValue != null) onChanged(newValue);
      },
    );
  }
}

class RoomTextField extends StatelessWidget {
  const RoomTextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.required = false,
    this.suffix,
    this.keyboardType,
    this.prefixIcon,
    this.maxLines = 1,
    this.inputFormatters,
    this.currency = false,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool required;
  final String? suffix;
  final TextInputType? keyboardType;
  final IconData? prefixIcon;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final bool currency;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: currency ? const [VndInputFormatter()] : inputFormatters,
      maxLines: maxLines,
      style: TextStyle(color: RoomPalette.of(context).text),
      decoration: roomFieldDecoration(
        context,
        label,
        hint: hint,
        suffix: suffix,
        prefixIcon: prefixIcon,
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return 'Vui lòng nhập $label.';
        if (currency && text.isNotEmpty && parseVndAmount(text) == null) {
          return 'Vui lòng nhập số tiền hợp lệ.';
        }
        if (!currency &&
            keyboardType == TextInputType.number &&
            text.isNotEmpty &&
            int.tryParse(text) == null) {
          return 'Vui lòng nhập số hợp lệ.';
        }
        return null;
      },
    );
  }
}

InputDecoration roomFieldDecoration(
  BuildContext context,
  String label, {
  String? hint,
  String? suffix,
  IconData? prefixIcon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixText: suffix,
    suffixStyle: TextStyle(color: RoomPalette.of(context).secondary),
    labelStyle: TextStyle(color: RoomPalette.of(context).muted),
    hintStyle: TextStyle(color: RoomPalette.of(context).muted),
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, color: RoomPalette.of(context).secondary, size: 20),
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
}
