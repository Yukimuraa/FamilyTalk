import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Minimal monochrome FamilyTalk wordmark.
class FtWordmark extends StatelessWidget {
  const FtWordmark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 28 : 34,
          height: compact ? 28 : 34,
          decoration: BoxDecoration(
            color: colors.primaryButton,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          child: Icon(
            Icons.forum_outlined,
            size: compact ? 16 : 19,
            color: colors.primaryButtonText,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'FamilyTalk',
          style: (compact
                  ? AppTypography.titleMedium(color: colors.primaryText)
                  : AppTypography.headlineMedium(color: colors.primaryText))
              .copyWith(letterSpacing: -0.6),
        ),
      ],
    );
  }
}

/// Responsive, centered safe-area container for phone, tablet, and desktop widths.
class FtResponsiveContainer extends StatelessWidget {
  const FtResponsiveContainer({
    super.key,
    required this.child,
    this.scrollable = true,
    this.maxWidth = AppSpacing.maxContentWidth,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.screenHorizontal,
      vertical: AppSpacing.screenVertical,
    ),
  });

  final Widget child;
  final bool scrollable;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final constrained = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );

    if (!scrollable) {
      return SafeArea(child: constrained);
    }

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: constrained,
            ),
          );
        },
      ),
    );
  }
}
