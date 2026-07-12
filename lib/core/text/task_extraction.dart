// Aufgaben-Erkennung (Phase 2): findet To-do-Sätze in den bereinigten
// Segmenten eines Eintrags — DETERMINISTISCH und bewusst konservativ.
//
// Warum kein LLM: (1) Die Pipeline kostet am Gerät bereits 30–40 s; ein
// weiterer LLM-Schritt käme obendrauf. (2) Der Aufgabentext ist der WÖRTLICHE
// Satz — die KI erfindet nichts (Pipeline-Kontrakt). (3) Pure Dart-Funktion →
// host-testbar ohne Modelle. Eine spätere LLM-Verdichtung („Stromrechnung
// zahlen" statt des ganzen Satzes) kann als eigener, geguardeter Schritt folgen.
//
// Konservativ heißt: lieber eine Aufgabe verpassen als Nicht-Aufgaben in den
// Tab spülen. Nur eindeutige Absichts-Marker im PRÄSENS zählen; Erzähl-
// Vergangenheit („ich musste …") und Redewendungen („ich muss sagen …") nicht.

// TODO(phase3): VESTIGIAL — seit 2026-07-12 nutzen ALLE Sprachen den Hybrid-LLM-
//   Task-Schritt (gemma_cleanup_service.extractTasks). Diese Regex laeuft NICHT mehr
//   (LanguageConfig.autoTasks ueberall false) und bleibt nur als Rollback. Entfernen
//   (diese Datei + autoTasks + task_extraction_test), sobald der Hybrid am Geraet
//   breit bestaetigt ist.

/// Ausnahmen — Sätze, die trotz Marker KEINE Aufgabe sind:
final List<RegExp> _exclusions = [
  // Redewendung: „muss/müssen [Verstärker] sagen/zugeben/gestehen/ehrlich …"
  // („Ich muss echt sagen …", „Ich muss ehrlich zugeben …"). Zwischen „muss" und
  // „sagen" dürfen bis zu 3 EINDEUTIGE Verstärker/Pronomen stehen (echt, mal,
  // ehrlich …) — aber KEIN Inhaltswort, damit ein echtes „muss noch dem Chef
  // Bescheid sagen" NICHT fälschlich ausgeschlossen wird. (Geräte-Befund
  // 2026-07-07: „muss echt sagen" rutschte vorher durch → falsche Aufgabe.)
  RegExp(
      r'\b(?:muss|müssen)\s+'
      r'(?:(?:ich|man|echt|mal|jetzt|wirklich|ganz|einfach|dazu|schon|wohl|leider|ja|halt)\s+){0,3}'
      r'(?:sagen|zugeben|gestehen|ehrlich)\b',
      caseSensitive: false),
  // Negation in derselben Teilaussage (kein Satzzeichen dazwischen):
  // „muss (zum Glück) nicht(s)/kein …" — das Gegenteil einer Aufgabe
  // („Ich muss nicht mehr so viel arbeiten"). Ein Komma beendet die Teilaussage,
  // damit „Ich muss noch X zahlen, nicht vergessen!" Aufgabe bleibt.
  RegExp(r'\b(?:muss|müssen|sollte)\b[^,.!?]*\b(?:nicht|nichts|kein\w*)\b',
      caseSensitive: false),
  // Vergangenheit in derselben Teilaussage: „habe/hatte(n) … nicht vergessen"
  // — bereits erledigt („Ich hab das zum Glück nicht vergessen").
  RegExp(r'\b(?:habe|hab|hatte|hatten|haben)\b[^,.!?]*\bnicht\s+vergessen\b',
      caseSensitive: false),
  // Zukunft/Emotion „werde … nicht vergessen" — in BEIDER Wortstellung, auch
  // invertiert („Das werde ich so schnell nicht vergessen"). Das ist ein Gefühl
  // (etwas bleibt in Erinnerung), keine Aufgabe. (Geräte-Befund 2026-07-07: die
  // Umkehrung „werde ich … nicht vergessen" rutschte vorher durch.)
  RegExp(r'\bwerde\b[^,.!?]*\bnicht\s+vergessen\b', caseSensitive: false),
  // Anaphorischer Füll-Reminder ohne eigenen Inhalt: „Das darf ich nicht
  // vergessen." / „Das muss ich nicht vergessen." — verweist nur auf einen
  // ANDEREN Satz (die eigentliche Aufgabe) und ergibt als eigene Aufgabe keinen
  // Sinn (Geräte-Befund 2026-07-08). „Ich darf die Rechnung nicht vergessen"
  // (beginnt mit Ich + konkretes Objekt) bleibt Aufgabe.
  RegExp(
      r'\b(?:das|dies|es|daran)\s+(?:darf|kann|will|muss|werde|möchte|sollte|soll)\s+ich\b[^,.!?]*\bnicht\s+vergessen\b',
      caseSensitive: false),
  // Derselbe Füll-Reminder in NORMALER Wortstellung: „Ich darf DAS nicht
  // vergessen." Das Objekt ist ein bloßes Pronomen (das/es/dies/sowas) → verweist
  // nur auf einen anderen Satz. „muss … nicht" fängt schon die Zeile oben; hier
  // gehen die restlichen Modalverben (darf/kann/will/möchte). „Ich darf die
  // Rechnung nicht vergessen" (konkretes Objekt) bleibt Aufgabe. (Geräte-Befund
  // 2026-07-08: Ergänzung zur invertierten Variante.)
  RegExp(
      r'\bich\s+(?:darf|kann|will|möchte|muss|sollte|soll)\s+(?:das|es|dies|sowas|so\s+etwas)\b[^,.!?]*\bnicht\s+vergessen\b',
      caseSensitive: false),
  // Frust-/Frage-Inversion: „immer muss ich alles alleine machen", „was muss
  // ich tun" — Beschwerde bzw. Frage, keine Aufgabe (gehört zum
  // Inversions-Marker unten).
  RegExp(
      r'\b(?:immer|ständig|dauernd|schon\s+wieder|jedes\s+mal|vielleicht|'
      r'was|wie|wann|wo|wieso|warum|weshalb)\s+(?:muss|müssen)\s+(?:ich|wir)\b',
      caseSensitive: false),
  // Zukunfts-ZUSTAND statt Handlung: „ich werde … sein/bleiben/werden/haben"
  // („Ich werde morgen wieder fit sein", „Ich werde ruhig bleiben") — das ist
  // keine To-do-Handlung. Fängt die „ich werde"-Fälle ab, BEVOR der
  // Zukunfts-Marker unten greift.
  RegExp(r'\bich\s+werde\b[^,.!?]*\b(?:sein|bleiben|werden|haben)\b',
      caseSensitive: false),
  // Floskel „(mal) sehen/schauen/gucken": „ich werde (mal) sehen", „ich werde
  // schon sehen" — Abwarten/Redewendung, keine konkrete Aufgabe.
  RegExp(r'\bich\s+werde\b[^,.!?]*\b(?:sehen|schauen|gucken)\b',
      caseSensitive: false),
  // Negierte/emotionale „ich werde"-Aussage: „Ich werde das nie vergessen",
  // „Ich werde morgen nicht hingehen" — kein To-do (das Gegenteil bzw. Gefühl),
  // auch wenn ein Termin-Wort im Satz steht.
  RegExp(r'\bich\s+werde\b[^,.!?]*\b(?:nie|niemals|nicht|nichts|kein\w*)\b',
      caseSensitive: false),
  // Negierte Nebensatz-Verpflichtung: „dass ich das nicht machen muss" (das
  // Gegenteil einer Aufgabe). Muss VOR dem gleichnamigen Marker unten stehen.
  RegExp(
      r'\bdass\s+ich\b[^,.!?]*\b(?:nicht|nichts|kein\w*)\b[^,.!?]*\b(?:muss|müssen)\b',
      caseSensitive: false),
  // Lern-VORSATZ einer Verhaltensweise/Fähigkeit: „… zu <tun> lernen" / „lernen,
  // [etwas] zu <tun>" (z.B. „Grenzen zu setzen lernen", „lernen, Nein zu sagen").
  // Das ist ein persönlicher Vorsatz, keine konkrete Erledigung — landete am Gerät
  // wiederkehrend fälschlich als Aufgabe (Befund Runde 9 + 10, 2026-07-08). „Für
  // die Prüfung lernen" / „Vokabeln lernen" (OHNE „zu <Verb>") bleibt Aufgabe.
  RegExp(r'\blernen\b[^.!?]*\bzu\s+\w+en\b', caseSensitive: false),
  RegExp(r'\bzu\s+\w+en\b[^.!?]*\blernen\b', caseSensitive: false),
];

// Eindeutige To-do-Marker (Präsens/Absicht). Wortgrenzen verhindern
// Vergangenheits-Treffer („musste", „wollte", „sollte gestern …" bleibt als
// Konjunktiv-Absicht bewusst drin).
final List<RegExp> _taskMarkers = [
  // „ich muss (noch/unbedingt/…) …" / „wir müssen …" — Präsens.
  RegExp(r'\b(?:ich|wir)\s+(?:muss|müssen)\b', caseSensitive: false),
  // Nebensatz-Verpflichtung: „…, dass ich (morgen) die Tabletten nehmen MUSS."
  // Im Nebensatz steht das „muss" am Ende, getrennt von „ich" — der obige
  // „ich muss"-Marker greift dann NICHT. Genau dieser Fall (Geräte-Aufnahme
  // 2026-07-07: „Erinnerung für morgen, dass ich Tabletten nehmen muss.") ist
  // eine klare Aufgabe. Negation fängt die Exclusion „dass ich … nicht … muss".
  RegExp(r'\bdass\s+ich\b[^,.!?]*\b(?:muss|müssen)\b', caseSensitive: false),
  // Inversion nach Satzanfangs-Adverb: „Außerdem/Morgen muss ich …" — das
  // Cleanup-LLM stellt Aufgabensätze legitim so um (am Proxy beobachtet
  // 2026-07-06). Frust/Frage („immer/was muss ich") fängt die Exclusion oben.
  RegExp(r'\b(?:muss|müssen)\s+(?:ich|wir)\b', caseSensitive: false),
  // „(das darf ich) nicht vergessen" / „nicht vergessen, zu …"
  RegExp(r'\bnicht\s+vergessen\b', caseSensitive: false),
  // „ich sollte (noch) …" — Absicht.
  RegExp(r'\bich\s+sollte\b', caseSensitive: false),
  // „ich will/möchte … NOCH …" (noch in Marker-Nähe, gleiche Teilaussage) —
  // ohne „noch" wäre es oft ein Ziel/Wunsch, keine konkrete Aufgabe
  // („ich will mich selbstständig machen"). Kein \w (matcht keine Umlaute).
  RegExp(r'\bich\s+(?:will|möchte)\b[^,.!?]{0,40}\bnoch\b',
      caseSensitive: false),
  // „ich werde … <Termin/Entschlossenheit> …" (Zukunfts-Absicht) — z.B. „Ich
  // werde auf jeden Fall morgen zum Arzt gehen." Der Marker „ich werde" ist
  // allein zu breit (Zustand/Floskel: „ich werde müde", „ich werde schon
  // sehen") und wird darum an ein eindeutiges Termin- ODER Entschlossenheits-
  // Signal in derselben Teilaussage gekoppelt. Zustands-/Floskel-Verben fangen
  // die Ausschlüsse oben ab. Konkret genug für eine Aufgabe, konservativ genug
  // gegen Fehlalarme (2026-07-06 nach Geräte-Aufnahme).
  RegExp(
      r'\bich\s+werde\b[^,.!?]*\b(?:'
      r'auf\s+jeden\s+fall|unbedingt|definitiv|'
      r'morgen|übermorgen|nachher|später|heute\s+abend|'
      r'diese\s+woche|nächste\s+woche|am\s+wochenende|'
      r'am\s+(?:montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)'
      r')\b',
      caseSensitive: false),
];

/// Liefert die Segmente, die wie eine konkrete Aufgabe klingen — WÖRTLICH,
/// in Reihenfolge, ohne Duplikate. Leere Liste, wenn nichts eindeutig ist.
List<String> extractTaskCandidates(List<String> segments) {
  final out = <String>[];
  final seen = <String>{};
  for (final raw in segments) {
    final s = raw.trim();
    if (s.isEmpty) continue;
    // Zu kurze Fragmente sind keine sinnvolle Aufgabe.
    if (s.split(RegExp(r'\s+')).length < 4) continue;
    if (_exclusions.any((e) => e.hasMatch(s))) continue;
    final isTask = _taskMarkers.any((m) => m.hasMatch(s));
    if (isTask && seen.add(s.toLowerCase())) out.add(s);
  }
  return out;
}
