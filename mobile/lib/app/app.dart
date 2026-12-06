import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/routing/app_router.dart';
import '../core/theme/app_theme.dart';
import 'app_state.dart';

/// Root widget for FamilyTalk with reactive Light, Dark, and System theming.
class FamilyTalkApp extends StatefulWidget {
  const FamilyTalkApp({
    super.key,
    this.appState,
    this.initialLocation = AppRoutes.welcome,
  });

  final AppState? appState;
  final String initialLocation;

  @override
  State<FamilyTalkApp> createState() => _FamilyTalkAppState();
}

class _FamilyTalkAppState extends State<FamilyTalkApp>
    with WidgetsBindingObserver {
  late final AppState _appState;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appState = widget.appState ?? AppState();
    _appState.loadSavedTheme();
    _appState.setAppForeground(true);
    _router = createAppRouter(
      _appState,
      initialLocation: widget.initialLocation,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isForeground = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _appState.setAppForeground(isForeground);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appState.setAppForeground(false);
    _router.dispose();
    if (widget.appState == null) {
      _appState.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appState,
      builder: (context, _) {
        return MaterialApp.router(
          title: 'FamilyTalk',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _appState.themeMode,
          routerConfig: _router,
        );
      },
    );
  }
}
