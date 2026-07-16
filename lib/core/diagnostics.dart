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
const String kBuildTag = '2026-07-16.53 (Detail: auch "+ Kategorie" springt jetzt auf den Bereinigt-Tab — die neu hinzugefügte Kategorie wird sofort zum Pinsel, war aus dem Zusammenfassungs-Tab heraus also im falschen Fenster ausgewählt. Enthält BUGFIX Aufgaben-Anlegen: neue Aufgaben wurden mit dem harten Phase-1-Platzhalter userId="local" gespeichert, während die Liste seit AP-0 auf die echte User-ID filtert -> angelegte Aufgaben blieben unsichtbar. Jetzt currentUserIdProvider (+ Regressionstest mit echter ID). Dazu Feinschliff-Korrekturen aus dem .51-Geräte-Test: Tab-/Segment-Markierung wechselt wieder sofort (die Blende ließ die zuletzt gewählte Lasche nachleuchten = wirkte träge/„am falschen Feld"), Markdown-Unterstreichung wächst jetzt WIRKLICH heraus (Matrix-Zerlegung bzw. IntrinsicWidth-Sackgasse behoben), Press-Feedback kann nicht mehr hängenbleiben. Detail: Kategorie-Auswahl an den Bereinigt-Tab gekoppelt (Tag antippen springt hin; Tab verlassen hebt die Auswahl auf). Enthält .47 QUEUE, .48 Mehrfachauswahl, .50/.51 Interaktions-Feinschliff. Deutsch byte-identisch, keine Pipeline-/Klassifikations-Änderung)';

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
