// Test-Fixtures: Kategorien, gelabelter Korpus, „eingesprochene" Szenarien.
//
// Hier liegt die *realistische* Test-Wahrheit der Pipeline an einem Ort:
//   - [testCategories]   die 7 Default-Kategorien mit STABILEN IDs (nicht
//                        zufällige UUIDs), damit Tests die Treffer prüfen können.
//   - [goldenCases]      saubere Sätze (wie nach dem Cleanup) + erwartete
//                        Kategorie — das Gold-Set für Modell-Swaps.
//   - [spokenScenarios]  komplette Roh-Transkripte (mit Füllwörtern, wie aus
//                        dem STT) inkl. erwartetem bereinigten Text + Kategorien
//                        — speist die Pipeline-Tests ohne echtes Mikro.
//
// Zum Modell-Wechsel: einen neuen Classifier/Cleanup hinter das Domain-Interface
// hängen und gegen genau diese Fixtures laufen lassen (siehe
// test/classifier/classifier_golden_test.dart).

import 'package:disponere/domain/models/category.dart';

/// Stabile IDs pro Default-Kategorie (Reihenfolge = [defaultCategories]).
/// Lesbar statt UUID, damit Assertions sprechen.
const _categoryIds = <String>[
  'cat-mental', // Gefühle
  'cat-beruf', // Arbeit
  'cat-familie', // Familie
  'cat-beziehungen', // Beziehungen
  'cat-koerper', // Gesundheit
  'cat-finanzen', // Finanzen
  'cat-alltag', // Alltag
];

/// Die 7 Default-Kategorien als [Category]-Objekte mit stabilen IDs.
final List<Category> testCategories = [
  for (var i = 0; i < defaultCategories.length; i++)
    Category(
      id: _categoryIds[i],
      userId: 'test',
      name: defaultCategories[i].name,
      colorValue: defaultCategories[i].color,
      description: defaultCategories[i].description,
      sortOrder: i,
    ),
];

/// ID einer Kategorie über ihren Namen (für Assertions in Tests).
String categoryIdByName(String name) =>
    testCategories.firstWhere((c) => c.name == name).id;

/// Ein gelabelter Satz für das Klassifikator-Gold-Set.
typedef GoldenCase = ({String text, String expectCategory});

/// Saubere Beispielsätze (so wie sie *nach* dem Cleanup aussehen) mit erwarteter
/// Kategorie — das Gold-Set für den Host-Test (KeywordClassifier). Der größere,
/// autoritative Real-Modell-Eval (60 Sätze, echtes e5) liegt in
/// `scratchpad/real_suite.py` (GOLD) — hier bewusst die keyword-freundliche
/// Teilmenge; dort gezielt erweitern.
const List<GoldenCase> goldenCases = [
  (text: 'Heute war im Büro richtig viel Stress, mein Chef hat mich angemacht.', expectCategory: 'Arbeit'),
  (text: 'Ich musste länger arbeiten, weil das Projekt nicht rechtzeitig fertig war.', expectCategory: 'Arbeit'),
  (text: 'Ich habe lange mit meiner Mutter telefoniert.', expectCategory: 'Familie'),
  (text: 'Wir haben als Familie zusammen zu Abend gegessen.', expectCategory: 'Familie'),
  (text: 'Ich hatte Streit mit meiner Frau wegen dem Haushalt.', expectCategory: 'Beziehungen'),
  (text: 'Ich habe mich mit einem guten Freund getroffen.', expectCategory: 'Beziehungen'),
  (text: 'Joggen heute früh war richtig gut.', expectCategory: 'Gesundheit'),
  (text: 'Abends hatte ich starke Kopfschmerzen und habe eine Tablette genommen.', expectCategory: 'Gesundheit'),
  (text: 'Ich war beim Arzt wegen meiner Rückenschmerzen.', expectCategory: 'Gesundheit'),
  (text: 'Ich muss diese Woche noch die Stromrechnung zahlen.', expectCategory: 'Finanzen'),
  (text: 'Ich will mein Netflix-Abo kündigen, das ich nicht mehr nutze.', expectCategory: 'Finanzen'),
  (text: 'Ich fühle mich seit Tagen oft leer und antriebslos.', expectCategory: 'Gefühle'),
  (text: 'Mir geht es gerade emotional nicht so gut.', expectCategory: 'Gefühle'),
  // Aus einem Geräte-Probe-Test: klare Stimmungsaussage OHNE Signalwort — muss
  // als Gefühle erkannt werden (nicht neutral). Fiel bei Marge 0.005
  // knapp durch (Vorsprung zu Neutral 0.0047), obwohl Mentale korrekt Platz 1 war.
  (text: 'Heute fühle ich mich sehr schlecht.', expectCategory: 'Gefühle'),
  (text: 'Ich habe eingekauft und die Wohnung geputzt.', expectCategory: 'Alltag'),
  (text: 'Auf dem Weg zur Arbeit ist mir der Reifen geplatzt.', expectCategory: 'Alltag'),
  // Weitere Abdeckung (klare Signalwörter) für die umbenannten Kategorien.
  (text: 'Ich habe heute im Homeoffice an der Präsentation gearbeitet.', expectCategory: 'Arbeit'),
  (text: 'Abends war ich noch kurz im Fitnessstudio.', expectCategory: 'Gesundheit'),
  // Beziehungen breiter abdecken (Lebensbereich war in echten Tests schwach).
  (text: 'Ich habe mich mit meiner Freundin gestritten.', expectCategory: 'Beziehungen'),
  (text: 'Mein Partner und ich hatten ein langes Gespräch.', expectCategory: 'Beziehungen'),
];

/// Neutrale/inhaltsleere Sätze (Begrüßungen, Floskeln, Füllsätze), die KEINER
/// Kategorie zugeordnet werden dürfen — der Classifier soll sie ablehnen
/// (assign:false). Aus echten Aufnahmen gesammelt.
const List<String> goldenNeutralCases = [
  'Hallo, wie geht es dir?',
  'Mir geht es so weit ganz gut.',
  'Ja, das war es dann auch schon.',
  'Gut.',
  'Alles in Ordnung.',
  'Das ist nur ein kurzer Test.',
  'Ja, genau, so weit so gut.',
  'Ich hatte einen ganz normalen Tag.',
  'Wir verstehen uns gut.',
  'Ich hatte einen guten Start in den Tag.',
  // Tagebuch-Rahmung/Meta-Narration aus einer echten Geräteaufnahme, die
  // fälschlich auf Finanzen/Beziehungen einsortiert wurde — darf KEINER
  // Kategorie zufallen. Held-out: der Neutral-Prototyp nutzt Paraphrasen.
  'Einen wunderschönen guten Abend.',
  'Ich nehme jetzt hier nach Lust und Laune die Memo auf, um einfach festzuhalten, wie ich mich gerade fühle.',
  'Auf jeden Fall dachte ich, ich würde ein bisschen von meinem Tag erzählen.',
  'Ich beginne mal bei dem Teil, an dem ich aufgestanden bin.',
  'Ja, kann ich schon sagen.',
  // Inhaltsarme Erwartungs-/Überleitungssätze aus echten Aufnahmen: dürfen NICHT
  // in den Auffang „Alltag" fallen (Geräte-Beobachtung 2026-07-04 — „Ich bin
  // gespannt" wurde fälschlich Alltag). Auf dem Gerät gegen den echten Classifier
  // gegenprüfen; ggf. Neutral-Prototyp/Marge nachziehen.
  'Ich bin gespannt, was der Tag heute so bringt.',
  'Mal schauen, wie es weitergeht.',
  'Ich weiß noch nicht so richtig, was ich sagen soll.',
];

/// Ein komplett „eingesprochenes" Szenario: das, was die Pipeline am Eingang
/// bekäme (Roh-Transkript mit Füllwörtern), plus die Erwartungen ans Ergebnis.
typedef SpokenScenario = ({
  String label,
  String audioPath, // Schlüssel für die scripted Transcription
  String rawTranscript, // was das STT (gefälscht) liefert
  Set<String> expectCategories, // welche Kategorien der Eintrag berühren soll
});

/// Realistische Mehr-Themen-Aufnahmen (eine Aufnahme = ein Eintrag-Paket).
/// Mit echten Versprechern/Füllwörtern, damit der Cleanup etwas zu tun hat.
const List<SpokenScenario> spokenScenarios = [
  (
    label: 'Arbeitstag + Familie',
    audioPath: 'fixture://arbeitstag_familie.wav',
    rawTranscript:
        'Also ähm heute war im Büro echt voll der Stress, mein Chef hat mich '
        'irgendwie total angemacht wegen dem Projekt. Und ähm danach hab ich '
        'dann noch lange mit meiner Mutter telefoniert, das war schön.',
    expectCategories: {'Arbeit', 'Familie'},
  ),
  (
    label: 'Gesundheit + Finanzen',
    audioPath: 'fixture://gesundheit_finanzen.wav',
    rawTranscript:
        'Ähm ich war heute beim Arzt wegen meinen Rückenschmerzen, halt '
        'nichts Schlimmes. Und ich muss noch unbedingt die Stromrechnung '
        'zahlen diese Woche, das hab ich voll vergessen.',
    expectCategories: {'Gesundheit', 'Finanzen'},
  ),
  (
    label: 'Gefühle (ein Thema)',
    audioPath: 'fixture://mental.wav',
    rawTranscript:
        'Ich fühl mich gerade so, ähm, seit Tagen irgendwie leer und total '
        'antriebslos, weiß auch nicht.',
    expectCategories: {'Gefühle'},
  ),
  (
    label: 'Beziehungen + Gesundheit',
    audioPath: 'fixture://beziehung_gesundheit.wav',
    rawTranscript:
        'Also ähm ich hatte heute total Streit mit meiner Freundin, das war '
        'echt blöd. Und danach bin ich halt joggen gegangen, das hat gutgetan.',
    expectCategories: {'Beziehungen', 'Gesundheit'},
  ),
  (
    label: 'Arbeit + Finanzen',
    audioPath: 'fixture://arbeit_finanzen.wav',
    rawTranscript:
        'Ähm auf der Arbeit war voll viel los mit dem Projekt heute. Und ich '
        'muss echt noch die Miete zahlen, das darf ich halt nicht vergessen.',
    expectCategories: {'Arbeit', 'Finanzen'},
  ),
];

/// Ein LANGER, gesprochener Eintrag (mehrere Minuten Redefluss) — so sehen echte
/// Aufnahmen aus, nicht die kurzen Einzelsätze. Wichtig, weil der echte Cleanup
/// lange Texte in ~450-Zeichen-Chunks zerlegt (Fakt-Treue über Chunk-Grenzen war
/// historisch die Problemstelle). Sieben klar keyword-klassifizierbare Aussagen
/// (Arbeit, Familie, Beziehungen, Gesundheit, Finanzen, Alltag, Gefühle) → deckt
/// den Summary-Cap (max. 5 Bullets) und die Viele-Segmente-Orchestrierung ab.
const longSpokenTranscript =
    'Heute war im Büro echt viel Stress mit dem großen Projekt und dem Chef. '
    'Danach habe ich lange mit meiner Mutter telefoniert, das war richtig schön. '
    'Am Nachmittag hatte ich Streit mit meiner Frau wegen dem Haushalt. '
    'Abends war ich dann noch eine Runde joggen im Park, um abzuschalten. '
    'Ich muss unbedingt noch die Stromrechnung zahlen, das vergesse ich ständig. '
    'Zwischendurch habe ich die Wohnung geputzt und schnell eingekauft. '
    'Insgesamt fühle ich mich seit Tagen ziemlich leer und antriebslos.';

/// Ein Randfall-Szenario für die Pipeline: prüft Orchestrierungs-Invarianten,
/// die die Happy-Szenarien nicht abdecken (neutral-only, Platzhalter/kaputtes
/// STT, Beschränkung). [expectCategories] darf leer sein (nichts eingeordnet).
typedef PipelineEdgeScenario = ({
  String label,
  String rawTranscript,
  Set<String> expectCategories, // leer = kein Statement erwartet
  String? restrictCategory, // Name der Beschränkung oder null
});

/// Realistische Randfälle „ohne Mikro": das, was der Cleanup/Classifier-Kette
/// Ärger macht — inhaltsleere Aufnahmen, STT-Platzhalter, Beschränkung. Speist
/// die Pipeline-Korpus-Tests (test/pipeline/pipeline_corpus_test.dart).
const List<PipelineEdgeScenario> pipelineEdgeScenarios = [
  (
    label: 'Nur Floskeln → keine Kategorie, aber Zusammenfassung da',
    rawTranscript:
        'Hallo, das ist nur ein kurzer Test. Mehr gibt es dazu eigentlich '
        'nicht zu sagen. Ja, das war es dann auch schon.',
    expectCategories: {},
    restrictCategory: null,
  ),
  (
    label: 'STT-Platzhalter/Abbruch mitten drin → klarer Satz zählt trotzdem',
    rawTranscript:
        'Ähm ich war heute äh beim Arzt, das war so halb, und dann äh ja. '
        'Auf der Arbeit war danach voll viel mit dem Projekt zu tun.',
    expectCategories: {'Gesundheit', 'Arbeit'},
    restrictCategory: null,
  ),
  (
    // Drei klar getrennte Themen in EINER Aufnahme → drei farbige Tags, ein
    // Paket. (Die Run-on-TRENNUNG an „und"/„dann" ist Sache des echten Cleanup-
    // Prompts und wird in der Ollama-Suite geprüft, nicht vom Fake-Cleanup.)
    label: 'Drei Themen in einer Aufnahme',
    rawTranscript:
        'Ich hatte total Streit mit meiner Frau wegen dem Haushalt. Danach bin '
        'ich noch joggen gegangen. Abends musste ich unbedingt die '
        'Stromrechnung zahlen.',
    expectCategories: {'Beziehungen', 'Gesundheit', 'Finanzen'},
    restrictCategory: null,
  ),
  (
    label: 'Auf „Finanzen" beschränkt → nur diese Kategorie bleibt',
    rawTranscript:
        'Ich war heute joggen und beim Arzt. Und ich muss noch die '
        'Stromrechnung zahlen diese Woche.',
    expectCategories: {'Finanzen'},
    restrictCategory: 'Finanzen',
  ),
  (
    label: 'Beschränkung ohne echten Treffer → Kategorie wird erzwungen',
    rawTranscript:
        'Heute war ein ruhiger Tag ohne besondere Vorkommnisse.',
    expectCategories: {'Finanzen'},
    restrictCategory: 'Finanzen',
  ),
  (
    label: 'Familie (ein Thema)',
    rawTranscript:
        'Also ich hab heute lange mit meiner Mutter telefoniert und meine '
        'Schwester besucht.',
    expectCategories: {'Familie'},
    restrictCategory: null,
  ),
  (
    label: 'Alltag (ein Thema)',
    rawTranscript:
        'Ich hab die Wohnung geputzt und war noch kurz einkaufen.',
    expectCategories: {'Alltag'},
    restrictCategory: null,
  ),
];
