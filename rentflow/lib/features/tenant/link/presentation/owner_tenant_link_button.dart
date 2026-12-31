import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/tenant_link_repository.dart';

class OwnerTenantLinkButton extends StatelessWidget {
  const OwnerTenantLinkButton({
    required this.tenantId,
    required this.contractId,
    this.canCreateInvitation = true,
    super.key,
  });
  final String tenantId;
  final String contractId;
  final bool canCreateInvitation;

  Future<void> _open(BuildContext context) async {
    final repo = context.read<TenantLinkRepository>();
    String? code;
    String? error;
    try {
      code = await repo.createInvitation(tenantId, contractId: contractId);
    } catch (e) {
      error = e.toString().replaceFirst('Bad state: ', '');
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Liên kết tài khoản người thuê'),
        content: error != null
            ? Text(error)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Gửi mã bảo mật này trực tiếp cho người thuê. Mã hết hạn sau 7 ngày và chỉ dùng một lần.',
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    code!,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code!));
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Sao chép và đóng'),
                  ),
                ],
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  Future<void> _manage(BuildContext context) async {
    final repo = context.read<TenantLinkRepository>();
    try {
      final invitations = await repo.invitationsForTenant(tenantId);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Yêu cầu liên kết'),
          content: SizedBox(
            width: 460,
            child: invitations.isEmpty
                ? const Text('Chưa có lời mời nào.')
                : ListView(
                    shrinkWrap: true,
                    children: invitations.map((invite) {
                      final id = invite['id'] as String;
                      final status = invite['status'] as String? ?? '';
                      return FutureBuilder<List<Map<String, dynamic>>>(
                        future: status == 'PENDING' || status == 'CLAIMED'
                            ? repo.requestsForInvitation(id)
                            : Future.value(const []),
                        builder: (context, snapshot) {
                          final requests = snapshot.data ?? const [];
                          return ExpansionTile(
                            title: Text('Lời mời · $status'),
                            subtitle: Text('${requests.length} yêu cầu'),
                            children: [
                              if (!canCreateInvitation && requests.isNotEmpty)
                                const ListTile(
                                  dense: true,
                                  leading: Icon(Icons.info_outline_rounded),
                                  title: Text(
                                    'Hợp đồng đã kết thúc; yêu cầu đang chờ không thể được duyệt.',
                                  ),
                                ),
                              for (final request in requests)
                                ListTile(
                                  title: Text(
                                    request['full_name'] as String? ?? 'Tenant',
                                  ),
                                  subtitle: Text(
                                    request['email'] as String? ??
                                        request['id'] as String,
                                  ),
                                  trailing: canCreateInvitation
                                      ? IconButton(
                                          tooltip: 'Phê duyệt',
                                          icon: const Icon(
                                            Icons.check_circle_outline,
                                          ),
                                          onPressed: () async {
                                            final confirmed = await showDialog<bool>(
                                              context: dialogContext,
                                              builder: (confirmationContext) =>
                                                  AlertDialog(
                                                    title: const Text(
                                                      'Xác nhận người thuê',
                                                    ),
                                                    content: Text(
                                                      'Bạn đã đối chiếu danh tính ${request['full_name']} với email ${request['email']} và xác nhận đúng người thuê?',
                                                    ),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              confirmationContext,
                                                              false,
                                                            ),
                                                        child: const Text(
                                                          'Kiểm tra lại',
                                                        ),
                                                      ),
                                                      FilledButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              confirmationContext,
                                                              true,
                                                            ),
                                                        child: const Text(
                                                          'Phê duyệt liên kết',
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                            );
                                            if (confirmed != true) return;
                                            try {
                                              await repo.approveRequest(
                                                id,
                                                request['id'] as String,
                                                contractId: contractId,
                                              );
                                            } catch (e) {
                                              if (dialogContext.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(content: Text('$e')),
                                                );
                                              }
                                            }
                                            if (dialogContext.mounted) {
                                              Navigator.pop(dialogContext);
                                            }
                                            if (context.mounted) {
                                              await _manage(context);
                                            }
                                          },
                                        )
                                      : const Icon(Icons.history_rounded),
                                ),
                              if (canCreateInvitation &&
                                  (status == 'PENDING' || status == 'CLAIMED'))
                                TextButton.icon(
                                  onPressed: () async {
                                    await repo.cancelInvitation(id);
                                    if (dialogContext.mounted) {
                                      Navigator.pop(dialogContext);
                                    }
                                  },
                                  icon: const Icon(Icons.cancel_outlined),
                                  label: const Text('Hủy lời mời'),
                                ),
                            ],
                          );
                        },
                      );
                    }).toList(),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: context.read<TenantLinkRepository>().isTenantLinked(tenantId),
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const LinearProgressIndicator();
      if (snapshot.data!) {
        return const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.verified_user_rounded, color: Colors.green),
          title: Text('Tài khoản người thuê đã liên kết'),
        );
      }
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          if (canCreateInvitation)
            OutlinedButton.icon(
              onPressed: () => _open(context),
              icon: const Icon(Icons.link_rounded),
              label: const Text('Tạo mã liên kết tài khoản'),
            )
          else
            const Text(
              'Hợp đồng đã hết hiệu lực; không thể tạo mã liên kết mới.',
            ),
          TextButton.icon(
            onPressed: () => _manage(context),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Xem yêu cầu'),
          ),
        ],
      );
    },
  );
}
