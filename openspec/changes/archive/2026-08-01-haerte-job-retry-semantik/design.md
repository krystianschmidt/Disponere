## Context

`ActiveJobController.retry` prüft heute `JobStatus.error`, lädt danach asynchron
das persistierte Recording und ersetzt den Job anschließend durch einen neuen
`queued`-Job. Die Prüfung reserviert den Job nicht. Zwei Aufrufe können deshalb
beide vor demselben `await getRecording` zugelassen werden, ein bereits von
Aufruf A gesetztes `running` durch Aufruf B wieder auf `queued` setzen und zwei
`_run`-Abläufe unter derselben Job-ID starten. Das verletzt sowohl das
Single-Slot-Modell der Queue als auch die Annahme, dass `_sub` genau die eine
laufende Pipeline bezeichnet.

Daneben setzt `ProcessingScreen._goToResult` einen fertigen Job auf `error`, wenn
das Laden seines `ready`-Recordings fehlschlägt. Der generische Retry wertet
derzeit nur `transcribing` gesondert aus und schickt jeden anderen Status durch
`JournalPipeline.resume`. Ein transienter Lesefehler kann dadurch einen bereits
atomar fertigen Eintrag erneut bereinigen, klassifizieren und zusammenfassen,
Statements ersetzen und fail-soft gespeicherte Auto-Aufgaben duplizieren.

Betroffen sind nur transiente Jobzustände und ihre UI-Orchestrierung. Der
persistente Recording-Vertrag, `JournalRepository`, Pipeline-Inhalte und der
WAV-Lifecycle bleiben unverändert. Die Abhängigkeitsrichtung bleibt
Feature/Controller → `JournalRepository`-Interface; es entsteht keine direkte
Kopplung an `lib/data/`.

## Goals / Non-Goals

**Goals:**

- Pro Job-ID höchstens einen angenommenen Retry und höchstens einen aktiven
  Pipeline-Lauf garantieren, auch bei parallelen Controller-Aufrufen.
- Den persistenten Recording-Status als Quelle für die Retry-Art verwenden:
  `transcribing` → STT mit vorhandener WAV, unfertiger Rohtranskriptstatus →
  Stufen 2–4, `ready` → Ergebnis erneut laden, ohne Pipeline.
- Einen während des Retry-Reads gelöschten oder abgebrochenen Job niemals wieder
  in die Queue einsetzen.
- Den Navigations-Guard des Processing-Screens nach einem transienten
  Ergebnis-Lesefehler so zurücksetzen, dass genau ein erfolgreicher Lade-Retry
  wieder zum Result-Screen navigiert.
- Deterministische Tests ohne Pump-Races oder echte Modelle bereitstellen.

**Non-Goals:**

- Kein persistenter `retrying`-Status, keine DB-/Sync-/Crypto-Migration.
- Keine neue allgemeine Scheduler-Abstraktion und kein paralleler
  Pipeline-Betrieb.
- Keine Änderung an STT, Cleanup, Klassifikation, Zusammenfassung,
  Aufgaben-Erkennung, Prompts oder Sprachen.
- Keine neuen Texte oder ARB-Schlüssel; der bestehende Lade-/Fehlerzustand wird
  weiterverwendet.

## Decisions

### D1 — Ein transienter `JobStatus.retrying` reserviert den Job vor I/O

`JobStatus` erhält einen rein speicherinternen Zustand `retrying`. Der erste
gültige Retry wechselt den Job synchron von `error` nach `retrying`, bevor
`getRecording` beginnt. `_startNextIfIdle` und der Foreground-Service behandeln
`retrying` nicht als Pipeline-Arbeit. Weitere Retry-Aufrufe für denselben Job
sind idempotente No-ops: Sie starten keinen Read und geben insbesondere keinen
Fehler zurück, der die erste Reservierung wieder auf `error` setzen könnte.

Nach jedem `await` prüft der Controller erneut, ob derselbe Job noch existiert
und weiterhin `retrying` ist. Hat Cancel, Clear oder ein anderer Lebenszyklus ihn
entfernt, endet der Retry ohne Wiederbelebung. Scheitert der Read, stellt der
Controller selbst den sichtbaren Fehlerzustand wieder her; die UI ist nicht die
zweite Wahrheit über den Jobstatus.

**Verworfene Alternative:** Nur einen lokalen `_retryBusy`-Boolean im
`ProcessingScreen` setzen. Das schützt weder wiedereröffnete Screens noch direkte
Controller-Aufrufe und lässt die Queue-Invariante von einer konkreten Route
abhängen.

**Verworfene Alternative:** Den Job vor dem Read direkt auf `queued` setzen.
Ein unabhängiges `_startNextIfIdle` könnte ihn dann starten, bevor
`recoverFrom` und die Retry-Art bestimmt sind.

### D2 — Der persistente Recording-Status bestimmt den Folgepfad

Nach erfolgreichem Read verzweigt der Controller explizit:

- `transcribing`: neuer `queued`-Job mit `recoverFrom`; `_run` nutzt
  `JournalPipeline.run` mit derselben Recording-ID, `createdAt`, WAV und den
  ursprünglichen Kategorie-/Unterkategorie-Beschränkungen.
- `cleaning`, `classifying` oder ein gleichwertiger unfertiger Zustand mit
  durablem Rohtranskript: neuer `queued`-Job mit `recoverFrom`;
  `_run` nutzt `JournalPipeline.resume` mit denselben ursprünglichen
  Kategorie-/Unterkategorie-Beschränkungen.
- `ready`: der bestehende Job kehrt mit derselben `recordingId`, denselben bereits
  geladenen Statements/Kategorien und gelöschtem Fehler nach `done` zurück. Es
  wird kein `queued` erzeugt und `_startNextIfIdle` nicht aufgerufen.
- Nicht zulässige/inkonsistente Zustände werden wieder als sichtbarer Fehler
  belassen, nicht heuristisch neu verarbeitet.

Der `ready`-Zweig löst über den bestehenden Provider-Listener erneut
`_goToResult` aus. Der Screen setzt dafür `_navigatedToResult` bereits beim
Lesefehler zurück. Der nächste `done`-Übergang darf somit genau einen neuen
Ladeversuch starten.

**Verworfene Alternative:** Eine neue persistente Fehlerursache oder ein neues
DB-Feld speichern. Der maßgebliche Zustand ist mit `recordings.status` bereits
durabel vorhanden; eine Migration würde keinen zusätzlichen Schutz liefern.

**Verworfene Alternative:** Jeden Fehlerjob durch `JournalPipeline.resume`
schicken. Das ist genau der fehlerhafte Ist-Zustand und mutiert bei `ready` einen
bereits abgeschlossenen Eintrag.

### D3 — Controller-Invarianten werden direkt und im Widgetfluss getestet

Ein blockierendes Repository hält den ersten `getRecording`-Read offen. Zwei
nahezu gleichzeitige `retry`-Aufrufe müssen währenddessen genau einen Read
verursachen; nach Freigabe dürfen genau ein `_run` und höchstens eine aktive
Subscription entstehen. Ein zusätzlicher Cancel-während-Read-Test beweist, dass
der reservierte Job nicht wiederaufersteht.

Für den `ready`-Pfad erzeugt ein Failure-Injection-Test einen `done`-Job, lässt
den ersten Ergebnis-Read scheitern und den Retry gelingen. Assertions prüfen
unverändertes Recording/Statements/Aufgaben sowie null Aufrufe von
`completeProcessing` und der Pipeline-Dienste. Die Navigation erfolgt genau
einmal.

**Verworfene Alternative:** Nur die Retry-Schaltfläche im Widgettest doppelt
antippen. Ohne blockierten Read hängt der Test am Scheduler-Timing und beweist
nicht, dass der Controller selbst single-flight ist.

### D4 — Keine neue Klartext-, Log- oder Netzwerkgrenze

Der Change liest ausschließlich bereits lokal persistierte, über das
`JournalRepository` bereitgestellte Daten. Er schreibt keine neuen Dateien,
loggt keine Nutzerinhalte und führt keine Netzwerkzugriffe ein. Die vorhandene
WAV bleibt nur im bestehenden `transcribing`-Retry relevant; `ready` wird gerade
nicht erneut an Modelle oder Dateipfade übergeben.

**Verworfene Alternative:** Keine; jede externe Retry-Koordination oder
Telemetrie wäre für eine lokale Single-Isolate-Zustandsmaschine unnötig und
würde die Produktgrenzen verletzen.

## Risks / Trade-offs

- **[Risiko]** Ein neuer transienter Enum-Wert wird in einer bestehenden
  `switch`-Expression vergessen. → **Mitigation:** Alle `JobStatus`-Switches und
  Filter per `rg` prüfen; Analyze erzwingt Vollständigkeit bei exhaustiven
  Switches, Widgettests prüfen die sichtbare Zwischenphase.
- **[Risiko]** Ein zweiter Retry-Aufruf setzt durch ein `Err` die erste
  Reservierung zurück. → **Mitigation:** Bereits `retrying`/`queued`/`running`
  bedeutet idempotent „Retry ist angenommen“; nur der reservierende Aufruf darf
  den Zustand nach seinem Read verändern.
- **[Risiko]** Cancel während `getRecording` lässt den Job nachträglich wieder
  erscheinen. → **Mitigation:** Existenz- und Statusprüfung nach jedem Await;
  eigener blockierender Regressionstest.
- **[Risiko]** Der zurückgesetzte Navigations-Guard erzeugt zwei Result-Routen. →
  **Mitigation:** Guard nur beim konkreten Ladefehler zurücksetzen und Navigation
  auf den nächsten `done`-Übergang begrenzen; Widgettest zählt Routen/Reads.
- **[Trade-off]** `retrying` ist nicht crash-durabel. → Das ist beabsichtigt:
  Der persistente Recording-Status bleibt die Recovery-Quelle; nach Prozessende
  rekonstruiert der bestehende Recovery-Service den korrekten Job.

## Migration Plan

1. Transienten Jobstatus und controllerseitige Single-Flight-Transition
   implementieren.
2. Statusverzweigung und Ergebnis-Lade-Retry ergänzen.
3. Controller-/Widgettests für Doppeltap, Cancel-Race und `ready`-Lesefehler
   hinzufügen, anschließend vollständiges Host-Gate ausführen.
4. Kein Datenmigrations- oder gestaffeltes Rollout-Gate. Rückwärtskompatibilität
   entsteht durch unveränderte Recording-Statuswerte und Repository-Verträge.
5. Rollback ist ein gemeinsamer Code-Rollback dieses Changes; Daten müssen nicht
   zurückgeschrieben werden.

## Open Questions

Keine. Der persistente Statusvertrag und die gewünschte Single-Slot-Semantik
legen die Verzweigung eindeutig fest.

## Implementation Verification Notes

- Der Change verändert weder DB-, Sync- noch Crypto-Formate und benötigt keine
  Migration. Bestehende persistente Recording-Statuswerte bleiben unverändert;
  Recovery und Rollback erfolgen gemeinsam mit dem Controller-/UI-Code.
- Es entsteht keine neue Klartext-, Log- oder Netzwerkgrenze. Der Status
  `retrying` lebt ausschließlich im Speicher des Controllers.
- Modell-, Audio-, native und Gestenlogik bleiben unverändert. Deshalb entsteht
  kein zusätzliches Real-/Gerätegate; die bereits offenen Android-12+-Tests des
  Vorgänger-Changes bleiben unabhängig davon offen.
- Kein App-/Python-SYNC-Paar ist fachlich betroffen, weil ausschließlich die
  Flutter-Orchestrierung und ihre In-Memory-Testdoubles geändert werden.
