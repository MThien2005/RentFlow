import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../maintenance/presentation/widgets/owner_maintenance_widgets.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/domain/entities/room_records.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../../dashboard/domain/entities/manager_access.dart';
import '../bloc/manager_room_cubit.dart';

class ManagerRoomDetailPage extends StatelessWidget {
  const ManagerRoomDetailPage({
    required this.roomId,
    required this.access,
    super.key,
  });

  final String roomId;
  final ManagerAccess access;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = context.watch<ManagerRoomDetailCubit>().state;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Chi tiết phòng'),
      body: switch (state) {
        ManagerRoomDetailLoading() => Center(
          child: CircularProgressIndicator(color: palette.blue),
        ),
        ManagerRoomDetailFailure(:final message) => RenterMessage(
          icon: Icons.error_outline_rounded,
          title: message,
          actionLabel: 'Thử lại',
          onAction: () => context.read<ManagerRoomDetailCubit>().load(roomId),
        ),
        ManagerRoomDetailLoaded(:final detail) => _body(
          context,
          detail,
          palette,
        ),
      },
    );
  }

  Widget _body(BuildContext context, RoomDetail detail, RoomPalette palette) {
    final room = detail.room;
    final tenant = detail.tenant;
    final contract = detail.contract;
    final occupied = room.status == RoomStatus.occupied;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        RoomPhoto(asset: room.photoAsset, width: double.infinity, height: 180),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                'Phòng ${room.code}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            OwnerPill(
              label: occupied ? 'Đang thuê' : 'Trống',
              color: occupied ? palette.green : palette.amber,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          detail.property.name,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
        ),
        const SizedBox(height: 16),
        RenterInfoGroup(
          rows: [
            RenterInfoRow(
              icon: Icons.layers_outlined,
              label: 'Tầng',
              value: '${room.floor}',
            ),
            RenterInfoRow(
              icon: Icons.square_foot_rounded,
              label: 'Diện tích',
              value: '${room.areaSqm.toStringAsFixed(0)} m²',
            ),
            RenterInfoRow(
              icon: Icons.payments_outlined,
              label: occupied ? 'Giá thuê hợp đồng' : 'Giá niêm yết',
              value: occupied
                  ? (contract == null
                        ? 'Chưa xác minh'
                        : '${formatVnd(contract.monthlyRentVnd ?? room.rentVnd)}đ/tháng')
                  : '${formatVnd(room.rentVnd)}đ/tháng',
            ),
          ],
        ),
        if (tenant != null && access.can(ManagerPermission.tenants)) ...[
          const SizedBox(height: 16),
          const RenterGroupTitle(
            icon: Icons.person_outline_rounded,
            title: 'Người thuê',
          ),
          RenterInfoGroup(
            rows: [
              RenterInfoRow(
                icon: Icons.person_outline_rounded,
                label: 'Họ tên',
                value: tenant.fullName,
                onTap: () => Navigator.of(context).pushNamed(
                  AppRoutes.managerRenterDetail,
                  arguments: tenant.id,
                ),
              ),
              RenterInfoRow(
                icon: Icons.phone_outlined,
                label: 'Điện thoại',
                value: tenant.phone,
              ),
            ],
          ),
        ],
        if (contract != null && access.can(ManagerPermission.contracts)) ...[
          const SizedBox(height: 16),
          const RenterGroupTitle(
            icon: Icons.description_outlined,
            title: 'Hợp đồng',
          ),
          RenterInfoGroup(
            rows: [
              RenterInfoRow(
                icon: Icons.tag_rounded,
                label: 'Mã hợp đồng',
                value: contract.id.toUpperCase(),
                onTap: () => Navigator.of(context).pushNamed(
                  AppRoutes.managerContractDetail,
                  arguments: contract.id,
                ),
              ),
              RenterInfoRow(
                icon: Icons.event_outlined,
                label: 'Hết hạn',
                value: formatDate(contract.endDate),
              ),
            ],
          ),
        ],
        if (access.canForProperty(
          ManagerPermission.utilityReadings,
          detail.property.id,
        )) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: RenterGroupTitle(
                  icon: Icons.electric_meter_outlined,
                  title: 'Chỉ số điện nước',
                ),
              ),
              TextButton.icon(
                onPressed: () => _recordUtilities(context, detail),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Ghi chỉ số'),
              ),
            ],
          ),
          if (detail.utilityReadings.isEmpty)
            RenterInfoGroup(
              rows: const [
                RenterInfoRow(
                  icon: Icons.info_outline_rounded,
                  label: 'Lịch sử',
                  value: 'Chưa có chỉ số đã xác nhận',
                ),
              ],
            )
          else
            RenterInfoGroup(
              rows: [
                for (final reading in detail.utilityReadings.take(6))
                  RenterInfoRow(
                    icon: Icons.electric_meter_outlined,
                    label:
                        reading.billingPeriod ?? formatDate(reading.recordedAt),
                    value: [
                      if (reading.electricityKwh != null)
                        'Điện ${reading.electricityPreviousReading ?? 0} → ${reading.electricityKwh} kWh',
                      if (reading.waterM3 != null)
                        'Nước ${reading.waterPreviousReading ?? 0} → ${reading.waterM3} m³',
                    ].join(' · '),
                  ),
              ],
            ),
          if (access.canForProperty(
            ManagerPermission.utilityReadings,
            detail.property.id,
          ))
            for (final reading in detail.utilityReadings)
              Wrap(
                spacing: 4,
                children: [
                  if (reading.electricityReadingId != null)
                    TextButton.icon(
                      onPressed: () => _deleteUtilityReading(
                        context,
                        detail.property.id,
                        reading.electricityReadingId!,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: Text('Xóa điện ${reading.billingPeriod ?? ''}'),
                    ),
                  if (reading.waterReadingId != null)
                    TextButton.icon(
                      onPressed: () => _deleteUtilityReading(
                        context,
                        detail.property.id,
                        reading.waterReadingId!,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: Text('Xóa nước ${reading.billingPeriod ?? ''}'),
                    ),
                ],
              ),
        ],
        if (detail.repairRequests.isNotEmpty &&
            access.can(ManagerPermission.maintenance)) ...[
          const SizedBox(height: 16),
          const RenterGroupTitle(
            icon: Icons.build_outlined,
            title: 'Yêu cầu sửa chữa',
          ),
          RenterInfoGroup(
            rows: [
              for (final request in detail.repairRequests)
                RenterInfoRow(
                  icon: Icons.build_outlined,
                  label: request.title,
                  value: formatDate(request.createdAt),
                  suffix: ownerRepairStatusLabel(request.status),
                  suffixColor: ownerRepairStatusColor(palette, request.status),
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.managerMaintenanceDetail,
                    arguments: request.id,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _deleteUtilityReading(
    BuildContext context,
    String propertyId,
    String readingId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa chỉ số chưa sử dụng?'),
        content: const Text(
          'Backend sẽ từ chối nếu hóa đơn, lịch sử điều chỉnh hoặc kỳ sau đang tham chiếu chỉ số này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kiểm tra và xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<ManagerRoomDetailCubit>().deleteUtilityReading(
        propertyId: propertyId,
        readingId: readingId,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã xóa chỉ số chưa sử dụng.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Không thể xóa chỉ số: $error')));
      }
    }
  }

  Future<void> _recordUtilities(BuildContext context, RoomDetail detail) async {
    final latestElectricity = _latestReading(
      detail.utilityReadings,
      (reading) => reading.electricityKwh,
    );
    final latestWater = _latestReading(
      detail.utilityReadings,
      (reading) => reading.waterM3,
    );
    final draft = await showDialog<_ManagerUtilityDraft>(
      context: context,
      builder: (context) => _ManagerUtilityDialog(
        previousElectricity: latestElectricity?.electricityKwh,
        previousWater: latestWater?.waterM3,
      ),
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<ManagerRoomDetailCubit>().recordUtilityReading(
        electricityKwh: draft.electricity,
        waterM3: draft.water,
        note: draft.note,
        periodStart: draft.period,
        initialElectricityPreviousReading: latestElectricity == null
            ? draft.previousElectricity
            : null,
        initialWaterPreviousReading: latestWater == null
            ? draft.previousWater
            : null,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã lưu chỉ số điện nước.')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể lưu chỉ số: $error')));
    }
  }

  UtilityReadingRecord? _latestReading(
    List<UtilityReadingRecord> readings,
    int? Function(UtilityReadingRecord) value,
  ) {
    final matches = readings.where((item) => value(item) != null).toList()
      ..sort(
        (a, b) => b.effectivePeriodStart.compareTo(a.effectivePeriodStart),
      );
    return matches.isEmpty ? null : matches.first;
  }
}

class _ManagerUtilityDraft {
  const _ManagerUtilityDraft({
    required this.period,
    required this.electricity,
    required this.water,
    required this.note,
    this.previousElectricity,
    this.previousWater,
  });
  final DateTime period;
  final int electricity;
  final int water;
  final int? previousElectricity;
  final int? previousWater;
  final String note;
}

class _ManagerUtilityDialog extends StatefulWidget {
  const _ManagerUtilityDialog({this.previousElectricity, this.previousWater});
  final int? previousElectricity;
  final int? previousWater;
  @override
  State<_ManagerUtilityDialog> createState() => _ManagerUtilityDialogState();
}

class _ManagerUtilityDialogState extends State<_ManagerUtilityDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _previousElectricity = TextEditingController(
    text: widget.previousElectricity?.toString() ?? '',
  );
  late final _electricity = TextEditingController();
  late final _previousWater = TextEditingController(
    text: widget.previousWater?.toString() ?? '',
  );
  late final _water = TextEditingController();
  final _note = TextEditingController();
  late DateTime _period = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void dispose() {
    _previousElectricity.dispose();
    _electricity.dispose();
    _previousWater.dispose();
    _water.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _validate(
    String? value,
    TextEditingController previous,
    String label,
  ) {
    final current = int.tryParse(value?.trim() ?? '');
    final prior = int.tryParse(previous.text.trim());
    if (prior == null || prior < 0) {
      return 'Nhập chỉ số $label kỳ trước hợp lệ.';
    }
    if (current == null || current < prior) {
      return 'Chỉ số $label mới phải lớn hơn hoặc bằng kỳ trước.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ghi chỉ số điện nước'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_month_outlined),
              title: Text(
                'Kỳ ${_period.month.toString().padLeft(2, '0')}/${_period.year}',
              ),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final result = await showDatePicker(
                  context: context,
                  initialDate: _period,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (result != null && mounted) {
                  setState(() => _period = DateTime(result.year, result.month));
                }
              },
            ),
            _meterFields('Điện (kWh)', _previousElectricity, _electricity),
            const SizedBox(height: 12),
            _meterFields('Nước (m³)', _previousWater, _water),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(
            context,
            _ManagerUtilityDraft(
              period: _period,
              previousElectricity: widget.previousElectricity == null
                  ? int.parse(_previousElectricity.text)
                  : null,
              previousWater: widget.previousWater == null
                  ? int.parse(_previousWater.text)
                  : null,
              electricity: int.parse(_electricity.text),
              water: int.parse(_water.text),
              note: _note.text.trim(),
            ),
          );
        },
        child: const Text('Xác nhận chỉ số'),
      ),
    ],
  );

  Widget _meterFields(
    String label,
    TextEditingController previous,
    TextEditingController current,
  ) => Column(
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: previous,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Kỳ trước'),
              validator: (value) {
                final parsed = int.tryParse(value?.trim() ?? '');
                return parsed == null || parsed < 0 ? 'Nhập số không âm' : null;
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              controller: current,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Kỳ này'),
              validator: (value) => _validate(value, previous, label),
            ),
          ),
        ],
      ),
    ],
  );
}
