import 'package:flutter/foundation.dart' show debugPrint;

/// Ausführliche Diagnose-Logs, die Nutzerinhalt ausgeben können (Roh-Transkript,
/// bereinigter Text, einzelne Segmente). Am Gerät im **Release**-Build beim
/// Testen nützlich, dürfen aber NICHT in Produktion (kein Transkript-Klartext ins
/// logcat). Ein einzelnes Flag gatet sie — bewusst NICHT `kDebugMode`, weil wir
/// am Gerät im Release testen.
///
/// Standard: AUS (sichere Produktions-Haltung — kein Nutzerinhalt ins Log).
/// Zum Testen am Gerät explizit einschalten (unsere Release-Builds tun das):
///   flutter build apk --release --dart-define=DISPONERE_VERBOSE=true
const bool kVerboseLog =
    bool.fromEnvironment('DISPONERE_VERBOSE', defaultValue: false);

/// Diagnose-Log mit potenziellem Nutzerinhalt — nur wenn [kVerboseLog] aktiv.
void vlog(String message) {
  if (kVerboseLog) debugPrint(message);
}

/// Gate für die **Live-Kategorie-Chips** während der Aufnahme („WIRD ERKANNT").
/// Das Live-Transkript (Text) läuft off-main im STT-Worker → ruckelfrei. Der
/// e5-Classifier läuft aber auf dem MAIN-Isolate; Live-Klassifikation addiert
/// Main-Thread-Last. Deshalb standardmäßig AUS — am Gerät einschalten, wenn die
/// Aufnahme dabei flüssig bleibt:
///   flutter build apk --release --dart-define=DISPONERE_LIVE_CATEGORIES=true
/// TODO(phase2): Classifier in ein eigenes Worker-Isolate (wie STT) → dann kann
///   die Live-Kategorie-Cadence feiner werden und dieses Gate ggf. entfallen.
const bool kLivePreviewCategories =
    bool.fromEnvironment('DISPONERE_LIVE_CATEGORIES', defaultValue: false);

/// Gate für die **Auto-Aufgaben-Erkennung**. Deutsch nutzt die instant-Regex;
/// andere Sprachen einen kurzen zusätzlichen Qwen-Call (~5–12 s, Modell warm,
/// WP-2). Default an; für schnellere Verarbeitung abschaltbar:
///   flutter build apk --release --dart-define=DISPONERE_AUTO_TASKS=false
const bool kAutoTasks =
    bool.fromEnvironment('DISPONERE_AUTO_TASKS', defaultValue: true);

/// Build-Tag — menschenlesbares Etikett, WAS dieser Build enthält. Bei jedem
/// Build mit relevanten Änderungen hochzählen. Wird im Log UND auf der Startseite
/// angezeigt (zusammen mit [kBuildTime]).
const String kBuildTag = '2026-07-19.62 (LIVE-VORSCHAU + PARALLELE PROZESSE nach .61-Test: (A) LIVE-BUG bei schnellem Reden behoben: beim Commit (Pause/Cap) leerte _audio.clear() den GANZEN Puffer — verwarf damit auch Audio, das WÄHREND des mehrsekündigen Decodes hereinkam. Bei schnellem Dauerreden ging so pro Zyklus das zwischenzeitlich Gesprochene verloren („schneidet ab / holt nicht mehr nach"). Fix: nur den tatsächlich dekodierten Teil (Snapshot bytes.length) entfernen, den Rest behalten → selbstkorrigierend, kein Verlust mehr. (B) WORKER TEILEN: Live-Vorschau und Pipeline nutzen DENSELBEN Whisper-Worker (Singleton, seriell). Läuft ein Hintergrund-Job, setzt die Vorschau jetzt aus (Puffer auf ~5 s begrenzt) → die laufende Notiz-Verarbeitung wird nicht mehr von der Vorschau ausgebremst. Die AUFNAHME (WAV) läuft immer unbeeinflusst weiter. VERIFIZIERT/DOKUMENTIERT: Jobs sind serialisiert (ActiveJobController: genau EINER läuft, Rest FIFO-Queue, nichts geht verloren); die QUALITÄT der Notiz-Verarbeitung leidet NICHT, wenn man eine neue Notiz startet (jeder finale Transkript-Lauf nutzt die vollständige WAV unabhängig — gleiches Modell/Audio = gleiches Ergebnis). Vorheriger Tag: .61 (siehe unten)';
// Vorher: '2026-07-19.61 (GERÄTE-BEFUNDE .60 nachgezogen: (A) FERTIG-BUTTON-SPAM: schnelles Mehrfach-Tippen auf das gesperrte „Fertig" stapelte viele SnackBars, die lange nachliefen → Guard _waitHintActive: nur EINE Meldung (2 s), weitere Taps ignoriert bis sie schließt. (B) AUFNAHME-ENDE ABGESCHNITTEN bei schnellem, pausenlosem Sprechen + sofortigem Stopp (finale raw_transcript, NICHT Live): AudioRecord.stop() verwirft ungelesene Ringpuffer-Samples → das zuletzt Gesagte ging verloren. Fix: ~300 ms NACHLAUF vor recorder.stop() (der native Read-Loop liest den Puffer leer, Aufnahme läuft dabei weiter), danach robusteres Drainen (stabil über 3×25 ms statt 1×, gedeckelt ~1 s). (C) NOTIZ BLITZTE KURZ IN DER LISTE AUF, bevor sie in die Job-Karte wanderte: die Pipeline speichert den Eintrag mit status=done, bevor PipelineDone die recordingId an den Job meldet → kurzes Fenster ungehidet. Fix: journalEntriesProvider versteckt jetzt auch savedRecordingId (früh gesetzt bei PipelineRecordingSaved). BEKANNTE GRENZE (nicht „behoben"): bei lauter Hintergrundmusik latcht die LIVE-Vorschau teils auf die Musik statt die Stimme — das läuft ohne Voice-Isolation nicht sauber zu priorisieren; die maßgebliche raw_transcript (längerer Whisper-Kontext beim Stopp) ist davon unabhängig und korrekt. Vorheriger Tag: .60 (siehe unten)';
// Vorher: '2026-07-19.60 (VIER ÄNDERUNGEN: (1) BEARBEITEN-MODUS: „Fertig" ist gesperrt (gedimmt), solange Titel oder Zusammenfassung generiert werden — Tap zeigt nur einen kurzen Hinweis (waitForGeneration), committet aber erst nach Abschluss. Verwirft man den Draft (Zurück/System-Back) während einer laufenden Generierung, wird deren Ergebnis über einen Cancel-Token verworfen (der native LLM-Aufruf lässt sich nicht hart abbrechen, sein Ergebnis landet aber nicht mehr im Draft). (2) AUFNAHME-STOP-CUTOFF: beim schnellen Stop wurde das Ende abgeschnitten — _finalizeWav cancelte die PCM-Subscription VOR recorder.stop(), der native onCancel nullte den EventSink und verwarf die zuletzt encodeten Chunks. Fix: erst stop() (schiebt die letzten Samples durch), dann adaptiv drainen (bis _dataBytes über ein 25-ms-Fenster stabil, gedeckelt ~500 ms), dann abbauen. (3) LADEPROZESS ABBRECHBAR: ProcessingScreen-Header hat jetzt „Abbrechen" (neben Minimieren, NICHT auf der Job-Karte) mit Rückfrage; ActiveJobController.cancel() stoppt die Pipeline wirklich (await sub.cancel() → keine weiteren DB-Writes) und löscht den früh persistierten Teil-Eintrag (neues Pipeline-Event PipelineRecordingSaved trägt die recordingId früh nach außen). (4) ANSICHTSMODUS KOPIERBAR: Roh- und Bereinigt-Text im Detail sind jetzt SelectableText (Bereinigt via SelectableText.rich, farbige Kategorie-Spans + Pinsel-Glow bleiben). (5) LIVE-VORSCHAU robuster bei pausenlosem/schnellem Reden + Dauergeräuschen: Vorschau-Puffer wird jetzt periodisch (~5 s statt erst 8 s) festgeschrieben, wenn keine Sprechpause kommt — sonst dekodierte jeder Tick den ganzen langen Puffer neu und die Vorschau wirkte „eingefroren". WICHTIG/verifiziert: die maßgebliche raw_transcript entsteht beim Stopp aus der VOLLSTÄNDIGEN WAV (30-s-Fenster, keine Längengrenze) und ist von Stille/Geräuschen unabhängig — Hintergrundmusik/Dauergeräusche stoppen die Aufnahme NIE (jeder PCM-Chunk wird bedingungslos geschrieben; Stille/Geräusch speisen nur die wegwerfbare Vorschau). Invariante als Kommentar in _consumePcm fixiert. Deutsch byte-identisch, keine Pipeline-/Klassifikations-Logik geändert. Vorheriger Tag: .59)';
// Vorher: '2026-07-18.59 (BUGFIX JOB-SPRACHE: RecordingScreen/TypingScreen fingen die Verarbeitungssprache zwar beim Start ein, gaben sie aber nie an ProcessingScreen/enqueue weiter — ActiveJobController._run() las stattdessen die AKTUELLE App-Sprache live im Moment des Job-Starts. Änderte man die Sprache in den Einstellungen, während eine Aufnahme/Notiz minimiert im Hintergrund lief oder noch in der Queue wartete, transkribierte Whisper mit dem FALSCHEN Sprach-Flag und die Sprach-Guards (Cleanup/Summary/Titel) verwarfen fast die gesamte Ausgabe ("am Ende kommt fast nichts mehr raus", Nutzer-Befund). Fix: ActiveJob trägt jetzt ein festes language-Feld, beim enqueue() aus der beim Aufnahme-/Tipp-Start eingefangenen Sprache gesetzt (TypingScreen dafür zu ConsumerStatefulWidget); _run() nutzt job.language statt live nachzulesen. Ein späterer Sprachwechsel kann einen bereits gestarteten/wartenden Job nicht mehr beeinflussen. Regressionstest in minimize_test.dart (gegen den alten Code rot verifiziert). Vorheriger Tag: .58)';
// Vorher: '2026-07-18.58 (NOTIZ-TITEL QUALITAET nach Geräte-Log .56: Qwen zählte teils den Inhalt AUF ("Feet straight, knees bent, …") und gab bei kurzem/leerem Input die PROMPT-ANWEISUNG selbst zurück ("3 bis 6 Wörter, sachlich, …"), teils mit "Notiz:"-Echo. Fixes: (1) Prompt in allen 6 Sprachen "Fasse das HAUPTTHEMA in EINER kurzen Phrase zusammen — zähle NICHT auf" + abschließender "Antwort:"-Primer (Few-Shot-Completion, gegen das "Notiz:"-Echo); (2) Kürzung füllt bei zu kurzer erster Klausel weitere bis ~7 Wörter auf; (3) neuer Guard: Titel, der wörtlich im Prompt-Text steckt (Instruktions-Echo), wird verworfen → Zeile bleibt leer statt Müll. Diagnose über [GemmaTitle]-Logs. Vorheriger Tag: .56)';
// Vorher: '2026-07-18.56 (NOTIZ-TITEL FIXES 2 nach Geräte-Test .55: (1) „Kein Titel trotz viel Text": der Guard verwarf zu lange 1.5B-Ausgaben KOMPLETT (>60 Zeichen/>10 Wörter) → jetzt wird stattdessen GEKÜRZT (erste Komma-Klausel, sonst erste 9 Wörter), es kommt also fast immer ein Titel. (2) Dopplungen: doppelte Komma-Klauseln + Wort-Wiederholungen werden zusammengefasst, Titel-Input auf die ersten 3 Stichpunkte begrenzt. (3) Titel erscheint jetzt AUCH im Ergebnis-Screen direkt nach der Aufnahme (unter „NEUER EINTRAG", kursiv/gedimmt). Diagnose: [GemmaTitle]-Logs (roh/akzeptiert/verworfen) bei Verbose. Vorheriger Tag: .55)';
// Vorher: '2026-07-18.55 (NOTIZ-TITEL FIXES nach Geräte-Test .54: (1) Titel-Regeneration im Bearbeiten-Modus zeigte bei Fehlschlag eine ROTE „fehlgeschlagen: Titel unbrauchbar"-Meldung — laut Design ist ein Titel-Fehlschlag aber KEIN Error-State; jetzt nur ein leiser neutraler Hinweis (alter Titel bleibt). (2) Titel kam „manchmal" durch, „manchmal Eintrag": der Echo-Guard (Titel MUSS ein Inhaltswort mit der Quelle teilen) lehnte legitime ABSTRAHIERENDE Titel wie „Stressiger Arbeitstag" ab → title=null → Markdown/Anzeige-Fallback „Eintrag". Jetzt lehnt der Guard NUR noch den exakten Few-Shot-Beispieltitel ab (titleExample pro Sprache), abstrahierende Titel kommen durch. Ältere Einträge ohne Titel bleiben „Eintrag" bis zur Neu-Generierung. Vorheriger Tag: .54)';
// Vorher: '2026-07-18.54 (NOTIZ-TITEL: neuer LLM-Pipeline-Schritt erzeugt pro Aufnahme einen kurzen Titel (titlePrompt in allen 6 Sprachen, acceptTitle-Guard: Länge/Sprache/Echo, fail-soft -> ohne Titel bleibt die Zeile einfach weg). Gespeichert als recordings.title + title_confirmed (additiv, Altbestand NULL). Anzeige nach Design "Notiz-Titel Optionen" (1a ohne Pill + 1c/2a): Journal-Karte zweite gedimmte kursive Zeile, Detail-Kopf leise Zeile über dem Datum; unbestätigt kursiv, nach Antippen/Bearbeiten normal (title_confirmed). Detail: Titel antippen = Inline-Edit; im Bearbeiten-Modus zusätzlich ↻ Titel neu generieren (setzt auf Vorschlag zurück, erst "Fertig" speichert). Markdown-Export: # <Titel> statt "# Eintrag" + Titel-Slug im Dateinamen. Deutsch-Prompts unverändert, titlePrompt additiv)';
// Vorher: '2026-07-16.53 (Detail: auch "+ Kategorie" springt jetzt auf den Bereinigt-Tab — die neu hinzugefügte Kategorie wird sofort zum Pinsel, war aus dem Zusammenfassungs-Tab heraus also im falschen Fenster ausgewählt. Enthält BUGFIX Aufgaben-Anlegen: neue Aufgaben wurden mit dem harten Phase-1-Platzhalter userId="local" gespeichert, während die Liste seit AP-0 auf die echte User-ID filtert -> angelegte Aufgaben blieben unsichtbar. Jetzt currentUserIdProvider (+ Regressionstest mit echter ID). Dazu Feinschliff-Korrekturen aus dem .51-Geräte-Test: Tab-/Segment-Markierung wechselt wieder sofort (die Blende ließ die zuletzt gewählte Lasche nachleuchten = wirkte träge/„am falschen Feld"), Markdown-Unterstreichung wächst jetzt WIRKLICH heraus (Matrix-Zerlegung bzw. IntrinsicWidth-Sackgasse behoben), Press-Feedback kann nicht mehr hängenbleiben. Detail: Kategorie-Auswahl an den Bereinigt-Tab gekoppelt (Tag antippen springt hin; Tab verlassen hebt die Auswahl auf). Enthält .47 QUEUE, .48 Mehrfachauswahl, .50/.51 Interaktions-Feinschliff. Deutsch byte-identisch, keine Pipeline-/Klassifikations-Änderung)';

/// Build-ZEITSTEMPEL — der TRUST-ANKER für „welcher Build läuft?". Wird beim
/// Bauen automatisch injiziert:
///   flutter build apk --release --dart-define="DISPONERE_BUILD_TIME=2026-07-06 22:05"
/// Der Wert ist in die Binärdatei EINKOMPILIERT und ändert sich bei JEDEM Build
/// (der Build-Befehl erzeugt ihn frisch aus der aktuellen Uhrzeit). Deshalb kann
/// eine reine UI-/Code-Änderung ihn NICHT fälschen: ohne echten Rebuild bleibt
/// der alte Zeitstempel im installierten APK — zeigt das Gerät einen alten Wert,
/// ist der Build alt. Fallback 'dev' nur im lokalen `flutter run` ohne den Define.
const String kBuildTime =
    String.fromEnvironment('DISPONERE_BUILD_TIME', defaultValue: 'dev');

/// Kurze, vergleichbare Build-Kennung für die Anzeige: Tag-Nummer + Zeitstempel
/// (z.B. „2026-07-06.13 · 2026-07-06 22:05"). Genau dieser String steht auf der
/// Startseite und muss mit der nach dem Build gemeldeten Nummer übereinstimmen.
String get kBuildLabel => '${kBuildTag.split(' (').first} · $kBuildTime';

/// Schreibt Build-Tag + Zeitstempel ins Log — beim App-Start aufrufen (bootstrap).
void logBuildTag() {
  debugPrint('[Disponere] Build: $kBuildTag @ $kBuildTime');
}
