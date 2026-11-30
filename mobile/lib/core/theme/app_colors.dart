import 'package:flutter/material.dart';

/// Core color tokens for FamilyTalk.
///
/// Warm, calm, human-centered palette with high contrast and subtle surfaces.
abstract final class AppColors {
  static const Color background = Color(0xFFFAF9F6);
  static const Color primaryText = Color(0xFF242424);
  static const Color secondaryText = Color(0xFF5F5E5B);
  static const Color mutedText = Color(0xFF8A8884);

  static const Color primaryAccent = Color(0xFF557C9E);
  static const Color primaryAccentPressed = Color(0xFF446684);
  static const Color primaryAccentSoft = Color(0xFFEBF1F5);

  static const Color secondaryAccent = Color(0xFFA5B5A0);
  static const Color secondaryAccentSoft = Color(0xFFEEF2EC);

  static const Color surface = Color(0xFFF0EFEA);
  static const Color white = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE2E0D8);
  static const Color borderFocused = Color(0xFF557C9E);

  static const Color error = Color(0xFFB54747);
  static const Color errorSoft = Color(0xFFFDF2F2);
  static const Color success = Color(0xFF4A7C59);
  static const Color successSoft = Color(0xFFF0F6F2);
}
