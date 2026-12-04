import 'package:flutter/material.dart';

/// Strict monochromatic color tokens for FamilyTalk (Light & Dark).
abstract final class AppColors {
  // Core monochrome palette
  static const Color black = Color(0xFF000000);
  static const Color nearBlack = Color(0xFF111111);
  static const Color charcoal = Color(0xFF1C1C1C);
  static const Color darkSurface = Color(0xFF242424);
  static const Color darkBorder = Color(0xFF333333);
  static const Color darkSecondaryText = Color(0xFFA0A0A0);
  static const Color mediumGray = Color(0xFF777777);
  static const Color lightGray = Color(0xFFD9D9D9);
  static const Color lightBorder = Color(0xFFE5E5E5);
  static const Color lightReceivedBubble = Color(0xFFF0F0F0);
  static const Color lightBackground = Color(0xFFF5F7FB);
  static const Color offWhite = Color(0xFFF5F5F5);
  static const Color white = Color(0xFFFFFFFF);

  // Chatroom accent
  static const Color chatAccent = Color(0xFF4A5DF9);
}

/// Theme-aware semantic colors exposed via `Theme.of(context).extension<FamilyTalkColors>()`.
@immutable
class FamilyTalkColors extends ThemeExtension<FamilyTalkColors> {
  const FamilyTalkColors({
    required this.background,
    required this.secondaryBackground,
    required this.surface,
    required this.primaryText,
    required this.secondaryText,
    required this.border,
    required this.sentBubble,
    required this.sentBubbleText,
    required this.receivedBubble,
    required this.receivedBubbleText,
    required this.chatAccent,
    required this.chatAccentText,
    required this.primaryButton,
    required this.primaryButtonText,
  });

  final Color background;
  final Color secondaryBackground;
  final Color surface;
  final Color primaryText;
  final Color secondaryText;
  final Color border;
  final Color sentBubble;
  final Color sentBubbleText;
  final Color receivedBubble;
  final Color receivedBubbleText;
  final Color chatAccent;
  final Color chatAccentText;
  final Color primaryButton;
  final Color primaryButtonText;

  static const FamilyTalkColors light = FamilyTalkColors(
    background: AppColors.lightBackground,
    secondaryBackground: AppColors.white,
    surface: AppColors.white,
    primaryText: AppColors.nearBlack,
    secondaryText: AppColors.mediumGray,
    border: AppColors.lightBorder,
    sentBubble: AppColors.chatAccent,
    sentBubbleText: AppColors.white,
    receivedBubble: AppColors.lightReceivedBubble,
    receivedBubbleText: AppColors.nearBlack,
    chatAccent: AppColors.chatAccent,
    chatAccentText: AppColors.white,
    primaryButton: AppColors.nearBlack,
    primaryButtonText: AppColors.white,
  );

  static const FamilyTalkColors dark = FamilyTalkColors(
    background: AppColors.black,
    secondaryBackground: AppColors.nearBlack,
    surface: AppColors.charcoal,
    primaryText: AppColors.white,
    secondaryText: AppColors.darkSecondaryText,
    border: AppColors.darkBorder,
    sentBubble: AppColors.chatAccent,
    sentBubbleText: AppColors.white,
    receivedBubble: AppColors.darkSurface,
    receivedBubbleText: AppColors.white,
    chatAccent: AppColors.chatAccent,
    chatAccentText: AppColors.white,
    primaryButton: AppColors.white,
    primaryButtonText: AppColors.nearBlack,
  );

  @override
  FamilyTalkColors copyWith({
    Color? background,
    Color? secondaryBackground,
    Color? surface,
    Color? primaryText,
    Color? secondaryText,
    Color? border,
    Color? sentBubble,
    Color? sentBubbleText,
    Color? receivedBubble,
    Color? receivedBubbleText,
    Color? chatAccent,
    Color? chatAccentText,
    Color? primaryButton,
    Color? primaryButtonText,
  }) {
    return FamilyTalkColors(
      background: background ?? this.background,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      surface: surface ?? this.surface,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      border: border ?? this.border,
      sentBubble: sentBubble ?? this.sentBubble,
      sentBubbleText: sentBubbleText ?? this.sentBubbleText,
      receivedBubble: receivedBubble ?? this.receivedBubble,
      receivedBubbleText: receivedBubbleText ?? this.receivedBubbleText,
      chatAccent: chatAccent ?? this.chatAccent,
      chatAccentText: chatAccentText ?? this.chatAccentText,
      primaryButton: primaryButton ?? this.primaryButton,
      primaryButtonText: primaryButtonText ?? this.primaryButtonText,
    );
  }

  @override
  FamilyTalkColors lerp(covariant ThemeExtension<FamilyTalkColors>? other, double t) {
    if (other is! FamilyTalkColors) return this;
    return FamilyTalkColors(
      background: Color.lerp(background, other.background, t)!,
      secondaryBackground:
          Color.lerp(secondaryBackground, other.secondaryBackground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      border: Color.lerp(border, other.border, t)!,
      sentBubble: Color.lerp(sentBubble, other.sentBubble, t)!,
      sentBubbleText: Color.lerp(sentBubbleText, other.sentBubbleText, t)!,
      receivedBubble: Color.lerp(receivedBubble, other.receivedBubble, t)!,
      receivedBubbleText:
          Color.lerp(receivedBubbleText, other.receivedBubbleText, t)!,
      chatAccent: Color.lerp(chatAccent, other.chatAccent, t)!,
      chatAccentText: Color.lerp(chatAccentText, other.chatAccentText, t)!,
      primaryButton: Color.lerp(primaryButton, other.primaryButton, t)!,
      primaryButtonText:
          Color.lerp(primaryButtonText, other.primaryButtonText, t)!,
    );
  }
}

extension FamilyTalkThemeContext on BuildContext {
  FamilyTalkColors get ftColors =>
      Theme.of(this).extension<FamilyTalkColors>() ?? FamilyTalkColors.light;
}
