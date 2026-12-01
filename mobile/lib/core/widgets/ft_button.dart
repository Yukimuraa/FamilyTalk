import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

enum FtButtonVariant { primary, secondary, text }

typedef AppButton = FtButton;

/// Monochrome, theme-aware button component with loading and disabled states.
class FtButton extends StatelessWidget {
  const FtButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = FtButtonVariant.primary,
    this.isLoading = false,
    this.fullWidth = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final FtButtonVariant variant;
  final bool isLoading;
  final bool fullWidth;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final effectiveOnPressed = isLoading ? null : onPressed;

    final child = isLoading
        ? SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                variant == FtButtonVariant.primary
                    ? colors.primaryButtonText
                    : colors.primaryText,
              ),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          );

    final Widget button = switch (variant) {
      FtButtonVariant.primary => FilledButton(
          onPressed: effectiveOnPressed,
          style: FilledButton.styleFrom(
            backgroundColor: colors.primaryButton,
            foregroundColor: colors.primaryButtonText,
            disabledBackgroundColor:
                colors.primaryButton.withValues(alpha: 0.4),
            disabledForegroundColor:
                colors.primaryButtonText.withValues(alpha: 0.85),
            minimumSize: const Size(0, 50),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            textStyle: AppTypography.labelLarge(color: colors.primaryButtonText),
            elevation: 0,
          ),
          child: child,
        ),
      FtButtonVariant.secondary => OutlinedButton(
          onPressed: effectiveOnPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: colors.background,
            foregroundColor: colors.primaryText,
            disabledForegroundColor: colors.secondaryText,
            minimumSize: const Size(0, 50),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            side: BorderSide(color: colors.border, width: 1.2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            textStyle: AppTypography.labelLarge(color: colors.primaryText),
          ),
          child: child,
        ),
      FtButtonVariant.text => TextButton(
          onPressed: effectiveOnPressed,
          style: TextButton.styleFrom(
            foregroundColor: colors.primaryText,
            disabledForegroundColor: colors.secondaryText,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            textStyle: AppTypography.labelLarge(color: colors.primaryText),
          ),
          child: child,
        ),
    };

    if (!fullWidth || variant == FtButtonVariant.text) {
      return button;
    }

    return SizedBox(width: double.infinity, child: button);
  }
}
