import 'package:flutter/material.dart';

import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_invoice.dart';

String ownerInvoiceStateLabel(OwnerInvoiceState state) => switch (state) {
  OwnerInvoiceState.paid => 'Đã thanh toán',
  OwnerInvoiceState.partiallyPaid => 'Đã thanh toán một phần',
  OwnerInvoiceState.unpaid => 'Chưa thanh toán',
  OwnerInvoiceState.overdue => 'Quá hạn',
};

Color ownerInvoiceStateColor(RoomPalette palette, OwnerInvoiceState state) =>
    switch (state) {
      OwnerInvoiceState.paid => palette.green,
      OwnerInvoiceState.partiallyPaid => palette.blue,
      OwnerInvoiceState.unpaid => palette.amber,
      OwnerInvoiceState.overdue => palette.red,
    };

String ownerFeeTypeLabel(OwnerFeeType type) => switch (type) {
  OwnerFeeType.rent => 'Tiền phòng',
  OwnerFeeType.electricity => 'Tiền điện',
  OwnerFeeType.water => 'Tiền nước',
  OwnerFeeType.service => 'Dịch vụ',
  OwnerFeeType.other => 'Khoản khác',
};

IconData ownerFeeTypeIcon(OwnerFeeType type) => switch (type) {
  OwnerFeeType.rent => Icons.bed_outlined,
  OwnerFeeType.electricity => Icons.bolt_rounded,
  OwnerFeeType.water => Icons.water_drop_outlined,
  OwnerFeeType.service => Icons.apps_rounded,
  OwnerFeeType.other => Icons.more_horiz_rounded,
};

String ownerPeriodRange(OwnerInvoice invoice) =>
    '${formatDate(invoice.periodStart)} - ${formatDate(invoice.periodEnd)}';

String ownerPeriodLabel(OwnerInvoice invoice) =>
    'Tháng ${invoice.periodStart.month.toString().padLeft(2, '0')}/${invoice.periodStart.year}';
