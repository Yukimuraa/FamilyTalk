import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../app/app_state.dart';
import '../../../core/constants/app_languages.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/theme_switcher.dart';

/// Minimal, editorial Settings screen for Appearance, Language, and About FamilyTalk.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.appState,
    this.packageInfoLoader,
  });

  final AppState appState;
  final Future<PackageInfo> Function()? packageInfoLoader;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _versionLabel = '1.0.0';

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info =
          await (widget.packageInfoLoader?.call() ?? PackageInfo.fromPlatform());
      if (!mounted) return;
      final version = info.version.trim();
      final build = info.buildNumber.trim();
      if (version.isNotEmpty) {
        setState(() {
          _versionLabel = build.isNotEmpty ? '$version ($build)' : version;
        });
      }
    } catch (_) {
      // Keep default fallback version when platform metadata is unavailable.
    }
  }

  Future<void> _selectLanguage(AppLanguage language) async {
    if (widget.appState.selectedLanguage == language) return;
    try {
      await widget.appState.selectLanguage(language);
    } on ApiException catch (e) {
      if (!mounted) return;
      final errorColor = Theme.of(context).colorScheme.error;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: errorColor,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      final errorColor = Theme.of(context).colorScheme.error;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Unable to update language preference.'),
            backgroundColor: errorColor,
          ),
        );
    }
  }

  Future<void> _toggleActiveStatus(bool next) async {
    try {
      await widget.appState.setShowActiveStatus(next);
    } on ApiException catch (e) {
      if (!mounted) return;
      final errorColor = Theme.of(context).colorScheme.error;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: errorColor,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      final errorColor = Theme.of(context).colorScheme.error;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Unable to update active status setting.'),
            backgroundColor: errorColor,
          ),
        );
    }
  }

  void _showPrivacyDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Privacy'),
          content: const Text(
            'FamilyTalk messages, voice recordings, and profile photos are restricted to members of your invited family groups. Reminders are saved to your account without push notification delivery.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _showAboutDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('About FamilyTalk'),
          content: Text(
            'FamilyTalk\nCloser, in every language.\n\nVersion $_versionLabel\n\nMultilingual family messaging across English, Filipino / Tagalog, and Hiligaynon / Ilonggo.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final activeLang = widget.appState.selectedLanguage;

        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xxl * 2 + AppSpacing.lg,
              ),
              children: [
                Text(
                  'Settings',
                  style: AppTypography.headlineMedium(color: colors.primaryText),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'APPEARANCE',
                  style: AppTypography.labelMedium(color: colors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.border),
                  ),
                  child: ThemeSwitcher(
                    selectedMode: widget.appState.themeMode,
                    onChanged: widget.appState.setThemeMode,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.border),
                  ),
                  child: Semantics(
                    toggled: widget.appState.reactionSoundsEnabled,
                    label: 'Reaction sounds switch',
                    child: InkWell(
                      onTap: () => widget.appState.setReactionSoundsEnabled(
                        !widget.appState.reactionSoundsEnabled,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Reaction sounds',
                                    style: AppTypography.titleMedium(
                                      color: colors.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Play a sound when someone reacts to a message.',
                                    style: AppTypography.labelMedium(
                                      color: colors.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Switch.adaptive(
                              value: widget.appState.reactionSoundsEnabled,
                              activeThumbColor: Colors.white,
                              activeTrackColor: colors.chatAccent,
                              onChanged:
                                  widget.appState.setReactionSoundsEnabled,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.border),
                  ),
                  child: Semantics(
                    toggled: widget.appState.showActiveStatus,
                    label: "Show when I'm active switch",
                    child: InkWell(
                      onTap: widget.appState.isUpdatingPresencePreference
                          ? null
                          : () => _toggleActiveStatus(
                                !widget.appState.showActiveStatus,
                              ),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Show when I'm active",
                                    style: AppTypography.titleMedium(
                                      color: colors.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "Let your friends see when you're active on FamilyTalk.",
                                    style: AppTypography.labelMedium(
                                      color: colors.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Switch.adaptive(
                              value: widget.appState.showActiveStatus,
                              activeThumbColor: Colors.white,
                              activeTrackColor: colors.chatAccent,
                              onChanged:
                                  widget.appState.isUpdatingPresencePreference
                                      ? null
                                      : _toggleActiveStatus,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'LANGUAGE',
                  style: AppTypography.labelMedium(color: colors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < AppLanguage.values.length; i++)
                        _LanguageOptionRow(
                          language: AppLanguage.values[i],
                          selected: AppLanguage.values[i] == activeLang,
                          onTap: () => _selectLanguage(AppLanguage.values[i]),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'ABOUT FAMILYTALK',
                  style: AppTypography.labelMedium(color: colors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'FamilyTalk',
                                    style: AppTypography.titleMedium(
                                      color: colors.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Closer, in every language.',
                                    style: AppTypography.labelMedium(
                                      color: colors.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'v$_versionLabel',
                              style: AppTypography.labelMedium(
                                color: colors.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _SettingsLinkRow(
                        icon: Icons.lock_outline,
                        label: 'Privacy',
                        onTap: _showPrivacyDialog,
                      ),
                      _SettingsLinkRow(
                        icon: Icons.info_outline,
                        label: 'About',
                        onTap: _showAboutDialog,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LanguageOptionRow extends StatelessWidget {
  const _LanguageOptionRow({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 3,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                language.label,
                style: AppTypography.bodyMedium(
                  color: selected ? colors.chatAccent : colors.primaryText,
                ).copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              Icon(
                Icons.check_rounded,
                size: 18,
                color: colors.chatAccent,
              ),
          ],
        ),
      ),
    );
  }
}

class _SettingsLinkRow extends StatelessWidget {
  const _SettingsLinkRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 3,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: colors.secondaryText),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: AppTypography.bodyMedium(color: colors.primaryText),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: colors.secondaryText),
          ],
        ),
      ),
    );
  }
}
