import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Floating monochrome bottom navigation shell for authenticated top-level tabs.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const List<_NavDestination> _destinations = [
    _NavDestination(
      label: 'Messages',
      assetPath: 'assets/icons/navigation/messages.png',
      fallbackIcon: Icons.chat_bubble_outline_rounded,
    ),
    _NavDestination(
      label: 'Profile',
      assetPath: 'assets/icons/navigation/profile.png',
      fallbackIcon: Icons.person_outline_rounded,
    ),
    _NavDestination(
      label: 'Settings',
      assetPath: 'assets/icons/navigation/settings.png',
      fallbackIcon: Icons.settings_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
      backgroundColor: colors.background,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            6,
            AppSpacing.md,
            12,
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colors.secondaryBackground,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < _destinations.length; i++)
                      Expanded(
                        child: _FloatingNavItem(
                          destination: _destinations[i],
                          isSelected: i == currentIndex,
                          onTap: () {
                            navigationShell.goBranch(
                              i,
                              initialLocation: i == currentIndex,
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavDestination {
  const _NavDestination({
    required this.label,
    required this.assetPath,
    required this.fallbackIcon,
  });

  final String label;
  final String assetPath;
  final IconData fallbackIcon;
}

class _FloatingNavItem extends StatelessWidget {
  const _FloatingNavItem({
    required this.destination,
    required this.isSelected,
    required this.onTap,
  });

  final _NavDestination destination;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final tintColor = isSelected ? colors.chatAccent : colors.secondaryText;

    return Semantics(
      selected: isSelected,
      button: true,
      label: destination.label,
      child: Material(
        color: isSelected
            ? colors.chatAccent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  destination.assetPath,
                  width: 20,
                  height: 20,
                  color: tintColor,
                  colorBlendMode: BlendMode.srcIn,
                  errorBuilder: (_, __, ___) => Icon(
                    destination.fallbackIcon,
                    size: 20,
                    color: tintColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelMedium(color: tintColor).copyWith(
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
