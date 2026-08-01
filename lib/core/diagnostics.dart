import 'package:flutter/foundation.dart' show debugPrint;

/// Ausführliche Diagnose-Logs, die Nutzerinhalt ausgeben können (Roh-Transkript,
/// bereinigter Text, einzelne Segmente). Am Gerät im **Release**-Build beim
/// Testen nützlich, dürfen aber NICHT in Produktion (kein Transkript-Klartext ins
/// logcat). Ein einzelnes Flag gatet sie — bewusst NICHT `kDebugMode`, weil wir
/// am Gerät im Release testen.
///
/// Standard: AUS (sichere Produktions-Haltung — kein Nutzerinhalt ins Log). Der
/// dokumentierte Standard-Build setzt das Flag **nicht** mehr (seit `.89`); nur
/// für eine gezielte Geräte-Diagnose explizit einschalten:
///   flutter build apk --release --dart-define=DISPONERE_VERBOSE=true
/// Ein so gebautes APK weist auf der Startseite sichtbar darauf hin
/// („Diagnose-Build · Klartext im Log"), damit man es dem Binary ansieht.
///
/// TODO(phase3): Vor dem Store-Release prüfen, dass kein ausgelieferter Build das
///   Flag trägt — `vlog` schreibt Roh-Transkripte und Titel im KLARTEXT ins
///   Android-Log (`adb logcat`), also genau die Inhalte, die sonst nur
///   verschlüsselt auf dem Gerät liegen. Gate **S-4** in
///   `docs/konzept/Sicherheits-Register.md`.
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
/// TODO(phase3): Classifier in ein eigenes Worker-Isolate (wie STT) → dann kann
///   die Live-Kategorie-Cadence feiner werden und dieses Gate ggf. entfallen.
const bool kLivePreviewCategories =
    bool.fromEnvironment('DISPONERE_LIVE_CATEGORIES', defaultValue: false);

/// Gate für die **Auto-Aufgaben-Erkennung**. Der Hybrid gilt für **alle** Sprachen:
/// deterministischer Intent-Marker-Vorfilter je Sprache (`LanguageConfig.taskMarkers`
/// minus `taskExcludeMarkers`) + ein kurzer Qwen-ja/nein-Call je Kandidat
/// (`CleanupService.extractTasks`, ~5–12 s bei warmem Modell). Die frühere
/// deutsche Regex ist seit `.79` entfernt — es gibt keinen Sonderweg mehr.
/// Default an; für schnellere Verarbeitung abschaltbar:
///   flutter build apk --release --dart-define=DISPONERE_AUTO_TASKS=false
const bool kAutoTasks =
    bool.fromEnvironment('DISPONERE_AUTO_TASKS', defaultValue: true);

/// Build-Tag — menschenlesbares Etikett, WAS dieser Build enthält. Bei jedem
/// Build mit relevanten Änderungen hochzählen. Wird im Log UND auf der Startseite
/// angezeigt (zusammen mit [kBuildTime]).
///
/// **Nur der AKTUELLE Tag steht hier.** Die Historie führt
/// `docs/phase2/Verlauf_Phase2.md` (bzw. `Verlauf_Phase1.md`) — seit `.89` nicht
/// mehr als `// Vorher:`-Kette in dieser Datei (34 Zeilen, 38 KB, doppelt
/// geführt). Wer eine alte Fassung braucht, findet sie im git.
const String kBuildTag =
    '2026-07-28.90 (GATE S-2 GESCHLOSSEN: Kategorie-Namen sind jetzt Chiffrat. '
    'categories.name + .subcategories werden an der E2EE-Grenze verschluesselt — ein selbst '
    'benannter Bereich („Therapie", „Scheidung") war bisher der einzige Klartext neben den '
    'verschluesselten Notizen und oft aussagekraeftiger als der Text darunter. '
    'BEFUND: die alte Begruendung („kollidiert mit dem seedDefaultCategories-SQL") betraf das '
    'FALSCHE Feld. Der SQL-Vergleich haengt an `description` — die ist Classifier-Prototyp, '
    'also einkompilierte Konstante oder LEER (die UI hat kein Eingabefeld), traegt also keine '
    'Nutzerinformation; verschluesseln haette nichts geschuetzt. name/subcategories werden in '
    'KEINEM WHERE verglichen. Also: das Richtige verschluesselt, die Kollision ist damit '
    'verschwunden statt umgangen. Zufaelliges Nonce (kein deterministisches Chiffrat — es '
    'vergleicht niemand auf Namen, und Determinismus verriete Gleichheit). Das Seeding '
    'bekommt seinen Katalog uebergeben, damit die Namen die Grenze passieren statt darunter '
    'zu entstehen. Ein Kategorie-Name, der woertlich mit enc:v1: beginnt, faellt auf den '
    'Rohwert zurueck statt zu werfen (frei tippbar!). Die Voraussetzung „description ist nie '
    'Nutzertext" haelt ein TEST wach, kein Kommentar. NOCH NICHT LIVE: wirksam mit AP-4, das '
    'auch migrateCategoriesToCiphertext aufruft. 410 Host-Tests gruen (+10). '
    'Historie: docs/phase2/Verlauf_Phase2.md)';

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
