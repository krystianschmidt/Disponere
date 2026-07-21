// Sprach-Chip für die temporäre Aufnahmesprache (Design-Handoff „1b"): der Chip
// zeigt den aktuellen Code, öffnet ein Popover mit allen Sprachen und meldet die
// Wahl über onChanged zurück — ohne etwas zu persistieren. Beim Öffnen feuert
// onOpened (der Aufnahme-Screen pausiert darüber).

import 'package:disponere/features/capture/recording_language_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/l10n_app.dart';

// Kleiner Wrapper, der die gewählte Sprache hält (wie der echte Screen-State),
// damit der Chip nach onChanged mit dem neuen Code neu baut.
class _Harness extends StatefulWidget {
  const _Harness({required this.onChanged, this.onOpened});
  final ValueChanged<String> onChanged;
  final VoidCallback? onOpened;
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  String _lang = 'de';
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: RecordingLanguageChip(
          language: _lang,
          scopeLabel: 'Nur diese Aufnahme',
          onOpened: widget.onOpened,
          onChanged: (code) {
            widget.onChanged(code);
            setState(() => _lang = code);
          },
        ),
      ),
    );
  }
}

void main() {
  testWidgets('Chip öffnet Popover, Auswahl meldet onChanged + schließt',
      (tester) async {
    final changed = <String>[];
    var opened = 0;
    await tester.pumpWidget(l10nApp(
      _Harness(onChanged: changed.add, onOpened: () => opened++),
    ));
    await tester.pumpAndSettle();

    // Chip zeigt den aktuellen Code, Popover ist zu.
    expect(find.text('DE'), findsOneWidget);
    expect(find.text('NUR DIESE AUFNAHME'), findsNothing);

    // Öffnen → onOpened feuert, Popover zeigt Kopfzeile + Sprachliste.
    await tester.tap(find.text('DE'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.text('NUR DIESE AUFNAHME'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Français'), findsOneWidget);

    // English wählen → onChanged('en'), Popover schließt, Chip zeigt EN.
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(changed, ['en']);
    expect(find.text('NUR DIESE AUFNAHME'), findsNothing);
    expect(find.text('EN'), findsOneWidget);
  });

  testWidgets('Auswahl der bereits aktiven Sprache feuert onChanged NICHT',
      (tester) async {
    final changed = <String>[];
    await tester.pumpWidget(l10nApp(_Harness(onChanged: changed.add)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('DE'));
    await tester.pumpAndSettle();
    // „Deutsch" ist bereits aktiv → Tap schließt nur, meldet aber nichts.
    await tester.tap(find.text('Deutsch'));
    await tester.pumpAndSettle();
    expect(changed, isEmpty);
    expect(find.text('NUR DIESE AUFNAHME'), findsNothing);
  });

  testWidgets('Tap außerhalb schließt das Popover ohne Auswahl', (tester) async {
    final changed = <String>[];
    await tester.pumpWidget(l10nApp(_Harness(onChanged: changed.add)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('DE'));
    await tester.pumpAndSettle();
    expect(find.text('NUR DIESE AUFNAHME'), findsOneWidget);

    // Oben links (weit weg vom zentrierten Chip/Popover) tippen → Barriere
    // schließt es.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('NUR DIESE AUFNAHME'), findsNothing);
    expect(changed, isEmpty);
  });
}
