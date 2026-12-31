import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_repair_request.dart';
import '../bloc/owner_maintenance_detail_cubit.dart';
import '../widgets/owner_maintenance_widgets.dart';

class OwnerMaintenanceDetailPage extends StatelessWidget {
  const OwnerMaintenanceDetailPage({this.canUpdate = true, super.key});

  final bool canUpdate;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return BlocConsumer<
      OwnerMaintenanceDetailCubit,
      OwnerMaintenanceDetailState
    >(
      listener: (context, state) {
        if (state is OwnerMaintenanceDetailLoaded && state.notice != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.notice!)));
        }
      },
      builder: (context, state) => Scaffold(
        backgroundColor: palette.background,
        appBar: ownerAppBar(context, 'Chi tiết yêu cầu'),
        body: switch (state) {
          OwnerMaintenanceDetailLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerMaintenanceDetailFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerMaintenanceDetailCubit>().load(),
          ),
          OwnerMaintenanceDetailLoaded() => _Body(
            state: state,
            canUpdate: canUpdate,
          ),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state, required this.canUpdate});

  final OwnerMaintenanceDetailLoaded state;
  final bool canUpdate;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final request = state.request;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OwnerDetailHeader(
                  icon: Icons.build_circle_outlined,
                  title: request.code,
                  subtitle: request.title,
                  badge: OwnerPill(
                    label: ownerRepairStatusLabel(request.status),
                    color: ownerRepairStatusColor(palette, request.status),
                  ),
                ),
                const SizedBox(height: 20),
                const RenterGroupTitle(
                  icon: Icons.info_outline_rounded,
                  title: 'Thông tin yêu cầu',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.tag_rounded,
                      label: 'Mã yêu cầu',
                      value: request.code,
                    ),
                    RenterInfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Người thuê',
                      value: request.tenantName,
                    ),
                    RenterInfoRow(
                      icon: Icons.apartment_rounded,
                      label: 'Nhà trọ',
                      value: request.propertyName,
                    ),
                    RenterInfoRow(
                      icon: Icons.meeting_room_outlined,
                      label: 'Phòng',
                      value: request.roomCode,
                    ),
                    RenterInfoRow(
                      icon: Icons.category_outlined,
                      label: 'Loại sự cố',
                      value: ownerIssueTypeLabel(request.issueType),
                    ),
                    RenterInfoRow(
                      icon: Icons.event_outlined,
                      label: 'Ngày gửi',
                      value: formatDateTime(request.createdAt),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.notes_rounded,
                  title: 'Mô tả chi tiết',
                ),
                RoomPanel(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    request.description.isEmpty
                        ? 'Chưa có mô tả sự cố.'
                        : request.description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.text,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.photo_library_outlined,
                  title: 'Hình ảnh đính kèm',
                ),
                RoomPanel(
                  padding: const EdgeInsets.all(16),
                  child: request.imageUrls.isEmpty
                      ? Text(
                          request.hasUnavailableImage
                              ? 'Đường dẫn hình ảnh không hợp lệ.'
                              : 'Người thuê không đính kèm hình ảnh.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.secondary),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final imageUrl in request.imageUrls) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  imageUrl,
                                  height: 220,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, progress) =>
                                      progress == null
                                      ? child
                                      : SizedBox(
                                          height: 220,
                                          child: Center(
                                            child: CircularProgressIndicator(
                                              color: palette.blue,
                                              value:
                                                  progress.expectedTotalBytes ==
                                                      null
                                                  ? null
                                                  : progress.cumulativeBytesLoaded /
                                                        progress
                                                            .expectedTotalBytes!,
                                            ),
                                          ),
                                        ),
                                  errorBuilder: (_, _, _) => const SizedBox(
                                    height: 220,
                                    child: Center(
                                      child: Text('Không thể tải hình ảnh.'),
                                    ),
                                  ),
                                ),
                              ),
                              if (imageUrl != request.imageUrls.last)
                                const SizedBox(height: 10),
                            ],
                          ],
                        ),
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.timeline_rounded,
                  title: 'Tiến độ xử lý',
                ),
                _Timeline(request: request),
                if (!request.isFinished && canUpdate) ...[
                  const SizedBox(height: 22),
                  _Actions(state: state),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.request});

  final OwnerRepairRequest request;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, DateTime?, bool)>[
      ('Đã gửi yêu cầu', request.createdAt, true),
      (
        'Đang xử lý',
        request.status == RepairStatus.inProgress ? request.updatedAt : null,
        request.status == RepairStatus.inProgress ||
            request.status == RepairStatus.completed,
      ),
      if (request.status == RepairStatus.rejected)
        ('Đã từ chối', request.updatedAt, true)
      else if (request.status == RepairStatus.cancelled)
        ('Người thuê đã hủy', request.updatedAt, true)
      else
        (
          'Đã hoàn thành',
          request.status == RepairStatus.completed ? request.completedAt : null,
          request.status == RepairStatus.completed,
        ),
    ];
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return RoomPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (final (label, time, done) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: done ? palette.green : palette.muted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: done ? palette.text : palette.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (time != null)
                    Text(
                      formatDateTime(time),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondary,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.state});

  final OwnerMaintenanceDetailLoaded state;

  Future<void> _run(
    BuildContext context, {
    required RepairStatus status,
    required String title,
    required String message,
    required String success,
  }) async {
    final cubit = context.read<OwnerMaintenanceDetailCubit>();
    final noteController = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(message),
            const SizedBox(height: 14),
            TextField(
              controller: noteController,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Ghi chú xử lý (không bắt buộc)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(noteController.text),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    noteController.dispose();
    if (note != null) {
      cubit.changeStatus(status, success, resolutionNote: note);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final request = state.request;
    final open = request.status == RepairStatus.open;
    final busy = state.updating;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: busy
              ? null
              : () => open
                    ? _run(
                        context,
                        status: RepairStatus.inProgress,
                        title: 'Tiếp nhận xử lý',
                        message: 'Tiếp nhận yêu cầu ${request.code}?',
                        success: 'Đã tiếp nhận yêu cầu.',
                      )
                    : _run(
                        context,
                        status: RepairStatus.completed,
                        title: 'Hoàn thành yêu cầu',
                        message:
                            'Đánh dấu yêu cầu ${request.code} đã hoàn thành?',
                        success: 'Đã hoàn thành yêu cầu.',
                      ),
          style: FilledButton.styleFrom(
            backgroundColor: palette.blue,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          child: Text(open ? 'Tiếp nhận xử lý' : 'Đánh dấu hoàn thành'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: busy
              ? null
              : () => _run(
                  context,
                  status: RepairStatus.rejected,
                  title: 'Từ chối yêu cầu',
                  message: 'Từ chối yêu cầu ${request.code}?',
                  success: 'Đã từ chối yêu cầu.',
                ),
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.red,
            side: BorderSide(color: palette.red.withValues(alpha: .7)),
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          child: const Text('Từ chối yêu cầu'),
        ),
      ],
    );
  }
}
