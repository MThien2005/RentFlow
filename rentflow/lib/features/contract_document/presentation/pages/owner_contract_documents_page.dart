import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/contract_document_cubit.dart';
import 'contract_pdf_preview_page.dart';

class OwnerContractDocumentsPage extends StatelessWidget {
  const OwnerContractDocumentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Tải lên hợp đồng'),
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: theme.colorScheme.onSurface,
      ),
      body: BlocBuilder<ContractDocumentCubit, ContractDocumentState>(
        builder: (context, state) => switch (state) {
          ContractDocumentLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          ContractDocumentFailure(:final message) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () =>
                        context.read<ContractDocumentCubit>().load(),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ),
          ContractDocumentReady() => _DocumentForm(state: state),
        },
      ),
    );
  }
}

class _DocumentForm extends StatelessWidget {
  const _DocumentForm({required this.state});

  final ContractDocumentReady state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cubit = context.read<ContractDocumentCubit>();
    final contract = state.selectedContract;
    return ListView(
      key: const ValueKey('contract-documents-list'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        _DocumentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chọn hợp đồng hiện có',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: state.propertyId,
                decoration: const InputDecoration(labelText: 'Nhà trọ'),
                items: [
                  for (final property in state.directory.properties)
                    DropdownMenuItem(
                      value: property.id,
                      child: Text(property.name),
                    ),
                ],
                onChanged: cubit.selectProperty,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('contract-document-room-${state.propertyId}'),
                isExpanded: true,
                initialValue: state.roomId,
                decoration: const InputDecoration(labelText: 'Phòng'),
                items: [
                  for (final room in state.rooms)
                    DropdownMenuItem(
                      value: room.id,
                      child: Text('Phòng ${room.code}'),
                    ),
                ],
                onChanged: state.propertyId == null ? null : cubit.selectRoom,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('contract-document-contract-${state.roomId}'),
                isExpanded: true,
                initialValue: state.contractId,
                decoration: const InputDecoration(
                  labelText: 'Hợp đồng hiện có',
                ),
                items: [
                  for (final item in state.contracts)
                    DropdownMenuItem(
                      value: item.contractId,
                      child: Text(
                        '${item.contractId} · ${item.tenantName}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: state.roomId == null ? null : cubit.selectContract,
              ),
              if (contract != null) ...[
                const SizedBox(height: 14),
                Divider(color: colors.outlineVariant),
                _DetailRow(label: 'Người thuê', value: contract.tenantName),
                _DetailRow(label: 'Mã phòng', value: contract.roomCode),
                _DetailRow(
                  label: 'Trạng thái',
                  value: contract.contractEnded
                      ? 'Đã thanh lý'
                      : 'Đang hiệu lực',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _DocumentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mẫu hợp đồng PDF của Owner',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Chọn PDF có lớp văn bản. Mẫu được lưu riêng trong vùng ứng dụng '
                'trên thiết bị này cho tài khoản Owner hiện tại; mẫu không tự đồng bộ sang thiết bị khác.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: cubit.pickLocalDocument,
                icon: const Icon(Icons.folder_open_rounded),
                label: Text(
                  state.localDocument == null
                      ? 'Chọn mẫu PDF'
                      : 'Thay đổi mẫu PDF',
                ),
              ),
              if (state.localDocument case final document?) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.description_outlined, color: colors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              document.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'PDF · ${_formatBytes(document.sizeBytes)} · Chỉ lưu trên thiết bị',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Xóa mẫu đã lưu trên thiết bị',
                        onPressed: cubit.clearLocalDocument,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (state.fileError case final error?) ...[
          const SizedBox(height: 12),
          _DocumentCard(
            child: Text(
              error,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.error),
            ),
          ),
        ],
        if (contract != null && state.localDocument != null) ...[
          const SizedBox(height: 14),
          _DocumentCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tạo PDF theo hợp đồng đã chọn',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Backend xác minh quyền Owner và lấy dữ liệu từ chính contract_id, rồi điền các trường nhận diện chắc chắn. Những trường không rõ vị trí được giữ nguyên để Owner kiểm tra.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (state.reviewFields.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Thông tin cần Owner kiểm tra hoặc bổ sung',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final field in state.reviewFields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextFormField(
                        key: ValueKey('contract-pdf-field-$field'),
                        initialValue: state.overrides[field] ?? '',
                        enabled: !state.isGenerating,
                        maxLength: 300,
                        onChanged: (value) =>
                            cubit.updateOverride(field, value),
                        decoration: InputDecoration(
                          labelText: _fieldLabel(field),
                          counterText: '',
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: state.isGenerating
                      ? null
                      : () => cubit.generate(overrides: state.overrides),
                  icon: state.isGenerating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_rounded),
                  label: Text(
                    state.isGenerating
                        ? 'Đang tạo hợp đồng…'
                        : state.generatedPdf == null
                        ? 'Tạo PDF hợp đồng'
                        : 'Cập nhật bản xem trước',
                  ),
                ),
                if (state.generatedPdf case final generated?) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Đã tạo bản PDF ${generated.pageCount} trang. Tệp chưa được lưu trực tuyến.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ContractPdfPreviewPage(
                          document: generated,
                          contractId: contract.contractId,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Xem trước, tải xuống hoặc chia sẻ'),
                  ),
                  if (generated.fieldStatuses.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Kết quả nhận diện',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final entry in generated.fieldStatuses.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _statusIcon(entry.value),
                              size: 18,
                              color: _statusColor(entry.value, colors),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_fieldLabel(entry.key)}: ${_fieldStatusLabel(entry.value)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _fieldLabel(String field) => switch (field) {
    'tenant_name' => 'Họ và tên người thuê',
    'tenant_identity' => 'CCCD/CMND',
    'tenant_phone' => 'Số điện thoại người thuê',
    'tenant_email' => 'Email người thuê',
    'tenant_birth_date' => 'Ngày sinh',
    'tenant_permanent_address' => 'Địa chỉ thường trú',
    'tenant_current_address' => 'Chỗ ở hiện tại',
    'property_name' => 'Tên nhà',
    'property_address' => 'Địa chỉ nhà',
    'room_code' => 'Phòng',
    'room_floor' => 'Tầng',
    'room_area' => 'Diện tích',
    'room_equipment' => 'Trang thiết bị',
    'monthly_rent' => 'Giá thuê hàng tháng',
    'deposit_amount' => 'Tiền đặt cọc theo hợp đồng',
    'deposit_amount_words' => 'Tiền cọc bằng chữ',
    'start_date' => 'Ngày bắt đầu thuê',
    'end_date' => 'Ngày kết thúc thuê',
    'signed_at' => 'Ngày ký',
    'occupant_count' => 'Số người ở',
    'rental_purpose' => 'Mục đích thuê',
    'payment_day' => 'Ngày thanh toán',
    'electricity_rate' => 'Đơn giá điện theo snapshot hợp đồng',
    'water_rate' => 'Đơn giá nước theo snapshot hợp đồng',
    'initial_electricity_reading' => 'Chỉ số điện ban đầu',
    'initial_water_reading' => 'Chỉ số nước ban đầu',
    'service_fee' => 'Phí dịch vụ theo snapshot hợp đồng',
    _ => field,
  };

  String _fieldStatusLabel(String status) => switch (status) {
    'filled' => 'đã điền',
    'existing_content_preserved' => 'đã có nội dung, giữ nguyên',
    'missing_data' => 'chưa có dữ liệu; Owner có thể bổ sung bên trên',
    'insufficient_space' => 'không đủ chỗ; kiểm tra hoặc nhập nội dung ngắn hơn',
    'ambiguous_position' => 'có nhiều vị trí phù hợp; cần kiểm tra thủ công',
    'position_not_found' => 'đã nhận diện nhãn nhưng chưa xác định được vùng điền',
    _ => 'cần kiểm tra thủ công',
  };

  IconData _statusIcon(String status) => switch (status) {
    'filled' || 'existing_content_preserved' => Icons.check_circle_outline,
    'missing_data' || 'insufficient_space' => Icons.edit_note_rounded,
    _ => Icons.info_outline_rounded,
  };

  Color _statusColor(String status, ColorScheme colors) => switch (status) {
    'filled' || 'existing_content_preserved' => colors.tertiary,
    'missing_data' || 'insufficient_space' => colors.primary,
    _ => colors.error,
  };
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: child,
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
