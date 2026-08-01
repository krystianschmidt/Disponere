## 1. Atomarer Repository-Vertrag

- [x] 1.1 `JournalRepository.completeProcessing` für ein finales `Recording` plus vollständige Statement-Liste definieren und die Semantik „früher Anker separat, Paket all-or-nothing“ im Interface dokumentieren.
- [x] 1.2 `PowerSyncJournalRepository.completeProcessing` als eine `writeTransaction` implementieren, die alte Statements der Aufnahme ersetzt, alle neuen Statements schreibt und erst dann das Recording auf `ready` setzt.
- [x] 1.3 `InMemoryJournalRepository` um atomaren Paket-Commit, rollbackfähige Failure-Injection und beobachtbare Aufrufzähler für die neuen Fehlerpfade erweitern.
- [x] 1.4 `EncryptedJournalRepository.completeProcessing` so implementieren, dass Recording und Statements vor genau einem inneren Paketaufruf verschlüsselt werden.
- [x] 1.5 Repository-Contract-Tests für PowerSync, In-Memory und E2EE ergänzen: Erfolg, Fehler-Rollback, Ersatz nur der betroffenen Statements und unveränderter vorheriger Stand.

## 2. Durable Pipeline-Ereignisse und Recovery

- [x] 2.1 Die frühe Statement-Löschung im Resume-Pfad entfernen, Statements bis zum Abschluss im Speicher sammeln und das verarbeitete Paket ausschließlich über `completeProcessing` persistieren.
- [x] 2.2 `PipelineStatementReady` erst nach erfolgreichem Paket-Commit emittieren und einen explizit fatalen Persistenzfehler einführen, den `ActiveJobController` unabhängig von der Modellstufe als `JobStatus.error` behandelt.
- [x] 2.3 Auto-Aufgaben weiterhin fail-soft nach dem erfolgreichen Eintrag-Paket speichern und nachweisen, dass ein Task-Fehler weder den fertigen Eintrag zurückrollt noch `PipelineDone` vor den Paket-Commit zieht.
- [x] 2.4 Pipeline-Failure-Injection-Tests ergänzen: Paket-Commit-Fehler ohne Statement-/Done-Events, unveränderter Rohtranskript-Anker, atomarer Resume-Ersatz und unveränderte nichtfatale Cleanup-/Classifier-Fallbacks.
- [x] 2.5 Minimize-/Recovery-Widgettests an das neue Event-Timing anpassen und beweisen, dass ein finaler Persistenzfehler als wiederöffnbare Fehlerkarte statt als fertiger Job erscheint.
- [x] 2.6 Review-Follow-up: Einen fatalen STT-Fehler mit vorhandenem Recovery-Anker samt WAV retrybar halten und durch einen Fehler-dann-Erfolg-Test belegen.

## 3. Anchor-first Queue und WAV-Besitz

- [x] 3.1 `ActiveJobController.enqueue` auf `Future<Result<String>>` umstellen: Anchor-Write abwarten, Job erst bei `Ok` einfügen/starten und Foreground-Service beziehungsweise Berechtigungsfluss den Anker nicht überholen lassen.
- [x] 3.2 Im `ProcessingScreen` einen nicht-durablen Anchor-Pending-/Retry-Zustand implementieren, paralleles Einreihen sperren und Audio erst nach erfolgreichem Anker an den Active Job übergeben.
- [x] 3.3 Im `RecordingScreen` die Zustände owned/transfer/transferred und einen gemeinsamen idempotenten Teardown implementieren; explizite Abbrüche abwarten und im `dispose`-Fallback nur eine noch eigene WAV synchron entkoppeln und löschen.
- [x] 3.4 Queue-Tests ohne Pump-Race schreiben: Pipeline startet nie vor dem Anchor-`Ok`, ein `Err` erzeugt keine Job-Karte, Retry erzeugt genau einen durablen Job und wartende Jobs bleiben recoveryfähig.
- [x] 3.5 Recording-/Processing-Lifecycle-Tests mit injizierbarem temporärem Verzeichnis und Recorder-Seam ergänzen: Cancel, System-Zurück, Sprachwechsel, ungeplanter Dispose, erfolgreiche Doppel-Übergabe-Sperre und Verlassen nach Anchor-Fehler.
- [x] 3.6 Review-Follow-up: Beim Route-Abbau während eines noch laufenden Anchor-Writes die WAV nicht vorzeitig löschen und den Ownership-Übergang mit einem blockierenden Widgettest absichern.

## 4. Verbindliche Result-UX und Bootstrap

- [x] 4.1 Result-Screen-Aktionen gegen Doppeltaps sperren, `_confirm` als `Result<void>` führen und Job-Clear/Navigation bei Speichern, Speichern-und-Bearbeiten und Verwerfen ausschließlich nach `Ok` ausführen.
- [x] 4.2 Detail-Löschen auf `Result` prüfen; bei `Err` im Screen bleiben und die vorhandene lokalisierte `actionFailed`-Fehlerdarstellung verwenden.
- [x] 4.3 Bootstrap-Ergebnisse von `migrateLocalUserId` und `seedDefaultCategories` einzeln entpacken und bei `Err` vor Modellprüfung/Navigation in den vorhandenen Retry-Zustand wechseln.
- [x] 4.4 Falls für Anchor-Retry oder Aktionsstatus neue Texte nötig sind, alle sechs ARB-Dateien schlüsselgleich aktualisieren und `flutter gen-l10n` ausführen; keine Fehlermeldung mit Nutzerinhalt loggen.
- [x] 4.5 Widgettests für jeden `Err`-Pfad ergänzen: Result-Screen bleibt samt Job erhalten, Detail bleibt geöffnet, erfolgreiche Wiederholung navigiert genau einmal und Bootstrap stoppt an Migration beziehungsweise Seed und läuft idempotent erneut.

## 5. Markdown-Klartext-Lifecycle

- [x] 5.1 Den Markdown-Export auf ein dediziertes Temp-Unterverzeichnis und zufällige interne Dateinamen umstellen; Anzeigenamen nur als Share-Metadatum verwenden und die Datei bei Erfolg, Abbruch und Exception in `finally` löschen.
- [x] 5.2 Einen best-effort Startup-Sweeper für ausschließlich das dedizierte Exportverzeichnis implementieren und ihn vor Nutzerinteraktion in den Bootstrap einhängen, ohne dessen Fehlerzustand zu blockieren.
- [x] 5.3 Host-Dateisystemtests mit realem Test-Tempverzeichnis ergänzen: gleicher Anzeigename kollidiert nicht, Pfadkomponenten brechen nicht aus, Share-Erfolg/-Fehler hinterlassen keine Datei und Startup-Cleanup entfernt nur app-eigene Reste.
- [x] 5.4 Bestehende Markdown-Widgettests auf unveränderten exportierten Inhalt und weiterhin propagierte Share-Fehler prüfen.

## 6. Rückwärtskompatibilität, Dokumentation und Abnahme

- [x] 6.1 Mit Recovery-Tests belegen, dass bestehende `transcribing`-, `cleaning`- und `ready`-Zeilen ohne Schema-/Datenmigration weiterlaufen; Rollback als gemeinsamen Code-Rollback ohne Formatänderung dokumentieren.
- [x] 6.2 Prüfen und dokumentieren, dass keine Modell-/Prompt-/Sprachlogik und damit kein App-/Python-SYNC-Paar aus `docs/Test-Suite.md` fachlich geändert wurde; betroffene Testinventare dort trotzdem um die neuen Persistenz-/Dateilifecycle-Tests ergänzen.
- [x] 6.3 Dauerhafte Architektur- und Nutzerflussdoku nach erfolgreicher Implementierung aktualisieren: atomaren Pipeline-Abschluss und Fehlerpfade in `CLAUDE.md`/`docs/App-Durchlaeufe.md`, WAV-/Export-Lifecycle in `docs/konzept/Sicherheits-Register.md` und tatsächlichen Lieferstand in `docs/STATUS.md`/Phase-2-Verlauf jeweils nur in der besitzenden Datei.
- [x] 6.4 `./scripts/check.sh` vollständig grün ausführen und zusätzlich die relevanten Failure-Injection- sowie echten Dateisystemtests gezielt wiederholen; `rg "TODO\("`, Diff und `git status --short` sichten.
- [ ] 6.5 **Android-12+-Gerätetest:** Aufnahme stoppen und verarbeiten, Cancel/System-Zurück/Route-Abbau prüfen, Anchor-Fehler soweit injizierbar simulieren, Markdown-Share abschließen und abbrechen und anschließend per App-Diagnose beziehungsweise `run-as` bestätigen, dass weder unbesessene `pending_audio`-WAVs noch app-eigene Exportdateien verbleiben.
- [x] 6.6 Bei relevanter App-Änderung `kBuildTag` erhöhen, Release-Build mit injiziertem `DISPONERE_BUILD_TIME` erstellen und gemeldete Buildnummer sowie nicht ausführbare Geräte-/Plattformchecks im Abschluss festhalten.
