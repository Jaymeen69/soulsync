import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// Intimate Luminescence frosted-glass sanctuary container with soft ambient
/// backlighting and theme-adaptive surface/text contrast.
class RomanticGlassCard extends StatelessWidget {
  const RomanticGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.borderRadius = 24,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = context.ssIsDark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurface.withValues(alpha: 0.88)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : AppColors.borderLight,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? const Color(0xFF100024) : const Color(0xFF6C3EBC))
                .withValues(alpha: isDark ? 0.45 : 0.08),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
          if (isDark)
            BoxShadow(
              color: AppColors.primaryLight.withValues(alpha: 0.07),
              blurRadius: 22,
              spreadRadius: -2,
            ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}
