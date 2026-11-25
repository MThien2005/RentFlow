import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// RentFlow logo lockup using the supplied brand mark and a theme-aware wordmark.
class RentFlowLogo extends StatelessWidget {
  const RentFlowLogo({
    this.size = 56,
    this.showWordmark = true,
    this.lightOnDark = true,
    super.key,
  });

  final double size;
  final bool showWordmark;
  final bool lightOnDark;

  @override
  Widget build(BuildContext context) {
    final rentColor = lightOnDark
        ? Colors.white
        : RentFlowPalette.lightText;
    final flowColor = lightOnDark
        ? const Color(0xFF3CD7C0)
        : RentFlowPalette.accent;
    final wordmarkRole = Theme.of(context).textTheme.titleMedium;
    final mark = Image.asset(
      'assets/images/rentflow_logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      excludeFromSemantics: true,
    );
    final wordmarkStyle = wordmarkRole?.copyWith(
      fontFamily: RentFlowTypography.display,
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.05,
    );

    return Semantics(
      label: 'RentFlow',
      image: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          if (showWordmark) ...[
            const SizedBox(width: 4),
            Text.rich(
              TextSpan(
                style: wordmarkStyle,
                children: [
                  TextSpan(
                    text: 'Rent',
                    style: TextStyle(color: rentColor),
                  ),
                  TextSpan(
                    text: 'Flow',
                    style: TextStyle(color: flowColor),
                  ),
                ],
              ),
              textScaler: TextScaler.noScaling,
              semanticsLabel: 'RentFlow',
            ),
          ],
        ],
      ),
    );
  }
}
