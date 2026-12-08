import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';

enum SoulSyncButtonVariant { primary, secondary, outlined, ghost }

class SoulSyncButton extends StatelessWidget {
  const SoulSyncButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = SoulSyncButtonVariant.primary,
    this.isLoading = false,
    this.icon,
    this.width,
    this.height = 54,
  });

  final String label;
  final VoidCallback? onPressed;
  final SoulSyncButtonVariant variant;
  final bool isLoading;
  final IconData? icon;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isDark = context.ssIsDark;
    final primaryFg =
        variant == SoulSyncButtonVariant.primary ? context.ssOnPrimary : Colors.white;
    final spinnerColor = (variant == SoulSyncButtonVariant.outlined ||
            variant == SoulSyncButtonVariant.ghost)
        ? context.ssPrimary
        : primaryFg;

    final child = isLoading
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(spinnerColor),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelLarge,
                ),
              ),
            ],
          );

    if (variant == SoulSyncButtonVariant.primary) {
      final enabled = !isLoading && onPressed != null;
      return SizedBox(
        width: width ?? double.infinity,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: enabled
                ? (isDark
                    ? AppColors.luminescentButtonGradient
                    : AppColors.lightPrimaryGradient)
                : null,
            color: enabled
                ? null
                : (isDark
                    ? AppColors.darkSurfaceHighest
                    : const Color(0xFFD6CBEB)),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: (isDark
                              ? AppColors.primaryLight
                              : AppColors.primary)
                          .withValues(alpha: 0.34),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: ElevatedButton(
            onPressed: isLoading ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              foregroundColor: context.ssOnPrimary,
              disabledForegroundColor:
                  isDark ? AppColors.darkTextHint : AppColors.textSecondary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: child,
          ),
        ),
      );
    }

    Widget button;
    switch (variant) {
      case SoulSyncButtonVariant.primary:
        button = const SizedBox.shrink();
      case SoulSyncButtonVariant.secondary:
        button = ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor:
                isDark ? AppColors.darkSurfaceHigh : AppColors.accent,
            foregroundColor:
                isDark ? AppColors.darkTextPrimary : Colors.white,
            side: isDark
                ? BorderSide(color: Colors.white.withValues(alpha: 0.14))
                : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          child: child,
        );
      case SoulSyncButtonVariant.outlined:
        button = OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          child: child,
        );
      case SoulSyncButtonVariant.ghost:
        button = TextButton(
          onPressed: isLoading ? null : onPressed,
          child: child,
        );
    }

    return SizedBox(
      width: width ?? double.infinity,
      height: height,
      child: button,
    );
  }
}
