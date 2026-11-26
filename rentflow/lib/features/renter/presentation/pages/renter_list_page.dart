import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/router/owner_route_arguments.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../room/presentation/bloc/room_cubit.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/renter_records.dart';
import '../bloc/renter_list_cubit.dart';
import '../widgets/renter_widgets.dart';

class RenterListPage extends StatefulWidget {
  const RenterListPage({super.key});

  @override
  State<RenterListPage> createState() => _RenterListPageState();
}

class _RenterListPageState extends State<RenterListPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final saved = await Navigator.of(context).pushNamed(
      AppRoutes.renterForm,
      arguments: const RenterFormRouteArguments(),
    );
    if (saved == true && mounted) {
      context.read<RoomCubit>().load();
      context.read<RenterListCubit>().load();
    }
  }

  Future<void> _open(RenterProfile renter) async {
    await Navigator.of(
      context,
    ).pushNamed(AppRoutes.renterDetails, arguments: renter.id);
    if (mounted) {
      context.read<RoomCubit>().load();
      context.read<RenterListCubit>().load();
    }
  }

  Future<void> _pickProperty(RenterListLoaded state) async {
    final palette = RoomPalette.of(context);
    final cubit = context.read<RenterListCubit>();
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: palette.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Lọc theo nhà trọ',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            for (final option in [
              const RenterPropertyOption(id: '', name: 'Tất cả nhà trọ'),
              ...state.directory.properties,
            ])
              ListTile(
                title: Text(option.name, style: TextStyle(color: palette.text)),
                trailing: (state.propertyId ?? '') == option.id
                    ? Icon(Icons.check_rounded, color: palette.blue)
                    : null,
                onTap: () => Navigator.of(context).pop(option.id),
              ),
          ],
        ),
      ),
    );
    if (selected != null) {
      cubit.filterByProperty(selected.isEmpty ? null : selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: Text(
          'Người thuê',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Thêm người thuê',
        backgroundColor: palette.blue,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        onPressed: _add,
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 4),
      body: BlocBuilder<RenterListCubit, RenterListState>(
        builder: (context, state) => switch (state) {
          RenterListLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          RenterListFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<RenterListCubit>().load(),
          ),
          RenterListLoaded() => _content(context, state, palette),
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    RenterListLoaded state,
    RoomPalette palette,
  ) {
    final visible = state.visible;
    return RefreshIndicator(
      color: palette.blue,
      backgroundColor: palette.surface,
      onRefresh: () => context.read<RenterListCubit>().load(),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Banner(),
                  const SizedBox(height: 14),
                  _Stats(state: state),
                  const SizedBox(height: 14),
                  _SearchRow(
                    controller: _search,
                    filtered: state.propertyId != null,
                    onChanged: context.read<RenterListCubit>().search,
                    onFilter: () => _pickProperty(state),
                  ),
                  const SizedBox(height: 12),
                  _StatusChips(state: state),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: RenterMessage(
                        icon: Icons.person_search_outlined,
                        title: 'Không tìm thấy người thuê phù hợp.',
                      ),
                    )
                  else
                    for (final renter in visible) ...[
                      _RenterTile(renter: renter, onTap: () => _open(renter)),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
        gradient: LinearGradient(
          colors: [
            palette.blue.withValues(alpha: .22),
            palette.cyan.withValues(alpha: .08),
          ],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: palette.blue.withValues(alpha: .2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.groups_rounded, color: palette.blue),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quản lý người thuê',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Danh sách và thông tin các người thuê trong hệ thống',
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

class _Stats extends StatelessWidget {
  const _Stats({required this.state});

  final RenterListLoaded state;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final items = [
      (
        Icons.groups_outlined,
        'Tổng người thuê',
        state.countOf(null),
        palette.blue,
      ),
      (
        Icons.check_rounded,
        'Đang thuê',
        state.countOf(RenterStatus.renting),
        palette.green,
      ),
      (
        Icons.schedule_rounded,
        'Sắp hết hạn',
        state.countOf(RenterStatus.expiring),
        palette.amber,
      ),
      (
        Icons.person_off_outlined,
        'Đã rời đi',
        state.countOf(RenterStatus.left),
        palette.red,
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: RoomPanel(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Column(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: items[i].$4.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(items[i].$1, color: items[i].$4, size: 20),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${items[i].$3}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i].$2,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: palette.secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.controller,
    required this.filtered,
    required this.onChanged,
    required this.onFilter,
  });

  final TextEditingController controller;
  final bool filtered;
  final ValueChanged<String> onChanged;
  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            style: TextStyle(color: palette.text),
            decoration: InputDecoration(
              hintText: 'Tìm theo tên, số điện thoại...',
              hintStyle: TextStyle(color: palette.muted),
              prefixIcon: Icon(Icons.search_rounded, color: palette.muted),
              filled: true,
              fillColor: palette.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: _border(palette.border),
              enabledBorder: _border(palette.border),
              focusedBorder: _border(palette.blue),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: filtered
              ? palette.blue.withValues(alpha: .18)
              : palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: filtered ? palette.blue : palette.border),
          ),
          child: IconButton(
            tooltip: 'Lọc theo nhà trọ',
            onPressed: onFilter,
            icon: Icon(Icons.tune_rounded, color: palette.text),
          ),
        ),
      ],
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );
}

class _StatusChips extends StatelessWidget {
  const _StatusChips({required this.state});

  final RenterListLoaded state;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final cubit = context.read<RenterListCubit>();
    final options = <(RenterStatus?, String)>[
      (null, 'Tất cả'),
      (RenterStatus.renting, 'Đang thuê'),
      (RenterStatus.expiring, 'Sắp hết hạn'),
      (RenterStatus.left, 'Đã rời đi'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final option in options) ...[
            if (option != options.first) const SizedBox(width: 8),
            _chip(palette, cubit, option),
          ],
        ],
      ),
    );
  }

  Widget _chip(
    RoomPalette palette,
    RenterListCubit cubit,
    (RenterStatus?, String) option,
  ) {
    final selected = state.status == option.$1;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      label: Text('${option.$2} (${state.countOf(option.$1)})'),
      labelStyle: TextStyle(
        color: selected ? Colors.white : palette.text,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
      selectedColor: palette.blue,
      backgroundColor: palette.surface,
      side: BorderSide(color: selected ? palette.blue : palette.border),
      shape: const StadiumBorder(),
      onSelected: (_) => cubit.filterByStatus(option.$1),
    );
  }
}

class _RenterTile extends StatelessWidget {
  const _RenterTile({required this.renter, required this.onTap});

  final RenterProfile renter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              RenterAvatar(name: renter.fullName, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      renter.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: palette.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      renter.roomLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RenterStatusBadge(status: renter.status),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}
