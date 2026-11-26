import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../contract/presentation/widgets/tenant_contract_card.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../domain/entities/tenant_maintenance.dart';
import '../bloc/tenant_maintenance_cubit.dart';
import '../widgets/maintenance_form_widgets.dart';

typedef MaintenanceImagePicker = Future<List<String>> Function(int limit);

Future<List<String>> pickMaintenanceImages(int limit) async {
  final files = await ImagePicker().pickMultiImage(
    limit: limit < 2 ? null : limit,
    imageQuality: 85,
  );
  return [for (final file in files) file.path];
}

class TenantMaintenanceCreatePage extends StatefulWidget {
  const TenantMaintenanceCreatePage({
    this.pickImages = pickMaintenanceImages,
    super.key,
  });

  final MaintenanceImagePicker pickImages;

  @override
  State<TenantMaintenanceCreatePage> createState() =>
      _TenantMaintenanceCreatePageState();
}

class _TenantMaintenanceCreatePageState
    extends State<TenantMaintenanceCreatePage> {
  final _description = TextEditingController();

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String get _tenantId => context.read<AuthCubit>().currentUser!.id;

  Future<void> _pick() async {
    final cubit = context.read<TenantMaintenanceCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final room =
        MaintenanceRequestDraft.maxImages - cubit.state.imagePaths.length;
    try {
      final paths = await widget.pickImages(room);
      cubit.addImages(paths);
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Không thể truy cập thư viện ảnh.')),
        );
    }
  }

  void _onState(BuildContext context, MaintenanceFormState state) {
    if (state.status != MaintenanceFormStatus.success) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Đã gửi yêu cầu sửa chữa thành công.')),
      );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          'Tạo yêu cầu sửa chữa',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<TenantMaintenanceCubit, MaintenanceFormState>(
          listener: _onState,
          builder: (context, state) => switch (state.status) {
            MaintenanceFormStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            MaintenanceFormStatus.loadFailed => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Không thể tải thông tin phòng.'),
                  TextButton(
                    onPressed: () =>
                        context.read<TenantMaintenanceCubit>().load(_tenantId),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
            _ => _form(context, state),
          },
        ),
      ),
    );
  }

  Widget _form(BuildContext context, MaintenanceFormState state) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cubit = context.read<TenantMaintenanceCubit>();
    final submitting = state.status == MaintenanceFormStatus.submitting;
    final descriptionError = state.showErrors && !state.descriptionValid;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TenantPanel(
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: colors.primary.withValues(
                              alpha: .14,
                            ),
                            child: Icon(
                              Icons.build_rounded,
                              color: colors.primary,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tạo yêu cầu sửa chữa',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Gửi yêu cầu sửa chữa sự cố trong phòng.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TenantPanel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const MaintenanceFieldLabel(
                            icon: Icons.apartment_rounded,
                            text: 'Phòng',
                            required: true,
                          ),
                          const SizedBox(height: 10),
                          _roomField(context, state),
                          const SizedBox(height: 20),
                          const MaintenanceFieldLabel(
                            icon: Icons.format_list_bulleted_rounded,
                            text: 'Loại sự cố',
                            required: true,
                          ),
                          const SizedBox(height: 10),
                          _issueGrid(cubit, state),
                          const SizedBox(height: 20),
                          const MaintenanceFieldLabel(
                            icon: Icons.description_outlined,
                            text: 'Mô tả chi tiết',
                            required: true,
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _description,
                            enabled: !submitting,
                            minLines: 4,
                            maxLines: 6,
                            maxLength:
                                MaintenanceRequestDraft.maxDescriptionLength,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: cubit.setDescription,
                            decoration: InputDecoration(
                              hintText:
                                  'Nhập mô tả sự cố (ví dụ: vòi nước bị rò rỉ, chảy nước liên tục...)',
                              errorText: descriptionError
                                  ? 'Vui lòng nhập mô tả sự cố.'
                                  : null,
                              counterText: '',
                              helperText: ' ',
                              helperStyle: const TextStyle(height: 0),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${state.description.length}/${MaintenanceRequestDraft.maxDescriptionLength}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const MaintenanceFieldLabel(
                            icon: Icons.photo_library_outlined,
                            text: 'Hình ảnh',
                            hint: '(tối đa 5 ảnh)',
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              for (final path in state.imagePaths)
                                MaintenanceImageTile(
                                  path: path,
                                  onRemove: () => cubit.removeImage(path),
                                ),
                              if (state.canAddImage && !submitting)
                                MaintenanceAddImageTile(onTap: _pick),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.submitError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        state.submitError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  TenantGradientButton(
                    label: 'Gửi yêu cầu',
                    icon: Icons.send_outlined,
                    loading: submitting,
                    onPressed: () => cubit.submit(_tenantId),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _roomField(BuildContext context, MaintenanceFormState state) {
    if (state.rooms.isEmpty) {
      return const Text('Bạn chưa có phòng đang thuê để gửi yêu cầu.');
    }
    return DropdownButtonFormField<String>(
      initialValue: state.roomId,
      isExpanded: true,
      items: [
        for (final room in state.rooms)
          DropdownMenuItem(
            value: room.id,
            child: Text(
              '${room.code} · ${room.propertyName}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: state.status == MaintenanceFormStatus.submitting
          ? null
          : (id) {
              if (id != null) {
                context.read<TenantMaintenanceCubit>().selectRoom(id);
              }
            },
    );
  }

  Widget _issueGrid(TenantMaintenanceCubit cubit, MaintenanceFormState state) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final type in MaintenanceIssueType.values)
              SizedBox(
                width: width,
                child: MaintenanceIssueOption(
                  type: type,
                  selected: state.issueType == type,
                  onTap: () => cubit.selectIssue(type),
                ),
              ),
          ],
        );
      },
    );
  }
}
