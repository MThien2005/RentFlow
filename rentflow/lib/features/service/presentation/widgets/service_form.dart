import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/service_records.dart';
import 'service_step_indicator.dart';

class ServiceEntryForm extends StatefulWidget {
  const ServiceEntryForm({
    required this.title,
    required this.buttonLabel,
    required this.onBack,
    required this.onSubmit,
    this.initialService,
    this.showStepIndicator = true,
    this.isSaving = false,
    super.key,
  });

  final String title;
  final String buttonLabel;
  final VoidCallback onBack;
  final Future<void> Function(ServiceDraft draft) onSubmit;
  final ServiceItem? initialService;
  final bool showStepIndicator;
  final bool isSaving;

  @override
  State<ServiceEntryForm> createState() => _ServiceEntryFormState();
}

class _ServiceEntryFormState extends State<ServiceEntryForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  late ServiceBillingType _billingType;
  late String _unit;

  @override
  void initState() {
    super.initState();
    final service = widget.initialService;
    _nameController = TextEditingController(text: service?.name ?? '');
    _priceController = TextEditingController(
      text: service == null ? '' : '${service.priceVnd}',
    );
    _descriptionController = TextEditingController(
      text: service?.description ?? '',
    );
    _billingType = service?.billingType ?? ServiceBillingType.fixedPerRoom;
    _unit = service?.unit ?? _billingType.units.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await widget.onSubmit(
      ServiceDraft(
        name: _nameController.text.trim(),
        billingType: _billingType,
        priceVnd: int.parse(_priceController.text.trim()),
        unit: _unit,
        description: _descriptionController.text.trim(),
      ),
    );
  }

  InputDecoration _decoration(
    BuildContext context,
    String label, {
    String? hint,
    Widget? suffix,
  }) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffix,
      filled: true,
      fillColor: colors.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _ServiceFormHeader(title: widget.title, onBack: widget.onBack),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.showStepIndicator) ...[
                          const ServiceStepIndicator(currentStep: 1),
                          const SizedBox(height: 20),
                        ],
                        Text(
                          widget.initialService == null
                              ? 'Thông tin dịch vụ'
                              : 'Cập nhật thông tin',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Nhập mức phí và cách tính để chủ nhà dễ quản lý.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 21),
                        Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                maxLength: 60,
                                decoration: _decoration(
                                  context,
                                  'Tên dịch vụ *',
                                  hint: 'Ví dụ: Internet',
                                ),
                                validator: (value) =>
                                    (value ?? '').trim().isEmpty
                                    ? 'Nhập tên dịch vụ.'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<ServiceBillingType>(
                                initialValue: _billingType,
                                decoration: _decoration(
                                  context,
                                  'Loại tính phí *',
                                ),
                                dropdownColor: colors.surface,
                                items: [
                                  for (final type in ServiceBillingType.values)
                                    DropdownMenuItem(
                                      value: type,
                                      child: Text(type.label),
                                    ),
                                ],
                                onChanged: (type) {
                                  if (type == null) return;
                                  setState(() {
                                    _billingType = type;
                                    if (!type.units.contains(_unit)) {
                                      _unit = type.units.first;
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _priceController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                textInputAction: TextInputAction.next,
                                decoration: _decoration(
                                  context,
                                  'Đơn giá *',
                                  hint: '100000',
                                  suffix: Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: Center(
                                      widthFactor: 1,
                                      child: Text(
                                        'đ / $_unit',
                                        style: TextStyle(
                                          color: colors.onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                validator: (value) {
                                  final amount = int.tryParse(
                                    (value ?? '').trim(),
                                  );
                                  if (amount == null || amount <= 0) {
                                    return 'Nhập đơn giá lớn hơn 0.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String>(
                                initialValue: _unit,
                                decoration: _decoration(
                                  context,
                                  'Đơn vị tính *',
                                ),
                                dropdownColor: colors.surface,
                                items: [
                                  for (final unit in _billingType.units)
                                    DropdownMenuItem(
                                      value: unit,
                                      child: Text(unit),
                                    ),
                                ],
                                onChanged: (unit) {
                                  if (unit != null) {
                                    setState(() => _unit = unit);
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _descriptionController,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                minLines: 3,
                                maxLines: 4,
                                maxLength: 200,
                                decoration: _decoration(
                                  context,
                                  'Mô tả (tùy chọn)',
                                  hint: 'Thông tin ngắn về dịch vụ',
                                ),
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
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.outlineVariant)),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: widget.isSaving ? null : _submit,
                      icon: widget.isSaving
                          ? const SizedBox.square(
                              dimension: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              widget.showStepIndicator
                                  ? Icons.arrow_forward_rounded
                                  : Icons.check_rounded,
                            ),
                      label: Text(widget.buttonLabel),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceFormHeader extends StatelessWidget {
  const _ServiceFormHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Quay lại',
              onPressed: onBack,
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: colors.onSurface,
              ),
            ),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}
