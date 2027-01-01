import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    required this.label,
    required this.onPressed,
    required this.isLoading,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final child = isLoading
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Đang xử lý',
                style: RentFlowTypography.control(
                  context,
                ).copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: RentFlowTypography.control(
                  context,
                ).copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 10),
              Icon(
                isIOS
                    ? CupertinoIcons.arrow_right
                    : Icons.arrow_forward_rounded,
                size: 19,
                color: Colors.white,
              ),
            ],
          );

    return SizedBox(
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF00A8E8), Color(0xFF145BD1)],
          ),
          borderRadius: BorderRadius.circular(15),
        ),
        child: isIOS
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 54),
                borderRadius: BorderRadius.circular(15),
                onPressed: isLoading ? null : onPressed,
                child: child,
              )
            : Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  onTap: isLoading ? null : onPressed,
                  borderRadius: BorderRadius.circular(15),
                  child: Center(child: child),
                ),
              ),
      ),
    );
  }
}
