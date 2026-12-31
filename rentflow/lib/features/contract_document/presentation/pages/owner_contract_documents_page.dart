import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/contract_document_cubit.dart';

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
                'Tệp hợp đồng đã ký',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Hỗ trợ PDF và DOCX. Tệp hiện chỉ được chọn trên thiết bị; '
                'RentFlow chưa có nơi lưu trữ nên chưa thể tải lên hoặc xem lại sau khi rời màn hình.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: cubit.pickLocalDocument,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('Chọn tệp trên thiết bị'),
              ),
              if (state.fileError case final error?) ...[
                const SizedBox(height: 8),
                Text(
                  error,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ],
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
                              '${document.extension.toUpperCase()} · ${_formatBytes(document.sizeBytes)} · Chưa tải lên',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Bỏ chọn tệp',
                        onPressed: cubit.clearLocalDocument,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Tải lên chưa khả dụng'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _DocumentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tài liệu đã đính kèm',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Chưa có dịch vụ lưu trữ tài liệu được cấu hình. Không có tệp nào đã được tải lên.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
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
