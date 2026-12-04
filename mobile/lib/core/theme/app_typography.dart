import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Typography scale using Manrope for headings and Inter for body copy.
/// Colors are intentionally omitted from base styles so they adapt to active [ThemeData].
abstract final class AppTypography {
  static const List<String> emojiFallback = [
    'Noto Color Emoji',
    'Apple Color Emoji',
    'Segoe UI Emoji',
    'Noto Sans Symbols',
    'sans-serif',
  ];

  static const List<String> _headingFallback = [
    'Manrope',
    'SF Pro Display',
    'Roboto',
    'sans-serif',
    ...emojiFallback,
  ];

  static const List<String> _bodyFallback = [
    'Inter',
    'SF Pro Text',
    'Roboto',
    'sans-serif',
    ...emojiFallback,
  ];

  static TextStyle emojiStyle({double fontSize = 18}) {
    return TextStyle(
      fontSize: fontSize,
      fontFamilyFallback: emojiFallback,
    );
  }

  static TextStyle displayLarge({Color? color}) {
    return GoogleFonts.manrope(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.18,
      letterSpacing: -0.7,
      color: color,
    ).copyWith(fontFamilyFallback: _headingFallback);
  }

  static TextStyle headlineMedium({Color? color}) {
    return GoogleFonts.manrope(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      height: 1.24,
      letterSpacing: -0.4,
      color: color,
    ).copyWith(fontFamilyFallback: _headingFallback);
  }

  static TextStyle titleMedium({Color? color}) {
    return GoogleFonts.manrope(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      height: 1.32,
      letterSpacing: -0.2,
      color: color,
    ).copyWith(fontFamilyFallback: _headingFallback);
  }

  static TextStyle bodyLarge({Color? color}) {
    return GoogleFonts.inter(
      fontSize: 15.5,
      fontWeight: FontWeight.w400,
      height: 1.48,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextStyle bodyMedium({Color? color}) {
    return GoogleFonts.inter(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextStyle labelLarge({Color? color}) {
    return GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: -0.1,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextStyle labelMedium({Color? color}) {
    return GoogleFonts.inter(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: color,
    ).copyWith(fontFamilyFallback: _bodyFallback);
  }

  static TextTheme buildTextTheme({
    required Color primaryText,
    required Color secondaryText,
  }) {
    return TextTheme(
      displayLarge: displayLarge(color: primaryText),
      headlineMedium: headlineMedium(color: primaryText),
      titleMedium: titleMedium(color: primaryText),
      bodyLarge: bodyLarge(color: primaryText),
      bodyMedium: bodyMedium(color: secondaryText),
      labelLarge: labelLarge(color: primaryText),
      labelMedium: labelMedium(color: secondaryText),
    );
  }
}
