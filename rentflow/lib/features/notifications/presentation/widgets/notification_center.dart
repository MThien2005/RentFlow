import 'package:flutter/material.dart';

import '../../domain/entities/in_app_notification.dart';
import '../../domain/repositories/notification_repository.dart';

enum NotificationCategory {
  invoice('Hóa đơn', Icons.receipt_long_outlined, Color(0xFF3687FF)),
  contract('Hợp đồng', Icons.description_outlined, Color(0xFF16C7C2)),
  maintenance('Sửa chữa', Icons.build_outlined, Color(0xFFFFB547)),
  general('Khác', Icons.notifications_none_rounded, Color(0xFFA78BFA));

  const NotificationCategory(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

class NotificationCenter extends StatefulWidget {
  const NotificationCenter({
    required this.repository,
    required this.description,
    required this.bottomNavigationBar,
    required this.onOpen,
    this.isSample = false,
    super.key,
  });

  final NotificationRepository repository;
  final String description;
  final Widget bottomNavigationBar;
  final Future<void> Function(BuildContext context, InAppNotification item)
  onOpen;
  final bool isSample;

  @override
  State<NotificationCenter> createState() => _NotificationCenterState();
}

class _NotificationCenterState extends State<NotificationCenter> {
  late Stream<List<InAppNotification>> _stream;
  NotificationCategory? _category;
  final Set<String> _selectedIds = <String>{};
  bool _selecting = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _stream = widget.repository.watchNotifications();
  }

  void _retry() {
    setState(() => _stream = widget.repository.watchNotifications());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return StreamBuilder<List<InAppNotification>>(
      stream: _stream,
      builder: (context, snapshot) {
        final allItems = snapshot.data ?? const <InAppNotification>[];
        final allIds = allItems.map((item) => item.id).toSet();
        // Realtime additions are never added to the current selection. Items
        // removed remotely are dropped so a later action cannot target them.
        _selectedIds.removeWhere((id) => !allIds.contains(id));
        final visibleItems = allItems
            .where(
              (item) => _category == null || _categoryOf(item) == _category,
            )
            .toList(growable: false);
        final visibleIds = visibleItems.map((item) => item.id).toSet();
        _selectedIds.removeWhere((id) => !visibleIds.contains(id));
        final selectedItems = visibleItems
            .where((item) => _selectedIds.contains(item.id))
            .toList(growable: false);
        final unreadIds = allItems
            .where((item) => !item.isRead)
            .map((item) => item.id)
            .toList(growable: false);

        return PopScope<Object?>(
          canPop: !_selecting,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _selecting) _cancelSelection();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: _selecting
                  ? IconButton(
                      tooltip: 'Hủy chọn',
                      onPressed: _busy ? null : _cancelSelection,
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
              title: Text(
                _selecting ? '${_selectedIds.length} đã chọn' : 'Thông báo',
              ),
              actions: _selecting
                  ? _selectionActions(visibleIds, selectedItems)
                  : [
                      PopupMenuButton<_NotificationAction>(
                        tooltip: 'Thao tác thông báo',
                        enabled: !_busy && allItems.isNotEmpty,
                        onSelected: (action) {
                          switch (action) {
                            case _NotificationAction.markAllRead:
                              _performBulk(
                                unreadIds,
                                widget.repository.markReadMany,
                                'Đã đánh dấu ${unreadIds.length} thông báo đã đọc.',
                              );
                              break;
                            case _NotificationAction.deleteAll:
                              _confirmDelete(
                                allItems.map((item) => item.id).toList(),
                                allScope: true,
                              );
                              break;
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem<_NotificationAction>(
                            value: _NotificationAction.markAllRead,
                            enabled: unreadIds.isNotEmpty && !_busy,
                            child: const Text('Đánh dấu tất cả đã đọc'),
                          ),
                          PopupMenuItem<_NotificationAction>(
                            value: _NotificationAction.deleteAll,
                            enabled: allItems.isNotEmpty && !_busy,
                            child: const Text('Xóa tất cả thông báo'),
                          ),
                        ],
                      ),
                    ],
            ),
            backgroundColor: theme.scaffoldBackgroundColor,
            bottomNavigationBar: widget.bottomNavigationBar,
            body: snapshot.hasError
                ? _LoadFailure(
                    message:
                        'Không thể tải thông báo. Kiểm tra kết nối rồi thử lại.',
                    onRetry: _retry,
                  )
                : !snapshot.hasData
                ? Center(
                    child: CircularProgressIndicator(color: colors.primary),
                  )
                : _content(context, visibleItems),
          ),
        );
      },
    );
  }

  List<Widget> _selectionActions(
    Set<String> visibleIds,
    List<InAppNotification> selectedItems,
  ) {
    final selectedUnread = selectedItems.where((item) => !item.isRead).toList();
    return [
      IconButton(
        tooltip: 'Chọn tất cả trong tab hiện tại',
        onPressed: _busy || _selectedIds.length == visibleIds.length
            ? null
            : () => setState(() => _selectedIds.addAll(visibleIds)),
        icon: const Icon(Icons.select_all_rounded),
      ),
      IconButton(
        tooltip: 'Bỏ chọn tất cả',
        onPressed: _busy || _selectedIds.isEmpty
            ? null
            : () => setState(_selectedIds.clear),
        icon: const Icon(Icons.deselect_rounded),
      ),
      IconButton(
        tooltip: 'Đánh dấu đã đọc',
        onPressed: _busy || selectedUnread.isEmpty
            ? null
            : () => _performBulk(
                selectedUnread.map((item) => item.id).toList(),
                widget.repository.markReadMany,
                'Đã đánh dấu ${selectedUnread.length} thông báo đã đọc.',
                exitSelectionOnSuccess: true,
              ),
        icon: const Icon(Icons.mark_email_read_outlined),
      ),
      IconButton(
        tooltip: 'Xóa đã chọn',
        onPressed: _busy || _selectedIds.isEmpty
            ? null
            : () => _confirmDelete(_selectedIds.toList(), allScope: false),
        icon: const Icon(Icons.delete_outline_rounded),
      ),
    ];
  }

  Widget _content(BuildContext context, List<InAppNotification> visibleItems) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final groups = <String, List<InAppNotification>>{};
    for (final item in visibleItems) {
      groups.putIfAbsent(_group(item.createdAt), () => []).add(item);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  color: colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.description,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.isSample)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Nội dung minh họa, chưa đồng bộ thông báo thực tế.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        SizedBox(
          height: 60,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            scrollDirection: Axis.horizontal,
            children: [
              _FilterChip(
                label: 'Tất cả',
                selected: _category == null,
                onTap: () => _changeCategory(null),
              ),
              for (final category in NotificationCategory.values) ...[
                const SizedBox(width: 8),
                _FilterChip(
                  label: category.label,
                  selected: _category == category,
                  onTap: () => _changeCategory(category),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: visibleItems.isEmpty
              ? _EmptyNotifications(category: _category)
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                  children: [
                    for (final entry in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10, top: 6),
                        child: Text(
                          entry.key,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      for (final item in entry.value) ...[
                        _NotificationTile(
                          item: item,
                          selected: _selectedIds.contains(item.id),
                          selecting: _selecting,
                          busy: _busy,
                          onLongPress: () => _beginSelection(item.id),
                          onSelect: () => _toggleSelection(item.id),
                          onOpen: () => _open(context, item),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  void _changeCategory(NotificationCategory? category) {
    if (_category == category) return;
    setState(() {
      _category = category;
      _selectedIds.clear();
    });
  }

  void _beginSelection(String id) {
    if (_busy) return;
    setState(() {
      _selecting = true;
      _selectedIds.add(id);
    });
  }

  void _toggleSelection(String id) {
    if (_busy) return;
    setState(() {
      _selecting = true;
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _cancelSelection() {
    if (!_selecting || _busy) return;
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
  }

  Future<void> _open(BuildContext context, InAppNotification item) async {
    if (_selecting || _busy) {
      if (_selecting) _toggleSelection(item.id);
      return;
    }
    try {
      if (!item.isRead) await widget.repository.markRead(item.id);
      if (context.mounted) await widget.onOpen(context, item);
    } catch (error) {
      if (context.mounted) _message(context, 'Không thể mở thông báo: $error');
    }
  }

  Future<void> _performBulk(
    List<String> ids,
    Future<void> Function(List<String>) operation,
    String successMessage, {
    bool exitSelectionOnSuccess = false,
  }) async {
    if (_busy || ids.isEmpty) return;
    setState(() => _busy = true);
    try {
      await operation(ids);
      if (!mounted) return;
      if (exitSelectionOnSuccess) {
        setState(() {
          _selecting = false;
          _selectedIds.clear();
        });
      }
      _message(context, successMessage);
    } catch (error) {
      if (mounted) _message(context, 'Một số thao tác chưa hoàn tất: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete(
    List<String> ids, {
    required bool allScope,
  }) async {
    if (_busy || ids.isEmpty) return;
    final scope = allScope
        ? 'toàn bộ tài khoản'
        : _category == null
        ? 'các thông báo đã chọn'
        : 'tab ${_category!.label}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          allScope ? 'Xóa tất cả thông báo?' : 'Xóa thông báo đã chọn?',
        ),
        content: Text(
          'Sẽ xóa ${ids.length} thông báo trong $scope. Dữ liệu hóa đơn, hợp đồng, thanh toán và nghiệp vụ liên quan vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _performBulk(
      ids,
      widget.repository.hideMany,
      'Đã xóa ${ids.length} thông báo.',
      exitSelectionOnSuccess: true,
    );
  }

  static void _message(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

enum _NotificationAction { markAllRead, deleteAll }

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      labelStyle: TextStyle(
        color: selected ? colors.onPrimary : colors.onSurface,
        fontWeight: FontWeight.w700,
      ),
      backgroundColor: colors.surface,
      selectedColor: colors.primary,
      side: BorderSide(
        color: selected ? colors.primary : colors.outlineVariant,
      ),
      shape: const StadiumBorder(),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.selected,
    required this.selecting,
    required this.busy,
    required this.onLongPress,
    required this.onSelect,
    required this.onOpen,
  });
  final InAppNotification item;
  final bool selected;
  final bool selecting;
  final bool busy;
  final VoidCallback onLongPress;
  final VoidCallback onSelect;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final category = _categoryOf(item);
    return Material(
      color: selected ? colors.primaryContainer : colors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: busy
            ? null
            : selecting
            ? onSelect
            : onOpen,
        onLongPress: busy || selecting ? null : onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selecting) ...[
                Checkbox(
                  value: selected,
                  onChanged: busy ? null : (_) => onSelect(),
                ),
                const SizedBox(width: 4),
              ],
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(category.icon, color: category.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!item.isRead)
                          Text(
                            'Mới',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.body,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${category.label}  •  ${_time(item.createdAt)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (!selecting && !busy) ...[
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ],
              if (busy && selected)
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({required this.category});
  final NotificationCategory? category;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
      child: Column(
        children: [
          Icon(
            Icons.notifications_none_rounded,
            color: colors.onSurfaceVariant,
            size: 38,
          ),
          const SizedBox(height: 12),
          Text(
            category == null
                ? 'Bạn chưa có thông báo nào.'
                : 'Chưa có thông báo ${category!.label.toLowerCase()}.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: onRetry, child: const Text('Tải lại')),
      ],
    ),
  );
}

NotificationCategory _categoryOf(InAppNotification item) => switch (item.type) {
  InAppNotificationType.invoiceIssued ||
  InAppNotificationType.invoicePaymentReceived => NotificationCategory.invoice,
  InAppNotificationType.contractCreated ||
  InAppNotificationType.contractEnded => NotificationCategory.contract,
  InAppNotificationType.maintenanceRequestCreated ||
  InAppNotificationType.maintenanceStatusUpdated =>
    NotificationCategory.maintenance,
  InAppNotificationType.managerAssignmentUpdated =>
    NotificationCategory.general,
};

String _group(DateTime date) {
  final now = DateTime.now();
  return date.year == now.year && date.month == now.month && date.day == now.day
      ? 'Hôm nay'
      : 'Gần đây';
}

String _time(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
