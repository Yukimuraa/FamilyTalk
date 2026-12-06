import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Circular monochrome avatar displaying an optional photo or 1-2 uppercase initials.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.inverted = false,
    this.imageBytes,
    this.showActiveDot = false,
  });

  final String name;
  final double size;
  final bool inverted;
  final Uint8List? imageBytes;
  final bool showActiveDot;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bg = inverted ? colors.primaryButton : colors.secondaryBackground;
    final fg = inverted ? colors.primaryButtonText : colors.primaryText;

    final initialsWidget = Text(
      _initials,
      style: AppTypography.labelLarge(color: fg).copyWith(
        fontSize: size * 0.36,
        fontWeight: FontWeight.w700,
      ),
    );

    final bytes = imageBytes;
    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: colors.border),
      ),
      alignment: Alignment.center,
      child: bytes != null && bytes.isNotEmpty
          ? ClipOval(
              child: Image.memory(
                bytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(child: initialsWidget),
              ),
            )
          : initialsWidget,
    );

    if (!showActiveDot) return avatar;

    final dotSize = (size * 0.28).clamp(9.0, 14.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: colors.background, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
