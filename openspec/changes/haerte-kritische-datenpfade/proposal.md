## Why

Mehrere schreibende Kernpfade behandeln `Result<void>` nicht als verbindlichen
Erfolgsvertrag: Pipeline, Ergebnis-UI und Bootstrap laufen nach einem
zurückgegebenen Persistenzfehler weiter, während der Queue-Anker nur
fire-and-forget gespeichert wird. Gleichzeitig bleiben Markdown-Exporte und in
einem ungeplanten Recording-Screen-Abbau potenziell Audio als Klartextdateien
länger liegen als notwendig; das verletzt die dokumentierten Zusagen zu
Datenhaltbarkeit und minimierten Klartextgrenzen unmittelbar vor AP-4.

## What Changes

- Die Verarbeitung veröffentlicht Statements und `PipelineDone` nur für einen
  erfolgreich und konsistent persistierten Stand; ein fehlgeschlagener finaler
  Write bleibt als retry-/recoveryfähiger Fehler sichtbar.
- Neue Queue-Jobs werden erst nach erfolgreicher Persistenz ihres Recovery-Ankers
  startbar. Scheitert der Anker, entsteht keine scheinbar durable Job-Karte und
  eine zugehörige WAV wird sicher bereinigt oder explizit zur Wiederholung
  angeboten.
- Bestätigen, Speichern-und-Bearbeiten, Verwerfen und Löschen verändern
  Navigation oder Jobzustand nur nach erfolgreichem Repository-Ergebnis; Fehler
  bleiben lokalisiert sichtbar und die Aktion kann wiederholt werden.
- Identitätsmigration und Kategorie-Seeding werden zu verpflichtenden,
  einzeln diagnostizierbaren Bootstrap-Schritten. Ein `Err` führt in den
  vorhandenen retrybaren Einrichtungsfehlerzustand.
- Eine Markdown-Exportdatei erhält einen kollisionsfreien temporären Namen und
  wird nach Rückkehr oder Fehler des Share-Sheets in `finally` gelöscht; alte
  app-eigene Exportreste werden beim Start best-effort bereinigt.
- Der Recording-Screen überträgt den Besitz einer fertigen WAV explizit an die
  Verarbeitung. Bei jedem Abbau ohne diese Übergabe schließt ein idempotenter
  Teardown Recorder und Streams und löscht die unverschlüsselte WAV.
- Failure-Injection-, Widget- und echte Dateisystemtests decken jeden betroffenen
  Fehler- und Lifecyclepfad ab; App- und Python-Testpaare werden gemäß
  `docs/Test-Suite.md` synchronisiert, soweit betroffen.

## Non-Goals

- Keine Aktivierung oder Änderung von AP-4, Sync, Auth, E2EE-Decorator oder
  `SupabaseConnector`; AUD-09 und die Zwei-Nutzer-RLS-Tests benötigen einen
  eigenen Change vor Live-Sync.
- Keine Entscheidung über iOS/macOS-Unterstützung, keine Apple-Berechtigungen und
  keine Plattform-Buildmatrix. Der Auditbefund AUD-05 verlangt eine separate
  Produktentscheidung zwischen Android-first und belastbarer Apple-Unterstützung.
- Keine Härtung von Modell-Downloads, Release-Signing, Container-Pins, Logging,
  Identitäts-Fallback oder Unterkategorie-Aggregation; diese bestätigten
  Auditpunkte bleiben eigenständige Changes.
- Kein Cloud-Upload, keine Telemetrie und keine neue Dependency.

## Capabilities

### New Capabilities

- `persistenzintegritaet`: Verbindliche Erfolgssemantik für nutzerinitiierte
  Schreibaktionen und verpflichtende Bootstrap-Migrationen, einschließlich
  retrybarer Fehler-UX.

### Modified Capabilities

- `pipeline-resilience`: Recovery-Anker, Statement-/Finalpersistenz und
  Abschlussereignis werden so verschärft, dass kein ungeprüfter oder partieller
  Stand als erfolgreich gilt.
- `geraete-datensicherheit`: Temporäre Markdown- und WAV-Klartextdateien erhalten
  einen expliziten Besitz-, Bereinigungs- und Altlasten-Lifecycle.

## Impact

- **Code/API:** `JournalRepository` erhält einen atomaren Abschluss-Use-Case für
  Recording und Statements; PowerSync-, In-Memory- und E2EE-Decorator sowie deren
  Tests werden gemeinsam angepasst. Betroffen sind insbesondere
  `lib/pipeline/pipeline.dart`, `lib/core/di/active_job_provider.dart`,
  `lib/features/capture/result_screen.dart`,
  `lib/features/bootstrap/bootstrap_screen.dart`,
  `lib/features/journal/detail_screen.dart`,
  `lib/core/share/markdown_share.dart` und
  `lib/features/capture/recording_screen.dart`.
- **Privacy/Security:** Nutzerinhalt bleibt on-device. Die absichtlich durable
  WAV-Ausnahme S-1 wird zeitlich enger durchgesetzt; nur eine vom Nutzer gewählte
  Share-Ziel-App darf nach erfolgreicher Übergabe eine eigene Klartextkopie
  behalten. Es entsteht keine neue Klartextgrenze.
- **Persistenz/Recovery:** Keine Schema- oder Datenmigration. Bestehende
  `transcribing`-, `cleaning`- und `ready`-Zeilen bleiben rückwärtskompatibel und
  werden weiterhin vom bestehenden Recovery-Service aufgenommen. Atomare
  Abschlusswrites verhindern neue Mischstände; der frühe Rohtranskript-Anker
  bleibt bewusst separat.
- **Offline/Betrieb:** Sämtliche Änderungen funktionieren ohne Netzwerk. Fehler
  durch volle/gesperrte DB oder Dateisystemprobleme bleiben sichtbar und
  wiederholbar, statt Erfolg zu simulieren.
- **Erfolgskriterien:** Für jeden in AUD-01, AUD-02, AUD-03, AUD-04, AUD-06 und
  AUD-10 betroffenen Write-/Dateipfad existiert ein Test, der Fehler injiziert
  oder den echten Dateilebenszyklus prüft; kein solcher Test beobachtet
  Navigation, Job-Clear oder `PipelineDone` vor bestätigtem Erfolg. Das gemeinsame
  Gate `./scripts/check.sh` ist grün; Recording- und Share-Lifecycle werden
  zusätzlich auf einem Android-12+-Gerät verifiziert.
