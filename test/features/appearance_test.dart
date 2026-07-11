// Widget-Test für den Darstellung-Screen: Theme-Kachel wählen aktualisiert die
// Einstellung; Auto-Themes sperren die Akzentfarbe (mit Hinweis).

import 'package:disponere/core/theme/theme_controller.dart';
import 'package:disponere/features/settings/appearance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/l10n_app.dart';

Future<ProviderContainer> _pump(WidgetTester tester) async {
  // Große Test-Fläche, damit alle 6 Theme-Kacheln sichtbar/tippbar sind
  // (im Default-800×600 lägen die unteren unter dem Rand).
  tester.view.physicalSize = const Size(500, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: l10nApp(const AppearanceScreen()),
  ));
  await tester.pump();
  return container;
}

void main() {
  testWidgets('Theme-Kachel wählen setzt das Erscheinungsbild', (tester) async {
    final c = await _pump(tester);
    expect(c.read(themeSettingsProvider).themeId, 'dark'); // Default

    await tester.tap(find.text('Hell'));
    await tester.pump();
    expect(c.read(themeSettingsProvider).themeId, 'light');

    await tester.tap(find.text('Papier'));
    await tester.pump();
    expect(c.read(themeSettingsProvider).themeId, 'paper');
  });

  testWidgets('Auto-Theme sperrt den Akzent (Hinweis erscheint)', (tester) async {
    await _pump(tester);
    // Ohne Auto-Theme kein Sperrhinweis.
    expect(find.textContaining('automatisch'), findsNothing);
    expect(find.textContaining('Graustufen'), findsNothing);

    // „Ruhe" (Auto + Graustufe) → Hinweistext.
    await tester.tap(find.text('Ruhe'));
    await tester.pump();
    expect(find.textContaining('Graustufen'), findsOneWidget);

    // „Stimmungsfarbe" (Auto) → generischer Sperrhinweis.
    await tester.tap(find.text('Stimmungsfarbe'));
    await tester.pump();
    expect(find.textContaining('automatisch'), findsOneWidget);
  });

  testWidgets('alle 6 Erscheinungsbilder werden angezeigt', (tester) async {
    await _pump(tester);
    for (final name in ['Dunkel', 'Hell', 'Papier', 'Stimmungsfarbe', 'Ruhe', 'Tagesverlauf']) {
      expect(find.text(name), findsOneWidget);
    }
  });
}
