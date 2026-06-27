// Unit-Tests für die deterministische Aufgaben-Erkennung: konservativ —
// lieber eine Aufgabe verpassen als Nicht-Aufgaben in den Tab spülen.

import 'package:disponere/core/text/task_extraction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('extractTaskCandidates – erkennt echte To-dos (wörtlich)', () {
    test('„ich muss (noch/unbedingt)" im Präsens', () {
      expect(
        extractTaskCandidates(['Ich muss diese Woche noch die Stromrechnung zahlen.']),
        ['Ich muss diese Woche noch die Stromrechnung zahlen.'],
      );
      expect(
        extractTaskCandidates(['Ich muss unbedingt den Zahnarzt anrufen.']),
        hasLength(1),
      );
    });

    test('„wir müssen" und „nicht vergessen"', () {
      expect(extractTaskCandidates(['Wir müssen das Auto in die Werkstatt bringen.']), hasLength(1));
      expect(extractTaskCandidates(['Das darf ich auf keinen Fall vergessen, äh, nicht vergessen.']), hasLength(1));
    });

    test('„ich sollte" und „ich will/möchte noch"', () {
      expect(extractTaskCandidates(['Ich sollte endlich die Steuererklärung machen.']), hasLength(1));
      expect(extractTaskCandidates(['Ich will morgen noch die Blumen gießen.']), hasLength(1));
      expect(extractTaskCandidates(['Ich möchte nachher noch einkaufen gehen.']), hasLength(1));
    });

    test('Nebensatz-Verpflichtung „…, dass ich … muss" (muss am Satzende)', () {
      // Geräte-Aufnahme 2026-07-07: „muss" steht im Nebensatz am Ende, getrennt
      // von „ich" → der „ich muss"-Marker greift nicht, dieser schon.
      expect(
        extractTaskCandidates(
            ['Erinnerung für morgen, dass ich Tabletten nehmen muss.']),
        ['Erinnerung für morgen, dass ich Tabletten nehmen muss.'],
      );
      expect(
        extractTaskCandidates(['Ich weiß, dass ich morgen die Miete zahlen muss.']),
        hasLength(1),
      );
    });

    test('aber „dass ich das nicht … muss" (Negation) ist KEINE Aufgabe', () {
      expect(extractTaskCandidates(['Zum Glück, dass ich das nicht machen muss.']), isEmpty);
      expect(extractTaskCandidates(['Schön, dass ich morgen nicht arbeiten muss.']), isEmpty);
    });

    test('anaphorischer Füll-Reminder „Das darf ich nicht vergessen" ist KEINE '
        'Aufgabe (Geräte-Befund 2026-07-08)', () {
      expect(extractTaskCandidates(['Das darf ich nicht vergessen.']), isEmpty);
      expect(extractTaskCandidates(['Das muss ich echt nicht vergessen.']), isEmpty);
      // ... auch in NORMALER Wortstellung mit Pronomen-Objekt (Geräte-Befund
      // 2026-07-08: „Ich darf das nicht vergessen" rutschte noch durch).
      expect(extractTaskCandidates(['Ich darf das nicht vergessen.']), isEmpty);
      expect(extractTaskCandidates(['Ich möchte das echt nicht vergessen.']), isEmpty);
      expect(extractTaskCandidates(['Ich darf sowas nicht vergessen.']), isEmpty);
      // Der konkrete Reminder MIT Objekt bleibt aber eine Aufgabe.
      expect(
        extractTaskCandidates(['Ich darf die Stromrechnung nicht vergessen.']),
        hasLength(1),
      );
    });

    test('Lern-VORSATZ „… zu <tun> lernen" / „lernen, … zu <tun>" ist KEINE '
        'Aufgabe (Geräte-Befund Runde 9+10, 2026-07-08)', () {
      // Beide Geräte-Wortstellungen des wiederkehrenden Satzes.
      expect(
          extractTaskCandidates(['Ich muss dringend Grenzen zu setzen lernen.']),
          isEmpty);
      expect(
          extractTaskCandidates(['Ich muss das echt lernen, da Grenzen zu setzen.']),
          isEmpty);
      expect(extractTaskCandidates(['Ich muss lernen, öfter Nein zu sagen.']), isEmpty);
      // ABER: „lernen" mit konkretem Objekt (ohne „zu <Verb>") bleibt Aufgabe.
      expect(
          extractTaskCandidates(['Ich muss diese Woche noch für die Prüfung lernen.']),
          hasLength(1));
      expect(
          extractTaskCandidates(['Ich muss heute noch die Vokabeln lernen.']),
          hasLength(1));
    });

    test('Inversion „Außerdem/Morgen muss ich …" (Cleanup stellt legitim um)',
        () {
      expect(
        extractTaskCandidates(
            ['Außerdem muss ich die Stromrechnung diese Woche bezahlen.']),
        hasLength(1),
      );
      expect(
        extractTaskCandidates(['Morgen müssen wir das Paket abholen.']),
        hasLength(1),
      );
    });

    test('„ich werde … <Termin/Entschlossenheit>" (Zukunfts-Absicht)', () {
      // Genau der Geräte-Fall 2026-07-06.
      expect(
        extractTaskCandidates(['Ich werde auf jeden Fall morgen zum Arzt gehen.']),
        ['Ich werde auf jeden Fall morgen zum Arzt gehen.'],
      );
      expect(extractTaskCandidates(['Ich werde nächste Woche das Auto anmelden.']), hasLength(1));
      expect(extractTaskCandidates(['Ich werde unbedingt den Termin absagen.']), hasLength(1));
      expect(extractTaskCandidates(['Ich werde am Montag die Unterlagen abgeben.']), hasLength(1));
    });
  });

  group('extractTaskCandidates – lehnt Nicht-Aufgaben ab', () {
    test('Erzähl-Vergangenheit ist keine Aufgabe', () {
      expect(extractTaskCandidates(['Ich musste heute länger arbeiten.']), isEmpty);
      expect(extractTaskCandidates(['Wir mussten lange warten.']), isEmpty);
    });

    test('Redewendung „ich muss sagen/zugeben" ist keine Aufgabe', () {
      expect(extractTaskCandidates(['Ich muss sagen, das war ein schöner Tag.']), isEmpty);
      expect(extractTaskCandidates(['Ich muss zugeben, das hat gutgetan.']), isEmpty);
    });

    test('REGRESSION: „muss ECHT/ehrlich sagen" (Verstärker dazwischen) — keine '
        'Aufgabe (Geräte-Befund 2026-07-07)', () {
      expect(extractTaskCandidates(['Ich muss echt sagen, das Wochenende war richtig schön.']), isEmpty);
      expect(extractTaskCandidates(['Ich muss ehrlich zugeben, das war anstrengend.']), isEmpty);
      expect(extractTaskCandidates(['Ich muss mal sagen, das gefällt mir gut.']), isEmpty);
    });

    test('aber „muss noch … Bescheid sagen" (Inhaltswort) BLEIBT eine Aufgabe', () {
      expect(
        extractTaskCandidates(['Ich muss morgen noch dem Chef Bescheid sagen.']),
        hasLength(1),
      );
    });

    test('REGRESSION: „Das WERDE ICH … nicht vergessen" (Inversion) — keine '
        'Aufgabe (Geräte-Befund 2026-07-07)', () {
      expect(extractTaskCandidates(['Das werde ich so schnell nicht vergessen.']), isEmpty);
      expect(extractTaskCandidates(['Den Tag werde ich nie vergessen.']), isEmpty);
    });

    test('Ziele/Wünsche ohne „noch" sind keine Aufgabe', () {
      expect(extractTaskCandidates(['Ich will mich damit selbstständig machen.']), isEmpty);
      expect(extractTaskCandidates(['Ich möchte ein besserer Mensch werden.']), isEmpty);
    });

    test('normale Aussagen und Fragmente bleiben draußen', () {
      expect(
        extractTaskCandidates([
          'Heute war im Büro viel Stress.',
          'Ich war joggen.',
          'Muss los.', // < 4 Wörter → Fragment
        ]),
        isEmpty,
      );
    });

    test('Duplikate werden nur einmal aufgenommen', () {
      expect(
        extractTaskCandidates([
          'Ich muss noch die Miete überweisen.',
          'Ich muss noch die Miete überweisen.',
        ]),
        hasLength(1),
      );
    });

    test('Negation „muss nicht" ist keine Aufgabe', () {
      expect(extractTaskCandidates(['Ich muss nicht mehr so viel arbeiten.']), isEmpty);
      expect(extractTaskCandidates(['Ich muss heute nicht ins Büro fahren.']), isEmpty);
      expect(extractTaskCandidates(['Wir müssen keine Angst mehr haben.']), isEmpty);
      expect(extractTaskCandidates(['Ich sollte nicht so viel Kaffee trinken.']), isEmpty);
    });

    test('„habe nicht vergessen" (Vergangenheit) ist keine Aufgabe', () {
      expect(extractTaskCandidates(['Ich habe nicht vergessen, die Rechnung zu zahlen.']), isEmpty);
      expect(extractTaskCandidates(['Ich hab das zum Glück nicht vergessen.']), isEmpty);
      expect(extractTaskCandidates(['Wir hatten die Blumen nicht vergessen.']), isEmpty);
    });

    test('Frust-/Frage-Inversion ist keine Aufgabe', () {
      expect(extractTaskCandidates(['Immer muss ich alles alleine machen.']), isEmpty);
      expect(extractTaskCandidates(['Ständig muss ich hinter allem herräumen.']), isEmpty);
      expect(extractTaskCandidates(['Warum muss ich eigentlich immer nachgeben?']), isEmpty);
      expect(extractTaskCandidates(['Vielleicht muss ich das lockerer sehen.']), isEmpty);
    });

    test('„ich werde" ohne Termin/Entschlossenheit ist keine Aufgabe', () {
      // Der Marker „ich werde" ist allein zu breit — ohne Termin-/
      // Entschlossenheits-Signal wird NICHTS zur Aufgabe.
      expect(extractTaskCandidates(['Ich werde langsam echt müde.']), isEmpty);
      expect(extractTaskCandidates(['Ich werde das bestimmt irgendwann schaffen.']), isEmpty);
      expect(extractTaskCandidates(['Ich werde da einfach nicht schlau draus.']), isEmpty);
    });

    test('„ich werde" mit Zukunfts-ZUSTAND/Floskel ist keine Aufgabe', () {
      // Zustand (sein/bleiben/werden) und Abwart-Floskel (sehen/schauen) sind
      // keine To-do-Handlung — trotz Termin-/Entschlossenheits-Wort.
      expect(extractTaskCandidates(['Ich werde morgen bestimmt wieder fit sein.']), isEmpty);
      expect(extractTaskCandidates(['Ich werde auf jeden Fall ruhig bleiben.']), isEmpty);
      expect(extractTaskCandidates(['Ich werde später mal schauen, wie es wird.']), isEmpty);
      expect(extractTaskCandidates(['Ich werde das schon sehen.']), isEmpty);
      expect(extractTaskCandidates(['Ich werde das morgen nie vergessen.']), isEmpty);
    });
  });

  group('extractTaskCandidates – Robustheit', () {
    test('Groß-/Kleinschreibung egal (Segmente aus Klausel-Split starten klein)', () {
      // Genau so kommen Segmente aus dem Klausel-Split an: kleingeschrieben,
      // mitten aus einem Run-on („…, und ich muss unbedingt noch …").
      expect(
        extractTaskCandidates(['ich muss unbedingt noch die Stromrechnung zahlen, die liegt schon seit Tagen hier rum.']),
        hasLength(1),
      );
      expect(extractTaskCandidates(['ICH MUSS NOCH DEN MÜLL RAUSBRINGEN.']), hasLength(1));
    });

    test('Umlaute in Markern und Umgebung funktionieren', () {
      expect(extractTaskCandidates(['Wir müssen nächste Woche die Küche aufräumen.']), hasLength(1));
      expect(extractTaskCandidates(['Ich möchte später noch die Blumen gießen.']), hasLength(1));
    });

    test('Marker in Vergangenheit + Aufgabe im selben Eintrag: nur die Aufgabe', () {
      final r = extractTaskCandidates([
        'Ich musste heute lange arbeiten.',
        'Ich muss morgen noch den Zahnarzt anrufen.',
      ]);
      expect(r, ['Ich muss morgen noch den Zahnarzt anrufen.']);
    });

    test('„noch" in anderer Teilaussage zählt nicht für will/möchte', () {
      // „noch" erst NACH einem Komma/Satzzeichen → gehört nicht zum Marker.
      expect(
        extractTaskCandidates(['Ich will schlafen gehen, aber vorher lese ich noch.']),
        isEmpty,
      );
    });

    test('mehrere Aufgaben in einem Eintrag werden alle erkannt', () {
      final r = extractTaskCandidates([
        'Heute war viel los im Büro.',
        'Ich muss morgen noch die Stromrechnung zahlen.',
        'Ich war kurz einkaufen.',
        'Wir müssen am Samstag das Auto in die Werkstatt bringen.',
      ]);
      expect(r, hasLength(2));
      expect(r[0], contains('Stromrechnung'));
      expect(r[1], contains('Werkstatt'));
    });

    test('leere Liste und leere Segmente crashen nicht', () {
      expect(extractTaskCandidates([]), isEmpty);
      expect(extractTaskCandidates(['', '   ']), isEmpty);
    });
  });
}
