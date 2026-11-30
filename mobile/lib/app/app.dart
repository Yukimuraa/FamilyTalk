import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/routing/app_router.dart';
import '../core/theme/app_theme.dart';
import 'app_state.dart';

/// Root widget for FamilyTalk.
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

class _FamilyTalkAppState extends State<FamilyTalkApp> {
  late final AppState _appState;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _appState = widget.appState ?? AppState();
    _router = createAppRouter(
      _appState,
      initialLocation: widget.initialLocation,
    );
  }

  @override
  void dispose() {
    _router.dispose();
    if (widget.appState == null) {
      _appState.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FamilyTalk',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: _router,
    );
  }
}
