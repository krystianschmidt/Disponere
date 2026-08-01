## Context

Der Audit benennt keine fehlende Fehlerabstraktion, sondern eine inkonsequente
Nutzung der vorhandenen: `JournalRepository` liefert für Writes `Result<void>`,
doch `pipeline.dart`, `result_screen.dart`, `detail_screen.dart` und
`bootstrap_screen.dart` prüfen mehrere Ergebnisse nicht. Weil Repository-
Implementierungen Exceptions in `Err` umwandeln, erreicht ein äußerer
`try/catch` diese Fehler nicht.

Die Pipeline besitzt außerdem zwei unterschiedliche Haltbarkeitsgrenzen. Der
frühe Recording-Anker und das Rohtranskript müssen separat und möglichst früh
persistieren. Statements und der finale `ready`-Stand entstehen dagegen aktuell
über Einzelwrites; Resume löscht alte Statements sogar vor der erneuten
Modellverarbeitung. Ein Fehler kann damit einen Mischzustand erzeugen, den die UI
trotzdem mit `PipelineDone` bestätigt.

Außerhalb der SQLCipher-Grenze existieren zwei erlaubte, aber zu minimierende
Klartext-Lebenszyklen: die durable WAV gemäß Sicherheits-Register S-1 und eine
Markdown-Datei für das System-Share-Sheet. Für beide fehlt heute eine lückenlose
Besitzübergabe beziehungsweise Bereinigung. Es werden keine Netzwerkzugriffe,
Cloud-Dienste oder neuen Abhängigkeiten eingeführt.

## Goals / Non-Goals

**Goals:**

- `Result` an allen sechs betroffenen Auditpfaden als verbindlichen Vertrag
  behandeln und UI-/Job-Erfolg erst nach `Ok` veröffentlichen.
- Den frühen Recovery-Anker separat beibehalten, aber das verarbeitete Paket aus
  Recording und Statements atomar abschließen.
- Fehlerzustände explizit retrybar machen, ohne Rohtranskript oder einen zuvor
  konsistenten Stand zu verlieren.
- Die Besitzkette jeder temporären Klartextdatei definieren und app-eigene Reste
  sowohl im Normal- als auch im Fehler-/Crashpfad bereinigen.
- Bestehende Daten, Statuswerte, Offline-Verhalten und E2EE-Decorator-Grenzen
  rückwärtskompatibel halten.

**Non-Goals:**

- AP-4, Sync/Auth/E2EE-Aktivierung, Connector-Fehler oder RLS testen.
- Datenbankschema, persistente Statuswerte oder Verschlüsselungsformat ändern.
- Apple-Plattformunterstützung, Modell-Supply-Chain oder Store-Härtung entscheiden.
- Modell-, Prompt-, Klassifikations- oder Sprachverhalten ändern.
- Alle Repository-Aufrufer pauschal refactoren; der Change bleibt auf die im
  Proposal genannten Auditpfade begrenzt.

## Decisions

### D1 — Atomarer `completeProcessing`-Vertrag im Domain-Repository

`JournalRepository` erhält einen Use-Case, der das finale `Recording` und die
vollständige Statement-Liste einer Aufnahme als eine Operation persistiert. Die
PowerSync-Implementierung löscht alte Statements dieser Aufnahme, schreibt die
neuen Statements und setzt das Recording auf `ready` in **einer**
`writeTransaction`. In-Memory-Repository und E2EE-Decorator implementieren
denselben Vertrag; der Decorator verschlüsselt das vollständige Paket vor genau
einem Aufruf der inneren Grenze.

Der frühe Anker und das Speichern des Rohtranskripts bleiben separate Writes. Das
ist beabsichtigt: selbst wenn Cleanup oder der atomare Abschluss scheitert, bleibt
das Rohtranskript mit einem nicht-finalen Status recoverbar. Resume löscht alte
Statements nicht mehr vorab; deren Ersatz geschieht erst in der erfolgreichen
Abschlusstransaktion. Auto-Aufgaben bleiben fail-soft **nach** dem Paket-Commit,
weil ihr Fehlschlag den fertigen Tagebucheintrag nicht vernichten darf.

*Alternative:* Jedes `saveStatement` prüfen und danach `saveRecording` prüfen.
Verworfen, weil ein Fehler in der Mitte weiterhin ein partielles Paket erzeugt
und Resume alte und neue Statements mischen kann.

*Alternative:* Anker, Rohtranskript, Statements, Recording und Aufgaben in eine
einzige Transaktion legen. Verworfen, weil der frühe durable Rohtranskript-Anker
gerade vor nachgelagerten Modellfehlern schützen muss und Aufgaben bewusst
fail-soft sind.

### D2 — Durable Pipeline-Ereignisse und explizite Fatalität

Die Pipeline sammelt klassifizierte Statements zunächst im Speicher. Erst wenn
`completeProcessing` `Ok` liefert, emittiert sie die zugehörigen
`PipelineStatementReady`-Ereignisse und anschließend `PipelineDone`. Ein
Persistenzfehler wird als fataler `PipelineError` markiert; der
`ActiveJobController` setzt den Job unabhängig von der fachlichen Pipeline-Stufe
auf `error`. Modellfehler in Cleanup oder Klassifikation bleiben wie bisher
nichtfatal und nutzen ihre deterministischen Fallbacks.

*Alternative:* Fatalität weiterhin allein aus `ProcessingStatus.transcribing`
ableiten. Verworfen, weil ein finaler DB-Fehler in `summarizing` genauso fatal
ist, während ein Klassifikations-Modellfehler weiterhin fail-soft bleiben soll.

*Alternative:* Statement-Events vor der Transaktion als Vorschau senden.
Verworfen, weil dieselben Eventobjekte aktuell als persistierter Jobzustand
interpretiert werden; eine zweite Wahrheit „Vorschau versus durable" wäre
fehleranfällig.

### D3 — `enqueue` wird anchor-first und asynchron

`ActiveJobController.enqueue` liefert künftig asynchron ein `Result<String>`.
Er erzeugt ID und Anker, wartet auf `saveRecording` und fügt den Job erst nach
`Ok` als `queued` ein; erst dann darf `_startNextIfIdle` die Pipeline starten.
Währenddessen bleibt der frische Input im Besitz des `ProcessingScreen`. Bei
`Err` zeigt der Screen einen expliziten Fehler mit Retry. Verlassen Nutzer diesen
Zustand, wird eine noch nicht übergebene WAV gelöscht. Nach `Ok` wechselt der
Besitz zum Active Job; Recovery kann ihn ab dann über die persistierte Recording-
ID finden.

Mehrfaches Tippen wird während des Anchor-Writes gesperrt. Ein Retry darf eine
neue ID verwenden, da ein fehlgeschlagener Write keine persistente Zeile erzeugt
hat. Benachrichtigungsberechtigung und Foreground-Service starten erst in einem
Zustand, der den Anker nicht überholen kann.

Nach einem späteren STT-Fehler ist die Lage anders: Der Anker ist bereits
durable und die WAV ist die einzige wiederherstellbare Quelle. Deshalb bleiben
beide beim Fehler erhalten; `ActiveJobController.retry` verwendet dieselbe ID
und WAV erneut. Erst ein erfolgreich persistiertes Rohtranskript oder ein
expliziter Job-Abbruch löscht die WAV. So bleibt Retry echt, ohne einen zweiten
Eintrag anzulegen oder die Klartext-Ausnahme über den notwendigen Zeitraum
hinaus zu erweitern.

*Alternative:* Fire-and-forget beibehalten und den Pipeline-Start um eine feste
Zeit verzögern. Verworfen, weil Zeit keine Persistenzbestätigung ist und App-Kill
oder `Err` weiterhin unentscheidbar bleiben.

*Alternative:* Sofort eine normale Job-Karte mit `persistingAnchor` anzeigen.
Verworfen, weil die bestehende Karte Dauerhaftigkeit signalisiert; der lokale
Processing-Screen kann den kurzen, noch nicht durablen Zustand ehrlicher zeigen.

### D4 — UI-Aktionen konsumieren `Result` direkt

`_confirm` gibt `Result<void>` zurück. Speichern, Speichern-und-Bearbeiten,
Verwerfen und Detail-Löschen deaktivieren parallele Ausführung, prüfen das
Ergebnis und ändern Jobliste oder Navigation ausschließlich nach `Ok`. Bei `Err`
bleiben Recording, Job und Screen erhalten; die vorhandene lokalisierte
`actionFailed`-Darstellung meldet den Fehler und erlaubt Wiederholung.

Es wird kein neuer Application-Service nur zum Weiterreichen eines einzelnen
Repository-Aufrufs eingeführt. Die Widgetmethoden sind bereits die schreibenden
Use-Cases und können den bestehenden `Result`-Vertrag ohne zweite Abstraktion
korrekt anwenden.

*Alternative:* Repository-Fehler wieder werfen und durch globale `try/catch`
behandeln. Verworfen, weil es den etablierten `Result`-Vertrag bricht und zwei
Fehlerkanäle schafft.

### D5 — Bootstrap entpackt jeden verpflichtenden Schritt

`migrateLocalUserId` und `seedDefaultCategories` werden nacheinander ausgeführt
und jeweils auf `Err` geprüft. Ein Fehler wird in den bestehenden `_ErrorView`
überführt; Modellprüfung, Download und Navigation beginnen nicht. Retry startet
den gesamten idempotenten Ablauf erneut. Die gespeicherte Seed-Sprache und die
atomare User-ID-Migration machen einen Wiederanlauf ohne neue Migration möglich.

*Alternative:* Fehler nur loggen und mit leer/teilweise migriert wirkender App
starten. Verworfen, weil dies Datenverlust simuliert und neue Daten unter einer
abweichenden Identität erzeugen kann.

### D6 — Dediziertes Export-Tempverzeichnis mit `finally` und Startup-Sweeper

Markdown wird unter einem app-eigenen Unterverzeichnis des Temp-Verzeichnisses
mit zufälligem internem Dateinamen geschrieben. Der gewünschte Anzeigename wird
nur über `ShareParams.fileNameOverrides` an das Share-Sheet übergeben (`XFile.name`
wird auf mehreren Plattformen aus dem internen Pfad abgeleitet); dadurch können gleiche oder
pfadartige Anzeigenamen keine Datei überschreiben. Schreiben und Teilen liegen
in `try/finally`; die Datei wird bei Erfolg, Abbruch und Exception best-effort
gelöscht. Ein Bootstrap-Sweeper entfernt nach Prozessabbruch übrig gebliebene
Dateien aus **nur diesem** Verzeichnis. Ziel-Apps können nach einer bewussten
Nutzerfreigabe weiterhin ihre eigene Klartextkopie behalten.

Für Host-Tests werden Tempverzeichnis und Share-Aufruf injizierbar gemacht; der
produktive `markdownShareProvider` bleibt die Feature-Grenze.

*Alternative:* Den vom Nutzer gewünschten Dateinamen direkt im globalen
Temp-Verzeichnis verwenden. Verworfen wegen Kollisionen, Pfadkomponenten und weil
ein gezielter Startup-Sweep fremde Tempdateien nicht sicher unterscheiden könnte.

*Alternative:* Nur `finally` ohne Startup-Sweep. Verworfen, weil `finally` bei
Prozessabbruch nicht läuft.

### D7 — Explizite WAV-Besitzübergabe und idempotenter Teardown

Der Recording-Screen besitzt die WAV ab ihrer Anlage. Alle expliziten
Abbruchpfade warten auf denselben idempotenten Teardown. `dispose()` ist der
synchrone Fallback: Es entkoppelt den Schreib-Callback, schließt das Handle und
stößt die restliche native Bereinigung an; eine noch eigene Datei wird gelöscht.
Nach erfolgreicher Finalisierung übergibt der Screen die Datei genau einmal an
den Processing-Screen und darf sie im anschließenden Route-Replacement nicht
mehr löschen. Der Processing-Screen übergibt sie wiederum erst nach erfolgreichem
Anchor-Write an den Active Job.

Die Zustände „owned“, „transfer in progress“ und „transferred“ werden explizit
geführt; jede Cleanup-Funktion ist mehrfach aufrufbar. So kann ein Lifecycle-
Abbau weder eine bereits übergebene Recovery-WAV löschen noch eine nie
übergebene WAV verwaisen lassen.

*Alternative:* Bei jedem `RecordingScreen.dispose()` die Datei löschen.
Verworfen, weil `pushReplacement` den alten Screen regulär abbaut und damit die
gerade an die Verarbeitung übergebene WAV zerstören würde.

*Alternative:* Nur auf `PopScope` vertrauen. Verworfen, weil Widget-Abbau auch
durch Parent-/Navigator-Lifecycle und Fehler erfolgen kann.

## Risks / Trade-offs

- **[Risiko]** Der atomare Abschluss verschiebt Statement-Events bis nach dem
  Commit und verändert deren Timing. → **Mitigation:** Eventreihenfolge und
  UI-Endzustand in Pipeline-/Minimize-Tests festhalten; keine fachlichen Inhalte
  oder Sprachlogik ändern.
- **[Risiko]** Ein finaler Persistenzfehler lässt einen nicht-finalen Anker mit
  altem Statement-Stand zurück. → **Mitigation:** kein `PipelineDone`, Job als
  Fehler markieren und Recovery/Retry denselben Anker idempotent neu verarbeiten
  lassen; alter konsistenter Statement-Stand wird erst beim erfolgreichen Commit
  ersetzt.
- **[Risiko]** Eine WAV bleibt während eines sichtbaren Anchor-Retry kurzfristig
  länger im Klartext liegen. → **Mitigation:** Screen nicht minimierbar als
  durable Karte behandeln, Datei beim Verlassen löschen und beim nächsten
  Bootstrap weiterhin durch Orphan-Cleanup erfassen.
- **[Risiko]** Ein STT-Fehler verlängert das durable WAV-Fenster bis zum Retry. →
  **Mitigation:** denselben Recovery-Anker wiederverwenden; erfolgreicher STT-
  Rohtranskript-Write oder expliziter Job-Abbruch löschen die Datei, und der
  Bootstrap entfernt nur WAVs ohne noch gültigen Anker.
- **[Risiko]** `dispose()` kann keine Future abwarten. → **Mitigation:** alle
  normalen Navigationen warten den Teardown ab; der Fallback trennt synchron
  Handle/Callback und löscht synchron die noch eigene Datei, bevor native
  Futures best-effort auslaufen.
- **[Risiko]** Startup-Cleanup löscht eine aktive Share-Datei. → **Mitigation:**
  Sweep nur beim Bootstrap vor Nutzerinteraktion und ausschließlich im
  dedizierten Exportverzeichnis ausführen.
- **[Risiko]** E2EE-Decorator und neue Repository-Methode driften auseinander. →
  **Mitigation:** Contract-Tests prüfen, dass Recording und Statements vor dem
  inneren atomaren Aufruf verschlüsselt sind; AP-4 bleibt unverändert dormant.

## Migration Plan

1. Domain-Vertrag und drei Repository-Implementierungen samt atomaren Contract-
   Tests ergänzen.
2. Pipeline auf In-Memory-Sammlung, atomaren Commit und fatalen Persistenzfehler
   umstellen; Resume- und Failure-Injection-Tests zuerst grün machen.
3. Anchor-first-Queue und Besitzübergabe im Processing-/Recording-Screen
   implementieren; Kill-, Retry-, Cancel- und Lifecycle-Tests ergänzen.
4. Result-Screen, Detail-Löschen und Bootstrap auf verpflichtende Result-Prüfung
   umstellen; lokalisierte Widgettests für jeden `Err`-Pfad ergänzen.
5. Markdown-Lifecycle und Startup-Sweeper mit echtem temporärem Dateisystem
   testen; anschließend Android-Gerätetest für Share und Recording durchführen.
6. `./scripts/check.sh`, relevante TODO-Sichtung und Diff-Prüfung ausführen;
   `docs/STATUS.md`/Verlauf und Build-Tag erst bei tatsächlicher Auslieferung
   aktualisieren.

Es gibt keine Datenmigration. Rollback erfolgt als gemeinsamer Code-Rollback;
die Datenbank bleibt lesbar, weil weder Schema noch gespeicherte Formate geändert
werden. Bereits vorhandene Zwischenstände bleiben durch den bisherigen
Recovery-Service kompatibel.

## Open Questions

Keine offene Produktentscheidung innerhalb des Changes. Die Apple-Plattformwahl,
AP-4-Fehlerstrategie und übrigen Auditbefunde sind explizit in separate Changes
ausgelagert.
