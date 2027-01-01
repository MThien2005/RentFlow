import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/vn_format.dart';
import '../../domain/entities/room_records.dart';
import '../bloc/room_cubit.dart';
import '../bloc/room_state.dart';
import '../widgets/room_ui.dart';
import '../widgets/room_form_ui.dart';

class AddRoomPage extends StatelessWidget {
  const AddRoomPage({super.key});

  @override
  Widget build(BuildContext context) {
    final initialPropertyId =
        ModalRoute.of(context)?.settings.arguments as String?;
    return Scaffold(
      backgroundColor: RoomPalette.of(context).background,
      body: SafeArea(
        bottom: false,
        child: BlocBuilder<RoomCubit, RoomState>(
          builder: (context, state) {
            if (state is RoomFailure) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(state.message, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: () => context.read<RoomCubit>().load(),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              );
            }
            if (state is! RoomLoaded) {
              return Center(
                child: CircularProgressIndicator(
                  color: RoomPalette.of(context).blue,
                ),
              );
            }
            return _AddRoomForm(
              properties: state.inventory.properties,
              initialPropertyId: initialPropertyId,
            );
          },
        ),
      ),
    );
  }
}

class _AddRoomForm extends StatefulWidget {
  const _AddRoomForm({
    required this.properties,
    required this.initialPropertyId,
  });

  final List<PropertyRecord> properties;
  final String? initialPropertyId;

  @override
  State<_AddRoomForm> createState() => _AddRoomFormState();
}

class _AddRoomFormState extends State<_AddRoomForm> {
  final _formKey = GlobalKey<FormState>();
  final _roomNumberController = TextEditingController();
  final _floorController = TextEditingController();
  final _areaController = TextEditingController();
  final _rentController = TextEditingController();
  final _noteController = TextEditingController();
  late String _propertyId;
  String _status = 'AVAILABLE';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _propertyId =
        widget.initialPropertyId ??
        (widget.properties.isEmpty ? '' : widget.properties.first.id);
  }

  @override
  void dispose() {
    _roomNumberController.dispose();
    _floorController.dispose();
    _areaController.dispose();
    _rentController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FormHeader(
          title: 'Thêm phòng trọ',
          onBack: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(17, 8, 17, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      const PhotoPicker(),
                      const SizedBox(height: 14),
                      RoomPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PropertyField(
                              properties: widget.properties,
                              value: _propertyId,
                              onChanged: (value) =>
                                  setState(() => _propertyId = value),
                            ),
                            const SizedBox(height: 12),
                            RoomTextField(
                              controller: _roomNumberController,
                              label: 'Mã phòng',
                              hint: 'Ví dụ: P102',
                              required: true,
                              prefixIcon: Icons.numbers_rounded,
                              validator: validateRoomCode,
                            ),
                            const SizedBox(height: 12),
                            RoomTextField(
                              controller: _floorController,
                              label: 'Tầng',
                              hint: 'Ví dụ: 1',
                              required: true,
                              keyboardType: TextInputType.number,
                              prefixIcon: Icons.layers_outlined,
                              validator: validateRoomFloor,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                            ),
                            const SizedBox(height: 12),
                            RoomTextField(
                              controller: _areaController,
                              label: 'Diện tích',
                              hint: '30',
                              required: true,
                              suffix: 'm²',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              prefixIcon: Icons.open_in_full_rounded,
                              validator: validateRoomArea,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            RoomTextField(
                              controller: _rentController,
                              label: 'Giá thuê cơ bản',
                              hint: '3.000.000',
                              required: true,
                              suffix: 'VNĐ/tháng',
                              keyboardType: TextInputType.number,
                              prefixIcon: Icons.payments_outlined,
                              currency: true,
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              initialValue: _status,
                              decoration: roomFieldDecoration(
                                context,
                                'Trạng thái phòng',
                              ),
                              dropdownColor: RoomPalette.of(
                                context,
                              ).surfaceRaised,
                              selectedItemBuilder: (context) => const [
                                Text('Đang thuê'),
                                Text('Trống'),
                                Text('Bảo trì'),
                              ],
                              items: const [
                                DropdownMenuItem(
                                  value: 'OCCUPIED',
                                  child: Text('OCCUPIED – Đang thuê'),
                                ),
                                DropdownMenuItem(
                                  value: 'AVAILABLE',
                                  child: Text('AVAILABLE – Trống'),
                                ),
                                DropdownMenuItem(
                                  value: 'MAINTENANCE',
                                  child: Text('MAINTENANCE – Bảo trì'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _status = value);
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            RoomTextField(
                              controller: _noteController,
                              label: 'Ghi chú',
                              hint: 'Nhập ghi chú (không bắt buộc)',
                              maxLines: 4,
                              prefixIcon: Icons.notes_rounded,
                              validator: validateRoomNote,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(context).maybePop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: RoomPalette.of(
                                  context,
                                ).secondary,
                                side: BorderSide(
                                  color: RoomPalette.of(context).border,
                                ),
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('Hủy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: _saving ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: RoomPalette.of(context).blue,
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: Text(
                                _saving ? 'Đang lưu...' : 'Thêm phòng',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!widget.properties.any((property) => property.id == _propertyId)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Vui lòng chọn nhà trọ.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<RoomCubit>().addRoom(
        code: _roomNumberController.text,
        propertyId: _propertyId,
        floor: int.parse(_floorController.text),
        areaSqm: double.parse(_areaController.text),
        rentVnd: parseVndAmount(_rentController.text)!,
        type: '',
        status: roomStatusFromValue(_status),
        note: _noteController.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RoomCreatedRefreshFailure catch (error) {
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop(true);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Đã tạo phòng nhưng không thể tải lại danh sách: ${error.cause}. '
              'Vui lòng tải lại, không tạo lại phòng.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Không thể tạo phòng: $error')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
