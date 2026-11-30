import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Typography scale using Manrope for headings and Inter for body copy.
/// Falls back cleanly to system sans-serif fonts when offline.
abstract final class AppTypography {
  static const List<String> _headingFallback = [
    'Manrope',
    'SF Pro Display',
    'Roboto',
    'sans-serif',
  ];

  static const List<String> _bodyFallback = [
    'Inter',
    'SF Pro Text',
    'Roboto',
    'sans-serif',
  ];

  static TextStyle displayLarge({Color color = AppColors.primaryText}) {
    return GoogleFonts.manrope(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.2,
      letterSpacing: -0.6,
      color: color,
    ).copyWith(fontFamilyFallback: _headingFallback);
  }

  static TextStyle headlineMedium({Color color = AppColors.primaryText}) {
    return GoogleFonts.manrope(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      height: 1.25,
      letterSpacing: -0.4,
      color: color,
    ).copyWith(fontFamilyFallback: _headingFallback);
  }

  static TextStyle titleMedium({Color color = AppColors.primaryText}) {
    return GoogleFonts.manrope(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: -0.2,
      color: color,
    ).copyWith(fontFamilyFallback: _headingFallback);
  }

  static TextStyle bodyLarge({Color color = AppColors.primaryText}) {
    return GoogleFonts.inter(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextStyle bodyMedium({Color color = AppColors.secondaryText}) {
    return GoogleFonts.inter(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextStyle labelLarge({Color color = AppColors.primaryText}) {
    return GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: -0.1,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextStyle labelMedium({Color color = AppColors.secondaryText}) {
    return GoogleFonts.inter(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextTheme buildTextTheme() {
    return TextTheme(
      displayLarge: displayLarge(),
      headlineMedium: headlineMedium(),
      titleMedium: titleMedium(),
      bodyLarge: bodyLarge(),
      bodyMedium: bodyMedium(),
      labelLarge: labelLarge(),
      labelMedium: labelMedium(),
    );
  }
}
