import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:disponere/core/theme/app_palette.dart';

import '../../l10n/app_localizations.dart';
import '../home/home_screen.dart';
import '../journal/journal_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // Android-Zurück: aus Journal/Aufgaben/Einstellungen (Tab 1–3) NICHT die App
    // schließen, sondern zurück auf „Aufnehmen" (Tab 0). Nur auf Tab 0 darf der
    // Pop durchgehen (App verlassen). canPop=false fängt den Back-Gesture ab, der
    // Callback schaltet dann den Tab um. (Geräte-Befund 2026-07-08.)
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Im Journal-Auswahl-Modus: erst nur die Mehrfachauswahl verlassen
        // (nicht den Tab wechseln).
        if (_index == 1 && ref.read(journalSelectionProvider) != null) {
          ref.read(journalSelectionProvider.notifier).state = null;
          return;
        }
        // In einer Aufgaben-Kategorie: erst zurueck zur Aufgaben-Uebersicht
        // (nicht direkt auf Aufnehmen springen).
        if (_index == 2 && ref.read(tasksOpenListProvider) != null) {
          ref.read(tasksOpenListProvider.notifier).state = null;
          return;
        }
        if (_index != 0) setState(() => _index = 0);
      },
      child: Scaffold(
        backgroundColor: context.colors.bg,
        body: IndexedStack(
          index: _index,
          children: const [
            HomeScreen(),
            JournalScreen(),
            TasksScreen(),
            SettingsScreen(),
          ],
        ),
        bottomNavigationBar: _NavBar(
          currentIndex: _index,
          onTap: (i) {
            // Re-Tap auf den Aufgaben-Tab in einer Kategorie -> zurueck zur
            // Uebersicht (statt nichts zu tun).
            if (i == 2 &&
                _index == 2 &&
                ref.read(tasksOpenListProvider) != null) {
              ref.read(tasksOpenListProvider.notifier).state = null;
              return;
            }
            setState(() => _index = i);
          },
        ),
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
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: context.colors.bg,
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      child: NavigationBar(
        backgroundColor: context.colors.bg,
        indicatorColor: context.colors.accent.withValues(alpha: 0.15),
        selectedIndex: currentIndex,
        onDestinationSelected: onTap,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.mic_none_rounded, color: context.colors.textDim),
            selectedIcon: Icon(Icons.mic_rounded, color: context.colors.accent),
            label: l10n.navRecord,
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined, color: context.colors.textDim),
            selectedIcon: Icon(Icons.auto_stories, color: context.colors.accent),
            label: l10n.navJournal,
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline_rounded, color: context.colors.textDim),
            selectedIcon: Icon(Icons.check_circle_rounded, color: context.colors.accent),
            label: l10n.navTasks,
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded, color: context.colors.textDim),
            selectedIcon: Icon(Icons.tune_rounded, color: context.colors.accent),
            label: l10n.navSettings,
          ),
        ],
      ),
    );
  }
}
