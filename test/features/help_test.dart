// Widget-Test für die Hilfe/FAQ-Seite (statisches Akkordeon).

import 'package:disponere/features/settings/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/l10n_app.dart';

void main() {
  testWidgets('FAQ klappt Antworten auf und wieder zu', (tester) async {
    await tester.pumpWidget(l10nApp(const HelpScreen()));

    const q = 'Kann ich die Zuordnung korrigieren?';
    expect(find.textContaining('Öffne den Eintrag'), findsNothing);

    await tester.tap(find.text(q));
    await tester.pumpAndSettle();
    expect(find.textContaining('Öffne den Eintrag'), findsOneWidget);

    await tester.tap(find.text(q));
    await tester.pumpAndSettle();
    expect(find.textContaining('Öffne den Eintrag'), findsNothing);
  });
}
