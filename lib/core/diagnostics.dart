import 'package:flutter/foundation.dart' show debugPrint;

/// Ausführliche Diagnose-Logs, die Nutzerinhalt ausgeben können (Roh-Transkript,
/// bereinigter Text, einzelne Segmente). Am Gerät im **Release**-Build beim
/// Testen nützlich, dürfen aber NICHT in Produktion (kein Transkript-Klartext ins
/// logcat). Ein einzelnes Flag gatet sie — bewusst NICHT `kDebugMode`, weil wir
/// am Gerät im Release testen.
///
/// Standard: an. Für einen Produktions-Build ausschalten:
///   flutter build apk --release --dart-define=DISPONERE_VERBOSE=false
const bool kVerboseLog =
    bool.fromEnvironment('DISPONERE_VERBOSE', defaultValue: true);

/// Diagnose-Log mit potenziellem Nutzerinhalt — nur wenn [kVerboseLog] aktiv.
void vlog(String message) {
  if (kVerboseLog) debugPrint(message);
}

/// Build-Tag — menschenlesbares Etikett, WAS dieser Build enthält. Bei jedem
/// Build mit relevanten Änderungen hochzählen. Wird im Log UND auf der Startseite
/// angezeigt (zusammen mit [kBuildTime]).
const String kBuildTag = '2026-07-08.29 (Lern-Vorsatz „… zu tun lernen" keine Aufgabe (Geräte-Wiederkehrer) · Finanzen-Schwelle 0,009 wirkt: 6/9 Drift weg, 1 harter Rest bleibt Edit-Sache · öhm raus · „Ich darf das nicht vergessen" keine Aufgabe · Aufgabe→Notiz-Link · Zurück→Aufnehmen)';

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
