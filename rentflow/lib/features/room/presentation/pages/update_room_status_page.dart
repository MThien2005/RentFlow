import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/room_records.dart';
import '../bloc/room_cubit.dart';
import '../bloc/room_state.dart';
import '../widgets/room_form_ui.dart';
import '../widgets/room_ui.dart';

class UpdateRoomStatusPage extends StatelessWidget {
  const UpdateRoomStatusPage({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context) {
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
            final detail = state.inventory.detailFor(roomId);
            if (detail == null) {
              return Center(
                child: Text(
                  'Không tìm thấy phòng.',
                  style: TextStyle(color: RoomPalette.of(context).secondary),
                ),
              );
            }
            return _StatusForm(detail: detail);
          },
        ),
      ),
    );
  }
}

class _StatusForm extends StatefulWidget {
  const _StatusForm({required this.detail});

  final RoomDetail detail;

  @override
  State<_StatusForm> createState() => _StatusFormState();
}

class _StatusFormState extends State<_StatusForm> {
  late RoomStatus _selectedStatus;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.detail.room.status;
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    return Column(
      children: [
        FormHeader(
          title: 'Cập nhật trạng thái',
          onBack: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(17, 14, 17, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RoomPanel(
                      child: Row(
                        children: [
                          Icon(
                            Icons.bed_rounded,
                            color: RoomPalette.of(context).blue,
                            size: 26,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  detail.room.code,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: RoomPalette.of(context).text,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${detail.property.name} · ${detail.room.areaSqm} m²',
                                  style: TextStyle(
                                    color: RoomPalette.of(context).secondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    RoomPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trạng thái hiện tại',
                            style: TextStyle(
                              color: RoomPalette.of(context).secondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          RoomStatusBadge(status: detail.room.status),
                          const SizedBox(height: 18),
                          Text(
                            'Chọn trạng thái mới',
                            style: TextStyle(
                              color: RoomPalette.of(context).text,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _StatusOption(
                            value: 'OCCUPIED',
                            label: 'Đang thuê',
                            description: 'Phòng đang được người thuê sử dụng',
                            icon: Icons.people_alt_rounded,
                            color: RoomPalette.of(context).green,
                            selected: _selectedStatus == RoomStatus.occupied,
                            onTap: () => setState(
                              () => _selectedStatus = RoomStatus.occupied,
                            ),
                          ),
                          const SizedBox(height: 9),
                          _StatusOption(
                            value: 'AVAILABLE',
                            label: 'Trống',
                            description: 'Phòng đang có thể cho thuê',
                            icon: Icons.bed_outlined,
                            color: RoomPalette.of(context).cyan,
                            selected: _selectedStatus == RoomStatus.vacant,
                            onTap: () => setState(
                              () => _selectedStatus = RoomStatus.vacant,
                            ),
                          ),
                          const SizedBox(height: 9),
                          _StatusOption(
                            value: 'MAINTENANCE',
                            label: 'Bảo trì',
                            description: 'Phòng đang sửa chữa hoặc bảo trì',
                            icon: Icons.build_rounded,
                            color: RoomPalette.of(context).amber,
                            selected: _selectedStatus == RoomStatus.maintenance,
                            onTap: () => setState(
                              () => _selectedStatus = RoomStatus.maintenance,
                            ),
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
                            child: Text(_saving ? 'Đang lưu...' : 'Cập nhật'),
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
      ],
    );
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await context.read<RoomCubit>().updateRoomStatus(
        widget.detail.room,
        _selectedStatus,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể cập nhật trạng thái: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _StatusOption extends StatelessWidget {
  const _StatusOption({
    required this.value,
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String value;
  final String label;
  final String description;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? RoomPalette.of(context).blue.withValues(alpha: .10)
          : RoomPalette.of(context).background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? RoomPalette.of(context).blue
                  : RoomPalette.of(context).border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$value – $label',
                      style: TextStyle(
                        color: RoomPalette.of(context).text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        color: RoomPalette.of(context).secondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? RoomPalette.of(context).blue
                    : RoomPalette.of(context).secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
