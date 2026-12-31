import 'package:flutter/material.dart';

import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_repair_request.dart';

String ownerRepairStatusLabel(RepairStatus status) => switch (status) {
  RepairStatus.open => 'Chờ tiếp nhận',
  RepairStatus.inProgress => 'Đang xử lý',
  RepairStatus.completed => 'Đã hoàn thành',
  RepairStatus.rejected => 'Đã từ chối',
  RepairStatus.cancelled => 'Đã hủy',
};

Color ownerRepairStatusColor(RoomPalette palette, RepairStatus status) =>
    switch (status) {
      RepairStatus.open => palette.amber,
      RepairStatus.inProgress => palette.blue,
      RepairStatus.completed => palette.green,
      RepairStatus.rejected => palette.red,
      RepairStatus.cancelled => palette.muted,
    };

String ownerIssueTypeLabel(String? issueType) => switch (issueType) {
  'water' => 'Nước',
  'electricity' => 'Điện',
  'air_conditioner' => 'Điều hòa',
  'door_lock' => 'Cửa, khóa',
  'internet' => 'Internet',
  'other' => 'Khác',
  _ => 'Chưa có dữ liệu',
};

String formatDateTime(DateTime value) =>
    '${formatDate(value)} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
