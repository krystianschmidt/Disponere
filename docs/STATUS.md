# STATUS — lebender Arbeitsstand

> Der tägliche „wo stehen wir gerade"-Punkt. **Kurz halten (≤ 1 Bildschirm).**
> Am Ende jeder Session fortschreiben (Datum, Stand, nächster Schritt).
> **Vollständiges Änderungsprotokoll** (Builds, Befunde, verworfene Ansätze):
> Phase 0/1 → [phase1/Verlauf_Phase1.md](phase1/Verlauf_Phase1.md),
> Phase 2 → [phase2/Verlauf_Phase2.md](phase2/Verlauf_Phase2.md).

**Letztes Update:** 2026-08-01 · **Phase 1 ✅ abgenommen** · **Phase 2 läuft**
**Build:** `2026-08-01.93` (`2026-08-01 18:06`) · **443 Host-Tests grün** (+4 Crypto Host-skip) · `flutter analyze` sauber · Gold 63/65 · Neutral 29/29
**Neu:** Kritische Datenpfade sind gehärtet: atomarer Pipeline-Abschluss,
anchor-first Queue mit Retry, verbindliche Persistenz-`Result`-UX, eindeutiger
WAV-Besitz und vollständig bereinigte Markdown-Tempdateien. Review-Nachschärfung:
Route-Abbau während Anchor-Write wahrt den Besitz; STT-Fehler behalten Anchor+WAV
für denselben Retry. `.93` serialisiert Job-Retries vor dem Anker-Read und öffnet
`ready`-Ergebnisse nach transientem Lesefehler ohne erneute Pipeline-/Task-Writes.
STT- und Rohtranskript-Retries behalten dabei eine bewusst gewählte Kategorie-
oder Unterkategorie-Beschränkung bei.
**Geräte-Verifikation `.89`–`.93` steht aus** — heute war kein Gerät verbunden.

> 🔐 **Bewusste Abweichungen vom „nur als Chiffrat"-Versprechen** stehen mit
> Risiko, Entscheidung und Fälligkeits-Gate im
> [Sicherheits-Register](konzept/Sicherheits-Register.md) — nicht hier.
> Offen: S-3/S-4/S-5 vor Store; S-1 und S-6 dauerhaft akzeptiert.
> **Geschlossen:** S-0 (Auto-Backup, `.89`) · S-2 (Kategorie-Namen, `.90`).

---

## Wo wir stehen

**Phase 1 (Lokaler MVP)** ist am Gerät abgenommen (Samsung, Android 12+): reden →
transkribieren → bereinigen → sortieren → farbige Timeline, on-device, verschlüsselt,
offline ([Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md)).

**Phase 2 läuft** — das Geräte-Unabhängige ist vorgezogen & steht:

- **Bearbeiten-Modus** (Text/Wort-Markierung pro Kategorie, Kategorie-Korrektur,
  Titel, Summary neu generieren) + **Markdown-Export**.
- **Aufgaben** — auto-erkannt + **manuell im Bearbeiten-Modus** anlegbar
  (zusammenhängender Bereich markieren → ✓; im Fließtext unterstrichen; `sourceText`-
  Anker; Entfernen: im Aufgaben-Modus antippen → ✕). „Zur Notiz"-Link /
  „Notiz gelöscht"-Hinweis.
- **Kategorien + Unterkategorien**, **Journal-Mehrfachauswahl**, app-weites Press-Feedback.
- **Live-Transkript** (Silence-segmentiert, am Gerät abgenommen).
- **Mehrsprachigkeit v1** (6 Sprachen de/en/es/fr/it/pt — eine Settings-Auswahl
  steuert UI + Pipeline; Klassifikation nativ pro Sprache; Deutsch byte-identisch).
- **Temporäre Aufnahmesprache** (Sprach-Chip pro Notiz; Wechsel während Aufnahme →
  verwerfen & neu).
- **E2EE-Fundament AP-0…AP-2** (echte `user_id`, Crypto-Layer geräteverifiziert,
  `EncryptedJournalRepository`-Decorator — isoliert gebaut, **noch nicht live**).
- **Verhaltens-Überblick der ganzen App:** [App-Durchlaeufe.md](App-Durchlaeufe.md).

**Best-Practice-Härtung `.78`** (verhaltensneutral): Bearbeiten-Draft-Logik in eine
reine, host-getestete [EditDraft](../lib/features/journal/edit_draft.dart)-Klasse
extrahiert; Edit-Commit **atomar** (`applyEntryEdit`, eine Transaktion); Lints
verschärft; CI-Workflow (analyze+test bei Push/PR).

**Bugfix-Runde `.80`** (Geräte-Feedback zum Aufgaben-Feature, Regeln in
[App-Durchlaeufe.md § 3/4](App-Durchlaeufe.md)): eine Aufgabe je Textstelle (neue
Auswahl **ersetzt** eine überschnittene); **Entfernen** wieder erreichbar
(Aufgaben-Modus → antippen → ✕ statt System-Menü per Langdruck); Aufgaben-Wörter
für den Pinsel **gesperrt** + Tag-`×` gesperrt, solange eine gespeicherte Aufgabe
daran hängt (keine unterstrichene Aufgabe ohne ihren Tag mehr); leerer
Kategorie-Tag verschwindet **sofort**; Pinsel markiert **zusammenhängend**;
**Raustippen** hebt Markierungen/Auswahl auf.

**Bugfix-Runde `.81`/`.82`** (Geräte-Feedback zu `.80`; `.82` nimmt drei
`.81`-Regressionen zurück): Ergebnis-Schirm unterstreicht Aufgaben;
Aufgaben-Unterstreichung bleibt beim Pinseln sichtbar und läuft durchgehend;
**Text springt nicht mehr** beim Umschalten Textfeld ↔ Pinsel ↔ Aufgaben-Auswahl;
einzelnes Wort antippen bricht das Markieren nicht mehr ab.
**Echte Ursachen in `.82`:** Verarbeitungs-Reihenfolge nach Neustart (Recovery
reiht **älteste zuerst** ein — die FIFO-Queue nahm vorher die neueste);
verschobene Hervorhebung (`RenderEditable` bricht schmaler um als das Widget →
`editableCaretMargin` im Painter, [rich_marks.dart](../lib/core/text/rich_marks.dart));
Aufgaben-Auswahl gibt übermalte Kategorien beim Zurückziehen/Abbrechen zurück;
Tag-`×` meldet **immer**, wenn eine Aufgabe daran hängt.
**Feinschliff `.83`:** Pinsel gibt beim Abwählen die übermalte Kategorie zurück;
Markierung ohne dunkle Nahtstellen und schlanker; Aufgaben-Auswahl per erneutem
Antippen aufhebbar (Modus bleibt); „+ Aufgabe"-Chip pulsiert statt Hinweiszeile;
Tag-Höhe/Hinweiszeile in beiden Modi gleich → keine Layout-Sprünge.
**`.84`:** Aufgaben-Chip ist ein **Verwalten**-Chip (Sheet: Kategorie wählen ODER
„Aufgabe entfernen" → **Lösch-Modus**, bleibt nach dem Löschen an); Titelzeile in
beiden Modi gleich hoch; Text bricht im Pinsel-Modus wie im Textfeld um
(Cursor-Abzug); Textauswahl verrutscht nicht mehr, wenn die Tastatur erst durch
das Markieren aufgeht.
**`.85`:** Textfeld, Pinsel-Ansicht und Aufgaben-Auswahl teilen sich jetzt
denselben `InputDecorator` — die Textfläche ist per Konstruktion identisch
(neuer Layout-Test misst sie in allen drei Zuständen). Bewusst geblieben: beim
Wechsel Ansicht → Bearbeiten rückt der Text in den Feld-Rahmen.
**`.86`:** Markierung flattert nicht mehr beim Überstreichen von Leerzeichen;
eine bestehende Aufgabe wird beim Hinzufügen **nicht überschrieben** — die Auswahl
stoppt davor und erklärt sich (eine Regel für Pinsel und Aufgaben).
**`.87`:** ✕-Sprechblase schließt beim erneuten Antippen (in beiden Aufgaben-Modi)
— das Umschalten war seit `.83` im Code, wurde aber von `onPanDown` zunichte
gemacht; jetzt mit Regressionstests.
**Aufräum-Runde `.88`:** Leichen raus (totes Kontextmenü-Löschen, `changeTaskCat`),
vier Kopien der „eine Farbe pro Wort“-Schleife → eine Stelle, Modus-Wechsel → eine
Stelle, Sperrwörter einmal pro Build statt pro Zeigerbewegung; **drei Randfall-Fehler**
gefunden und behoben (Geister-Kategorie nach Textänderung, Lösch-Modus blieb bei
Pinsel/„+ Kategorie“/Tab-Wechsel hängen).

**Sauberer Schnitt `.89`** (OpenSpec-Change `sauberer-schnitt-phase2`) — der Cut vor
AP-4. **Sicherheitslücke geschlossen:** `android:allowBackup` stand auf dem
Android-Default `true`, Auto-Backup hätte SQLCipher-DB, Schlüsselspeicher **mit dem
DB-Schlüssel** und die Klartext-WAVs gemeinsam in ein Google-Konto gesichert — jetzt
`allowBackup="false"` + beide Regel-Dateien (inkl. `device-transfer`), abgesichert
per CI-Schritt. Diagnose-Logging vom Standard-Build entkoppelt, Verbose-Builds sind
in der App sichtbar. Neu: [Sicherheits-Register](konzept/Sicherheits-Register.md).
**Aufgeräumt:** Build-Tag-Historie aus dem Quelltext (43 KB → 5,2 KB; `.67`–`.72`
und `.79` fehlten im Verlauf **komplett** und wurden vorher nachgetragen), drei
falsche Code-Kommentare, 6 Kopien der Secure-Storage-Konfiguration → eine Stelle,
alle 16 `TODO(phase2)` gesichtet (15× → `phase3`, 1× als **erreichbarer Fehler**
markiert: Komma im Unterkategorie-Namen zerlegt den `group_concat`-Filter).
**Arbeitskonzept:** `.claude/`/`openspec/` versionierbar, `openspec/config.yaml`
gefüllt, Abgrenzung `docs/` ↔ OpenSpec und das „grün"-Gate in `CLAUDE.md`.

**Gate S-2 geschlossen `.90`** (Change `kategorien-verschluesseln`):
`categories.name` + `.subcategories` sind jetzt Chiffrat — der letzte Klartext
neben den verschlüsselten Notizen. Der Befund dahinter drehte die Aufgabe um: die
alte Begründung („kollidiert mit dem Seed-SQL") betraf das **falsche Feld** —
`description` ist Konstante oder leer, trägt also keine Nutzerinformation, und nur
sie wird in SQL verglichen. Also das Richtige verschlüsselt, statt die Kollision zu
umgehen. **Noch nicht live** (wirksam mit AP-4, das auch die Migration aufruft).

**Kritische Datenpfade `.91`/`.92`** (Change `haerte-kritische-datenpfade`): Der frühe
Rohtranskript-Anker bleibt separat; das finale `ready`-Recording plus vollständige
Statements committet jetzt atomar. Statement-/Done-Events erscheinen erst danach,
Persistenzfehler bleiben als retrybare Fehlerjobs sichtbar. Queue-Start wartet den
Anchor-`Ok` ab. Recording → Processing → Active Job übergeben die WAV genau einmal;
Cancel, Zurück, Sprachwechsel, Dispose und Anchor-Fehler räumen auf; ein Route-Abbau
während des Anchor-Writes wartet dessen Ergebnis ab. STT-Fehler behalten denselben
Anchor und dieselbe WAV für Retry; Erfolg oder expliziter Abbruch räumt auf. Result/Detail/
Bootstrap navigieren nur nach erfolgreichen Writes. Markdown-Share nutzt UUID-
Tempdateien im eigenen Unterordner, `finally`-Löschung und engen Startup-Sweep.
Keine Schema-/Format-/Modell-/Prompt-/Sprachänderung; gemeinsamer Code-Rollback.

**Single-Flight-Job-Retry `.93`** (Change `haerte-job-retry-semantik`): Ein
transienter `retrying`-Status reserviert jeden Fehlerjob vor dem persistenten Read;
überlappende Retries erzeugen genau einen Read und höchstens einen Pipeline-Lauf.
Cancel/Clear während des Reads belebt den Job nicht wieder. Der persistente Status
bestimmt den Folgepfad: `transcribing` nutzt dieselbe WAV/ID, Rohtranskript-Anker
laufen über `resume`, `ready` kehrt ohne Pipeline oder zusätzliche Aufgaben nach
`done` zurück. STT- und Resume-Pfade behalten die ursprüngliche Kategorie- und
Unterkategorie-Beschränkung. Kein Schema-/Format-/Modell-/Audio-/Native-Wechsel.

## Nächster Schritt

Phase-2-Kern läuft. **AP-3 Backend geplant + Bundle gebaut** (`self-host/`: Docker,
Postgres+GoTrue+PostgREST+PowerSync, EU, Magic-Link) — [AP3-Backend-Plan.md](phase2/AP3-Backend-Plan.md).

**AP-4 ist nur noch durch die fehlende EU-Infra blockiert** (Nutzer-Aufgabe).
Das zweite Gate ist gefallen: **S-2 ✅ geschlossen** (`.90`) — `categories.name`
und `.subcategories` werden verschlüsselt, `description` bleibt begründet Klartext
(sie ist Konstante oder leer, trägt also keine Nutzerinformation). Die
Bestands-Migration ist gebaut und wartet auf AP-4.

Danach **AP-4** (`connect()` + E2EE-Decorator live + Bestands-Migration
Klartext→Chiffrat), dann AP-5 (Recovery/Unlock-UX), AP-6 (QR-Kopplung).
Reihenfolge & Details: [phase2/Uebergabe_Phase2.md](phase2/Uebergabe_Phase2.md).

## Bekannte offene Punkte

- **Sicherheits-Gates S-3…S-5** offen — Einzelheiten im
  [Sicherheits-Register](konzept/Sicherheits-Register.md), hier nicht wiederholt.
- **Native Klassifikations-Prototypen für eigene/umbenannte Kategorien +
  Unterkategorie-Auto-Zuordnung** (Phase 3) — Backlog in
  [Mehrsprachigkeit_Plan.md § Backlog](phase2/Mehrsprachigkeit_Plan.md).
- **Feinkalibrierung der Klassifikation je Sprache** (int8-Drift, Gold-Set) — Phase 3.
- **AP-4 noch nicht live** (Sync/E2EE-Flip + Migration) — wartet nur noch auf die Infra.
- **Geräte-Test** der Builds `.76`–`.91` steht aus: die Aufgaben-Gesten
  (zusammenhängendes Pinseln, ✕-Sprechblase, Raustippen) sind nur am Gerät
  abschließend zu beurteilen — und `.89` braucht eine **Neuinstallation**, um den
  Backup-Ausschluss (S-0) zu verifizieren. Für `.91` zusätzlich WAV-Lifecycle bei
  Cancel/System-Zurück/Route-Abbau/Anchor-Fehler und Markdown-Share Erfolg/Abbruch
  samt `pending_audio`-/Export-Restkontrolle prüfen.
- Cleanup-Qualität ohne Auto-Test (flutter_gemma läuft nicht im Harness) — via
  `scratchpad/`-Proxies + `adb logcat`.
