import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Restrained, warm FamilyTalk wordmark.
class FtWordmark extends StatelessWidget {
  const FtWordmark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 30 : 36,
          height: compact ? 30 : 36,
          decoration: BoxDecoration(
            color: AppColors.primaryAccentSoft,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            border: Border.all(
              color: AppColors.primaryAccent.withValues(alpha: 0.25),
            ),
          ),
          child: Icon(
            Icons.forum_outlined,
            size: compact ? 17 : 20,
            color: AppColors.primaryAccent,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'FamilyTalk',
          style: (compact
                  ? AppTypography.titleMedium()
                  : AppTypography.headlineMedium())
              .copyWith(letterSpacing: -0.5),
        ),
      ],
    );
  }
}

/// Responsive, centered safe-area scaffold wrapper for phone & tablet widths.
class FtResponsiveContainer extends StatelessWidget {
  const FtResponsiveContainer({
    super.key,
    required this.child,
    this.scrollable = true,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.screenHorizontal,
      vertical: AppSpacing.screenVertical,
    ),
  });

  final Widget child;
  final bool scrollable;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final constrained = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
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
