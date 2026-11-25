import 'package:flutter/material.dart';

import 'service_ui.dart';

class ServiceStepIndicator extends StatelessWidget {
  const ServiceStepIndicator({required this.currentStep, super.key});

  final int currentStep;

  static const _labels = ['Thông tin', 'Phạm vi áp dụng', 'Hoàn tất'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        for (var index = 0; index < _labels.length; index++) ...[
          _StepNode(
            index: index,
            currentStep: currentStep,
            label: _labels[index],
          ),
          if (index < _labels.length - 1)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 20),
                color: currentStep > index + 1
                    ? ServiceVisuals.teal
                    : colors.outlineVariant,
              ),
            ),
        ],
      ],
    );
  }
}

class _StepNode extends StatelessWidget {
  const _StepNode({
    required this.index,
    required this.currentStep,
    required this.label,
  });

  final int index;
  final int currentStep;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final complete = currentStep > index + 1;
    final current = currentStep == index + 1;
    final background = complete
        ? ServiceVisuals.teal
        : current
        ? colors.primary
        : colors.surfaceContainerHighest;
    final foreground = (complete || current)
        ? Colors.white
        : colors.onSurfaceVariant;

    return SizedBox(
      width: index == 1 ? 116 : 58,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: background,
              shape: BoxShape.circle,
              border: Border.all(
                color: complete || current ? background : colors.outline,
              ),
            ),
            child: Center(
              child: complete
                  ? Icon(Icons.check_rounded, size: 16, color: foreground)
                  : Text(
                      '${index + 1}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: current ? colors.onSurface : colors.onSurfaceVariant,
              fontWeight: current ? FontWeight.w700 : FontWeight.w500,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}
