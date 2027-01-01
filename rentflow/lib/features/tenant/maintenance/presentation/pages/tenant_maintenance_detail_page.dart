import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../domain/entities/tenant_maintenance.dart';
import '../../domain/repositories/tenant_maintenance_repository.dart';
import '../../domain/usecases/cancel_tenant_maintenance_request.dart';
import '../widgets/maintenance_form_widgets.dart';
import '../widgets/maintenance_status_badge.dart';

String _dateTime(DateTime value) =>
    '${formatDate(value)} '
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';

class TenantMaintenanceDetailPage extends StatelessWidget {
  const TenantMaintenanceDetailPage({required this.requestId, required this.cancelRequest, super.key});

  final String requestId;
  final CancelTenantMaintenanceRequest cancelRequest;

  @override
  Widget build(BuildContext context) {
    final tenantId = context.read<AuthCubit>().currentUser!.id;
    final repository = context.read<TenantMaintenanceRepository>();
    return StreamBuilder<TenantMaintenanceRequest?>(
      stream: repository.watchRequest(tenantId, requestId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(child: Text('Không thể tải chi tiết yêu cầu.')),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final request = snapshot.data;
        if (request == null) {
          return const Scaffold(
            body: Center(child: Text('Không tìm thấy yêu cầu sửa chữa.')),
          );
        }
        return _content(context, request);
      },
    );
  }

  Widget _content(BuildContext context, TenantMaintenanceRequest request) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Chi tiết yêu cầu',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TenantPanel(
                    highlight: true,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 10,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: colors.primary.withValues(
                                alpha: .14,
                              ),
                              child: Icon(
                                Icons.build_rounded,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 170),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    request.title,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    'Mã YC: ${request.code}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        MaintenanceStatusBadge(status: request.status),
                      ],
                    ),
                  ),
                  _Section(
                    icon: Icons.person_outline_rounded,
                    title: 'Thông tin yêu cầu',
                    children: [
                      _Row(label: 'Phòng', value: request.roomCode),
                      if (request.propertyName.isNotEmpty)
                        _Row(label: 'Nhà trọ', value: request.propertyName),
                      _Row(label: 'Loại sự cố', value: request.issueType.label),
                      _Row(
                        label: 'Ngày gửi',
                        value: _dateTime(request.createdAt),
                      ),
                      _Row(label: 'Mô tả', value: request.description),
                      if (request.resolutionNote != null &&
                          request.resolutionNote!.isNotEmpty)
                        _Row(
                          label: 'Ghi chú xử lý',
                          value: request.resolutionNote!,
                        ),
                    ],
                  ),
                  if (request.imagePaths.isNotEmpty)
                    _Section(
                      icon: Icons.photo_library_outlined,
                      title: 'Hình ảnh đính kèm (${request.imagePaths.length})',
                      children: [
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final path in request.imagePaths)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.file(
                                  File(path),
                                  width: 120,
                                  height: 96,
                                  fit: BoxFit.cover,
                                  cacheWidth: 360,
                                  errorBuilder: (_, _, _) => SizedBox(
                                    width: 120,
                                    height: 96,
                                    child: ColoredBox(
                                      color: colors.surfaceContainerHighest,
                                      child: const Icon(
                                        Icons.broken_image_outlined,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  _Section(
                    icon: Icons.timeline_rounded,
                    title: 'Tiến độ xử lý',
                    children: _timeline(context, request),
                  ),
                  if (request.canCancel) ...[
                    const SizedBox(height: 14),
                    _CancelMaintenanceButton(
                      request: request,
                      cancelRequest: cancelRequest,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _timeline(
    BuildContext context,
    TenantMaintenanceRequest request,
  ) {
    final rejected = request.status == MaintenanceStatus.rejected;
    final cancelled = request.status == MaintenanceStatus.cancelled;
    final steps = [
      _Step(title: 'Đã gửi yêu cầu', time: request.createdAt, done: true),
      _Step(
        title: cancelled ? 'Đã hủy' : rejected ? 'Đã từ chối' : 'Đang xử lý',
        time: request.acknowledgedAt,
        done: request.acknowledgedAt != null || cancelled,
        note: cancelled
            ? 'Người thuê đã hủy trước khi tiếp nhận.'
            : rejected
            ? 'Yêu cầu không được tiếp nhận.'
            : request.acknowledgedAt != null
            ? 'Đã tiếp nhận và phân công kỹ thuật.'
            : 'Chờ chủ nhà tiếp nhận.',
        current: request.status == MaintenanceStatus.processing || rejected || cancelled,
      ),
      if (!rejected && !cancelled)
        _Step(
          title: 'Đã hoàn thành',
          time: request.completedAt,
          done: request.completedAt != null,
          note: request.completedAt == null ? 'Chưa có cập nhật' : null,
          current: request.status == MaintenanceStatus.completed,
        ),
    ];
    return [
      const SizedBox(height: 8),
      for (final step in steps) _TimelineRow(step: step),
    ];
  }
}

class _CancelMaintenanceButton extends StatefulWidget {
  const _CancelMaintenanceButton({required this.request, required this.cancelRequest});
  final TenantMaintenanceRequest request;
  final CancelTenantMaintenanceRequest cancelRequest;

  @override
  State<_CancelMaintenanceButton> createState() => _CancelMaintenanceButtonState();
}

class _CancelMaintenanceButtonState extends State<_CancelMaintenanceButton> {
  bool _busy = false;

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hủy yêu cầu sửa chữa?'),
        content: const Text('Yêu cầu chỉ được hủy khi chưa được tiếp nhận. Lịch sử yêu cầu vẫn được giữ lại.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Giữ lại')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Hủy yêu cầu')),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.cancelRequest(widget.request.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã hủy yêu cầu sửa chữa.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _busy ? null : _cancel,
    icon: _busy
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.cancel_outlined),
    label: Text(_busy ? 'Đang hủy…' : 'Hủy yêu cầu'),
    style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
  );
}

class _Step {
  const _Step({
    required this.title,
    required this.time,
    required this.done,
    this.note,
    this.current = false,
  });
  final String title;
  final DateTime? time;
  final bool done;
  final String? note;
  final bool current;
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.step});
  final _Step step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = step.done || step.current;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            step.done
                ? Icons.check_circle_rounded
                : step.current
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            color: active ? colors.primary : colors.outline,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: active ? null : colors.onSurfaceVariant,
                  ),
                ),
                if (step.note != null)
                  Text(
                    step.note!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (step.time != null) ...[
            const SizedBox(width: 8),
            Text(
              _dateTime(step.time!),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TenantPanel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
