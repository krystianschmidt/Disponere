// Widget-Test für die Einführung (Onboarding): durchklicken und überspringen
// rufen jeweils onDone.

import 'package:disponere/features/onboarding/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('durchklicken bis zum Ende ruft onDone', (tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(home: OnboardingScreen(onDone: () => done = true)));

    expect(find.text('Sprich einfach los'), findsOneWidget);
    // Kein pumpAndSettle: der Screen hat Dauer-Animationen (Puls/Wellenform).
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Weiter'));
      await tester.pump(); // setState
      await tester.pump(const Duration(milliseconds: 400)); // AnimatedSwitcher fertig
    }
    expect(find.text('Alles bleibt privat'), findsOneWidget);
    expect(done, isFalse);

    await tester.tap(find.text("Los geht's"));
    expect(done, isTrue);
  });

  testWidgets('Überspringen ruft onDone', (tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(home: OnboardingScreen(onDone: () => done = true)));
    await tester.pump();
    await tester.tap(find.text('Überspringen'));
    expect(done, isTrue);
  });
}
