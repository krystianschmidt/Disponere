import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../home/home_screen.dart';
import '../journal/journal_screen.dart';
import '../tasks/tasks_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: IndexedStack(
        index: _index,
        children: const [
          HomeScreen(),
          JournalScreen(),
          TasksScreen(),
        ],
      ),
      bottomNavigationBar: _NavBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.currentIndex, required this.onTap});

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: NavigationBar(
        backgroundColor: AppColors.bg,
        indicatorColor: AppColors.accent.withValues(alpha: 0.15),
        selectedIndex: currentIndex,
        onDestinationSelected: onTap,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.mic_none_rounded, color: AppColors.textDim),
            selectedIcon: Icon(Icons.mic_rounded, color: AppColors.accent),
            label: 'Aufnehmen',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined, color: AppColors.textDim),
            selectedIcon: Icon(Icons.auto_stories, color: AppColors.accent),
            label: 'Journal',
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline_rounded, color: AppColors.textDim),
            selectedIcon: Icon(Icons.check_circle_rounded, color: AppColors.accent),
            label: 'Aufgaben',
          ),
        ],
      ),
    );
  }
}
