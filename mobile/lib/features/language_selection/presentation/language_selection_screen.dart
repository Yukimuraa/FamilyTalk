import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/constants/app_languages.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';

/// Screen for selecting the user's preferred language.
class LanguageSelectionScreen extends StatefulWidget {
  const LanguageSelectionScreen({
    super.key,
    required this.appState,
    this.isOnboardingFlow = false,
  });

  final AppState appState;
  final bool isOnboardingFlow;

  @override
  State<LanguageSelectionScreen> createState() => _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  late AppLanguage _draftSelection;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _draftSelection = widget.appState.selectedLanguage;
  }

  Future<void> _saveSelection() async {
    setState(() => _errorMessage = null);

    try {
      await widget.appState.selectLanguage(_draftSelection);
      if (!mounted) return;
      if (widget.isOnboardingFlow || !context.canPop()) {
        context.go(AppRoutes.home);
      } else {
        context.pop();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = widget.appState.isBusy;

    return Scaffold(
      appBar: AppBar(
        leading: context.canPop()
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Back',
                onPressed: isBusy ? null : () => context.pop(),
              )
            : null,
      ),
      body: FtResponsiveContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose your language',
                  style: AppTypography.headlineMedium(),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Select the language you feel most comfortable reading and writing in. You can change this anytime in your settings.',
                  style: AppTypography.bodyLarge(color: AppColors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_errorMessage != null) ...[
                  FtBanner(message: _errorMessage!),
                  const SizedBox(height: AppSpacing.md),
                ],
                for (final language in AppLanguage.values) ...[
                  _LanguageOptionTile(
                    language: language,
                    isSelected: _draftSelection == language,
                    onTap: isBusy
                        ? null
                        : () => setState(() => _draftSelection = language),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.secondaryText,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Language settings can be updated later whenever you need.',
                        style: AppTypography.bodyMedium(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: ListenableBuilder(
                listenable: widget.appState,
                builder: (context, _) {
                  return FtButton(
                    label: widget.isOnboardingFlow ? 'Continue' : 'Save language',
                    isLoading: widget.appState.isBusy,
                    onPressed: _saveSelection,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageOptionTile extends StatelessWidget {
  const _LanguageOptionTile({
    required this.language,
    required this.isSelected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryAccentSoft : AppColors.white,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: isSelected ? AppColors.primaryAccent : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.label,
                    style: AppTypography.titleMedium(
                      color: isSelected
                          ? AppColors.primaryAccentPressed
                          : AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    language.description,
                    style: AppTypography.bodyMedium(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected ? AppColors.primaryAccent : AppColors.mutedText,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
