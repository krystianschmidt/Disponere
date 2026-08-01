## 1. Retry-Zustandsmaschine härten

- [x] 1.1 `JobStatus.retrying` als rein transienten Reservierungszustand ergänzen und alle Status-Switches, Queue-Filter, Foreground-Service-Bedingungen sowie sichtbaren Zwischenzustände vollständig daran anpassen.
- [x] 1.2 `ActiveJobController.retry` vor `getRecording` atomar von `error` nach `retrying` wechseln lassen; überlappende Retries idempotent behandeln und nach jedem `await` Existenz plus Reservierungsstatus erneut prüfen.
- [x] 1.3 Den Controller bei `getRecording`-`Err` selbst nach `error` zurückführen und sicherstellen, dass Cancel, Clear oder Alles-löschen während des offenen Reads den Job dauerhaft entfernt lassen.
- [x] 1.4 Den erfolgreichen Retry nach persistentem Recording-Status verzweigen: `transcribing` genau einmal über STT, unfertiger Rohtranskript-Anker genau einmal über `resume`, `ready` ohne Queue-/Pipeline-Start zurück nach `done`; inkonsistente Zustände sichtbar fehlschlagen lassen.
- [x] 1.5 Im `ProcessingScreen` den Navigations-Guard nach einem Ergebnis-Lesefehler für genau einen weiteren Ladeversuch freigeben und die Retry-UI an den controllerseitigen Zustand binden, ohne lokalen konkurrierenden Retry-Vertrag oder neue ARB-Texte einzuführen.

## 2. Deterministische Regressionstests

- [x] 2.1 Einen blockierbaren `getRecording`-Seam beziehungsweise ein gezieltes Repository-Testdouble mit Call-Countern ergänzen, ohne Produktions-I/O oder Timer als Synchronisationsersatz zu verwenden.
- [x] 2.2 Mit zwei überlappenden Controller-Retries beweisen, dass genau ein Recording-Read, höchstens ein `queued`/`running`-Übergang und genau ein Pipeline-Lauf für die Job-ID entstehen; der zweite Aufruf darf die Reservierung nicht auf `error` zurücksetzen.
- [x] 2.3 Cancel und Clear während des blockierten Retry-Reads testen: Nach Freigabe des Reads dürfen weder Job-Karte noch Pipeline-Start oder Subscription wieder entstehen.
- [x] 2.4 Einen Widgettest für einen einmalig fehlschlagenden Ergebnis-Read eines `ready`-Jobs ergänzen: Retry navigiert danach genau einmal zum unveränderten Resultat; STT, Cleanup, Klassifikation, Zusammenfassung, `completeProcessing` und zusätzliche Task-Writes bleiben bei null.
- [x] 2.5 Bestehende STT-Fehler-/WAV-Retry- und finale Paketfehler-Tests erneut ausführen und gegebenenfalls nur an den neuen transienten Zustand anpassen; dieselbe Recording-ID, WAV- und Rohtranskript-Haltbarkeit müssen unverändert bleiben.
- [x] 2.6 Review-Follow-up: Kategorie- und Unterkategorie-Beschränkungen durch STT- und Resume-Retries weiterreichen und mit einem Regressionstest absichern.

## 3. Verträge, Verifikation und Auslieferung

- [x] 3.1 Dauerhafte Retry-/Queue-Invarianten nach erfolgreicher Implementierung in `CLAUDE.md` und den Nutzerfluss in `docs/App-Durchlaeufe.md` ergänzen; das Testinventar in `docs/Test-Suite.md` um Single-Flight- und `ready`-Lade-Retry aktualisieren und `docs/STATUS.md` nur bei tatsächlicher Auslieferungsänderung fortschreiben.
- [x] 3.2 Explizit prüfen und im Abschluss festhalten: kein DB-/Sync-/Crypto-Formatwechsel, keine Migration, unveränderte Recovery-Kompatibilität, gemeinsamer Code-Rollback, keine neue Klartext-/Log-/Netzwerkgrenze und kein fachlich betroffenes App-/Python-SYNC-Paar.
- [x] 3.3 Gezielte Controller-/Widgettests und anschließend `./scripts/check.sh` vollständig grün ausführen; zusätzlich alle `JobStatus`-Verwendungen, `rg "TODO\("`, Diff und `git status --short` sichten sowie Change und Specs strikt mit OpenSpec validieren.
- [x] 3.4 Begründen und dokumentieren, dass keine Modell-, Audio-, Crypto-, native oder neue Gestenlogik geändert wurde und deshalb kein zusätzliches Real-/Gerätegate entsteht; die bereits offenen Android-12+-Gerätetests des Vorgänger-Changes bleiben davon unberührt.
- [x] 3.5 Bei relevanter App-Änderung `kBuildTag` erhöhen, ein Release-APK mit injiziertem `DISPONERE_BUILD_TIME` bauen und Buildnummer, Host-Testzahl sowie nicht ausführbare Plattformchecks im Abschluss melden.
