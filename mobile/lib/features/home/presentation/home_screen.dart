import 'package:flutter/material.dart';
import '../../../app/app_state.dart';
import '../../conversations/presentation/conversations_screen.dart';

/// Home entry point delegating to the monochrome [ConversationsScreen].
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return ConversationsScreen(appState: appState);
  }
}
