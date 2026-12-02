import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/vn_format.dart';
import '../../domain/entities/room_records.dart';
import '../bloc/room_cubit.dart';
import '../bloc/room_state.dart';
import '../widgets/room_form_ui.dart';
import '../widgets/room_ui.dart';

class EditRoomPage extends StatelessWidget {
  const EditRoomPage({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RoomPalette.of(context).background,
      body: SafeArea(
        bottom: false,
        child: BlocBuilder<RoomCubit, RoomState>(
          builder: (context, state) {
            if (state is! RoomLoaded) {
              return Center(
                child: CircularProgressIndicator(
                  color: RoomPalette.of(context).blue,
                ),
              );
            }
            final room = state.inventory.rooms
                .where((item) => item.id == roomId)
                .firstOrNull;
            if (room == null) {
              return Center(
                child: Text(
                  'Không tìm thấy phòng.',
                  style: TextStyle(color: RoomPalette.of(context).secondary),
                ),
              );
            }
            return _EditRoomForm(
              room: room,
              properties: state.inventory.properties,
            );
          },
        ),
      ),
    );
  }
}

class _EditRoomForm extends StatefulWidget {
  const _EditRoomForm({required this.room, required this.properties});

  final RoomRecord room;
  final List<PropertyRecord> properties;

  @override
  State<_EditRoomForm> createState() => _EditRoomFormState();
}

class _EditRoomFormState extends State<_EditRoomForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _roomNumberController;
  late final TextEditingController _areaController;
  late final TextEditingController _rentController;
  late final TextEditingController _noteController;
  late String _propertyId;
  late String _status;

  @override
  void initState() {
    super.initState();
    _roomNumberController = TextEditingController(text: widget.room.code);
    _areaController = TextEditingController(
      text: widget.room.areaSqm.toStringAsFixed(0),
    );
    _rentController = TextEditingController(
      text: formatVndDigits(widget.room.rentVnd),
    );
    _noteController = TextEditingController(text: widget.room.note);
    _propertyId = widget.room.propertyId;
    _status = switch (widget.room.status) {
      RoomStatus.occupied => 'OCCUPIED',
      RoomStatus.vacant => 'AVAILABLE',
      RoomStatus.maintenance => 'MAINTENANCE',
    };
  }

  @override
  void dispose() {
    _roomNumberController.dispose();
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
          title: 'Chỉnh sửa phòng',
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
                            const SizedBox(height: 12),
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
                              onPressed: _submitPlaceholder,
                              style: FilledButton.styleFrom(
                                backgroundColor: RoomPalette.of(context).blue,
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('Lưu thay đổi'),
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

  void _submitPlaceholder() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Giao diện mẫu — chưa lưu thay đổi phòng trọ.'),
      ),
    );
  }
}
