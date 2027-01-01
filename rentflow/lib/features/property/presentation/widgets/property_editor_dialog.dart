import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../room/domain/entities/room_records.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import 'property_image_picker.dart';
import 'property_ui.dart';

class PropertyFormData {
  const PropertyFormData({
    required this.name,
    required this.address,
    required this.floorCount,
    required this.status,
    required this.hasUnstoredImage,
  });

  final String name;
  final String address;
  final int floorCount;
  final PropertyStatus status;
  final bool hasUnstoredImage;
}

class PropertyEditorDialog extends StatefulWidget {
  const PropertyEditorDialog({
    this.property,
    this.pickImage = pickPropertyImage,
    this.readImage = readPropertyImage,
    super.key,
  });

  final PropertyRecord? property;
  final PickPropertyImage pickImage;
  final ReadPropertyImage readImage;

  @override
  State<PropertyEditorDialog> createState() => _PropertyEditorDialogState();
}

class _PropertyEditorDialogState extends State<PropertyEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _floorController;
  late PropertyStatus _status;
  Uint8List? _selectedImage;
  bool _pickingImage = false;
  String? _imageError;

  @override
  void initState() {
    super.initState();
    final property = widget.property;
    _nameController = TextEditingController(text: property?.name);
    _addressController = TextEditingController(text: property?.address);
    _floorController = TextEditingController(
      text: property == null ? '1' : property.floorCount?.toString() ?? '',
    );
    _status = property?.status ?? PropertyStatus.active;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _floorController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.property != null;
    final palette = RoomPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 430,
          maxHeight: MediaQuery.sizeOf(context).height * .84,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _dialogHeader(editing: editing, palette: palette, isDark: isDark),
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _imageField(palette),
                      const SizedBox(height: 14),
                      _field(
                        _nameController,
                        'Tên nhà trọ',
                        hint: 'Nhập tên nhà trọ',
                        icon: Icons.home_work_outlined,
                      ),
                      const SizedBox(height: 14),
                      _field(
                        _addressController,
                        'Địa chỉ',
                        hint: 'Nhập địa chỉ chi tiết',
                        icon: Icons.location_on_outlined,
                        capitalization: TextCapitalization.sentences,
                      ),
                      const SizedBox(height: 14),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final floorField = _floorField();
                          final statusField = _statusField(palette);
                          if (constraints.maxWidth < 330) {
                            return Column(
                              children: [
                                floorField,
                                const SizedBox(height: 14),
                                statusField,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 132, child: floorField),
                              const SizedBox(width: 12),
                              Expanded(child: statusField),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 18),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.text,
                        backgroundColor: palette.surfaceRaised,
                        side: BorderSide(color: palette.border),
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Hủy'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _pickingImage ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.blue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: Icon(
                        editing ? Icons.check_rounded : Icons.add_rounded,
                        size: 19,
                      ),
                      label: Text(editing ? 'Lưu thay đổi' : 'Thêm nhà trọ'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imageField(RoomPalette palette) {
    final existing = widget.property?.photoAssets.firstOrNull;
    final hasPreview = _selectedImage != null || existing != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ảnh nhà trọ',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: palette.surfaceRaised,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: _selectedImage != null
                      ? Image.memory(_selectedImage!, fit: BoxFit.cover)
                      : existing != null
                      ? PropertyPhoto(
                          asset: existing,
                          width: 88,
                          height: 88,
                          borderRadius: 0,
                        )
                      : ColoredBox(
                          color: palette.surface,
                          child: Icon(
                            Icons.image_outlined,
                            color: palette.muted,
                            size: 32,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextButton.icon(
                      onPressed: _pickingImage ? null : _pickImage,
                      icon: _pickingImage
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.photo_library_outlined, size: 19),
                      label: Text(
                        _pickingImage
                            ? 'Đang xử lý...'
                            : hasPreview
                            ? 'Thay ảnh'
                            : 'Chọn ảnh nhà trọ',
                      ),
                    ),
                    if (_selectedImage != null)
                      TextButton.icon(
                        onPressed: _pickingImage
                            ? null
                            : () => setState(() {
                                _selectedImage = null;
                                _imageError = null;
                              }),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('Xóa ảnh đã chọn'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _imageError ??
              (_selectedImage != null
                  ? existing != null
                        ? 'Ảnh mới chỉ xem trước; ảnh đã lưu không thay đổi.'
                        : 'Ảnh chỉ được xem trước, chưa được lưu và sẽ mất khi đóng form.'
                  : existing != null
                  ? 'Chưa thể thay hoặc xóa ảnh đã lưu.'
                  : 'Chưa hỗ trợ lưu ảnh. Bạn vẫn có thể chọn để xem trước.'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: _imageError == null ? palette.secondary : palette.red,
          ),
        ),
      ],
    );
  }

  Future<void> _pickImage() async {
    setState(() {
      _pickingImage = true;
      _imageError = null;
    });
    try {
      final file = await widget.pickImage();
      if (file == null) return;
      final bytes = await widget.readImage(file);
      if (mounted) setState(() => _selectedImage = bytes);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _imageError =
              'Không thể mở thư viện ảnh (${error.code}). Hãy kiểm tra quyền truy cập.',
        );
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _imageError = error.message);
    } catch (error) {
      if (mounted) setState(() => _imageError = 'Không thể xử lý ảnh: $error');
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  Widget _dialogHeader({
    required bool editing,
    required RoomPalette palette,
    required bool isDark,
  }) {
    return SizedBox(
      height: 112,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            isDark
                ? 'assets/images/rentflow_login_hero.png'
                : 'assets/images/rentflow_login_hero_day.png',
            fit: BoxFit.cover,
            alignment: const Alignment(.78, .2),
            errorBuilder: (context, error, stackTrace) =>
                ColoredBox(color: palette.surfaceRaised),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  palette.surface.withValues(alpha: .98),
                  palette.surface.withValues(alpha: .94),
                  palette.surface.withValues(alpha: .42),
                  palette.surface.withValues(alpha: .12),
                ],
                stops: const [0, .48, .76, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 12, 18),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.blue.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.home_work_outlined,
                    color: palette.blue,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    editing ? 'Chỉnh sửa nhà trọ' : 'Thêm nhà trọ',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(context),
                  style: IconButton.styleFrom(
                    foregroundColor: palette.text,
                    backgroundColor: palette.surface.withValues(alpha: .88),
                    fixedSize: const Size(40, 40),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    final palette = RoomPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(icon, label, palette),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: capitalization,
          style: TextStyle(color: palette.text),
          decoration: _decoration(hint),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) return 'Vui lòng nhập $label.';
            if (text.length > (label == 'Tên nhà trọ' ? 120 : 500)) {
              return '$label quá dài.';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _floorField() {
    final palette = RoomPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(Icons.layers_outlined, 'Số tầng', palette),
        TextFormField(
          controller: _floorController,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: TextStyle(color: palette.text, fontWeight: FontWeight.w600),
          decoration: _decoration('1').copyWith(
            contentPadding: EdgeInsets.zero,
            prefixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 48,
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 48,
            ),
            prefixIcon: IconButton(
              tooltip: 'Giảm số tầng',
              onPressed: () => _adjustFloor(-1),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 38, height: 46),
              icon: const Icon(Icons.remove_rounded, size: 18),
              color: palette.secondary,
            ),
            suffixIcon: IconButton(
              tooltip: 'Tăng số tầng',
              onPressed: () => _adjustFloor(1),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 38, height: 46),
              icon: const Icon(Icons.add_rounded, size: 18),
              color: palette.blue,
            ),
          ),
          validator: (value) {
            final floors = int.tryParse(value?.trim() ?? '');
            if (floors == null || floors < 1 || floors > 200) {
              return 'Số tầng phải từ 1 đến 200.';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _statusField(RoomPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(Icons.apartment_rounded, 'Trạng thái', palette),
        DropdownButtonFormField<PropertyStatus>(
          initialValue: _status,
          isExpanded: true,
          dropdownColor: palette.surface,
          style: TextStyle(color: palette.text),
          iconEnabledColor: palette.muted,
          decoration: _decoration('Chọn trạng thái'),
          items: const [
            DropdownMenuItem(
              value: PropertyStatus.active,
              child: Text('Đang hoạt động'),
            ),
            DropdownMenuItem(
              value: PropertyStatus.inactive,
              child: Text('Ngừng hoạt động'),
            ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _status = value);
          },
        ),
      ],
    );
  }

  Widget _fieldLabel(IconData icon, String label, RoomPalette palette) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: palette.text),
          const SizedBox(width: 7),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            '*',
            style: TextStyle(color: palette.red, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: RoomPalette.of(context).muted),
    filled: true,
    isDense: true,
    fillColor: RoomPalette.of(context).surfaceRaised,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: RoomPalette.of(context).border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: RoomPalette.of(context).border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: RoomPalette.of(context).blue, width: 1.5),
    ),
  );

  void _adjustFloor(int delta) {
    final current = int.tryParse(_floorController.text) ?? 1;
    final next = current + delta < 1 ? 1 : current + delta;
    _floorController.value = TextEditingValue(
      text: '$next',
      selection: TextSelection.collapsed(offset: '$next'.length),
    );
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      PropertyFormData(
        name: _nameController.text.trim(),
        address: _addressController.text.trim(),
        floorCount: int.parse(_floorController.text),
        status: _status,
        hasUnstoredImage: _selectedImage != null,
      ),
    );
  }
}
