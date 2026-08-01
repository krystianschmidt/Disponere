# Phase 2 — Arbeitsprotokoll

> Ausgelagert aus [../STATUS.md](../STATUS.md), damit der lebende Stand kurz bleibt
> (STATUS-Regel: "≤ 1 Bildschirm"). Hier das **vollständige Änderungsprotokoll Phase 2**
> (alle Builds ab `.35`, AP-0…AP-2, Feature-Details, Geräte-Befunde). Analog
> [../phase1/Verlauf_Phase1.md](../phase1/Verlauf_Phase1.md) für Phase 0/1.
>
> **Seit `.89` ist diese Datei die alleinige Build-Historie** — `lib/core/diagnostics.dart`
> führt nur noch den aktuellen `kBuildTag`. Jeder neue Build bekommt hier einen Eintrag.

---

**Single-Flight-Job-Retry `.93` (2026-08-01, OpenSpec-Change
`haerte-job-retry-semantik` · 443 Tests grün +4 Crypto Host-skip):** Retry ist pro
Job-ID vor dem persistenten Read controllerseitig reserviert und richtet sich nach
dem durablen Recording-Status; kein Schema-, Format-, Modell- oder Audiowechsel.

- Überlappende Retry-Aufrufe führen genau einen `getRecording`-Read und höchstens
  einen `queued`-/`running`-Übergang aus. Cancel oder Clear während des Reads lässt
  den Job entfernt.
- `transcribing` wiederholt STT mit derselben ID, `createdAt` und WAV; ein
  unfertiger Rohtranskript-Anker läuft genau einmal über `resume`.
- Ein bereits `ready` gespeichertes Ergebnis kehrt nach einem transienten
  Ladefehler ohne Pipeline-, Paket- oder Task-Write nach `done` zurück; der
  Processing-Screen öffnet es danach genau einmal erneut.
- Gezielte Retry-/WAV-/Paket-Suite: 19/19 grün. Vollständiges Windows-Gate:
  `pub get`, `gen-l10n`, `flutter analyze` und 443 Host-Tests (+4 Skips) grün.
  `check.sh` konnte wegen der defekten lokalen WSL-/`bash`-Installation nicht
  starten; seine Schritte wurden vollständig unter PowerShell ausgeführt.
- Release-APK: `build/app/outputs/flutter-apk/app-release.apk` (281.754.721 Bytes /
  Flutter: 268,7 MB), injizierter Build-Zeitstempel `2026-08-01 18:06`.
  Kein zusätzliches Gerätegate; die bereits offenen Android-12+-Tests `.89`–`.93`
  bleiben mangels verbundenem Gerät offen.

**Review-Nachschärfung kritischer Datenpfade `.92` (2026-08-01, OpenSpec-Change
`haerte-kritische-datenpfade` · 439 Tests grün +4 Crypto Host-skip):** Zwei Befunde
aus der Abschlussprüfung geschlossen; weiterhin kein Schema- oder Formatwechsel.

- **Route-Abbau während Anchor-Write:** `ProcessingScreen.dispose` löscht eine WAV nicht mehr,
  solange der durable Anchor noch geschrieben wird. Nach dem Ergebnis übernimmt entweder der
  gestartete Job die Datei oder der Fehlerpfad räumt sie auf. Damit kann kein erfolgreich
  eingereihter Job mehr mit einer zwischenzeitlich gelöschten WAV starten.
- **STT-Retry ist echt ausführbar:** Ein Transkriptionsfehler behält den bestehenden
  `transcribing`-Anchor und seine WAV. Retry verwendet dieselbe Recording-ID und dieselbe Datei;
  erst erfolgreicher Rohtranskript-Write oder expliziter Job-Abbruch löscht die WAV. Drei neue
  Regressionstests decken Route-Abbau, erfolgreichen Retry und Abbruch-Cleanup ab.
- **Verifikation:** `flutter analyze` ohne Befund; 439 Host-Tests bestanden (+4 Crypto
  Host-skip), darunter 55 gezielte Datenpfadtests. Der plattformunabhängige Shell-Wrapper konnte
  wegen einer defekten lokalen WSL-/`bash`-Installation nicht starten; seine Schritte `pub get`,
  `gen-l10n`, Analyze und Tests wurden unter PowerShell vollständig und erfolgreich ausgeführt.
  OpenSpec-Change und alle Haupt-Specs bestehen die strikte Validierung. Release-APK:
  `build/app/outputs/flutter-apk/app-release.apk` (281.754.721 Bytes / Flutter: 268,7 MB),
  injizierter Build-Zeitstempel `2026-08-01 16:48`. Android-12+-Lifecycle-/Share-Test bleibt
  offen, weil kein ADB-Gerät verbunden war.

**Kritische Datenpfade gehärtet `.91` (2026-08-01, OpenSpec-Change
`haerte-kritische-datenpfade` · 436 Tests grün +4 Crypto Host-skip):** Auditbefunde
AUD-01/02/03/04/06/10 geschlossen; kein Schema- oder Formatwechsel.

- **Zwei Haltbarkeitsgrenzen statt Mischzustand:** Der frühe Recording-/Rohtranskript-Anker bleibt
  separat und recoveryfähig. Das finale `Recording(status='ready')` plus vollständige Statements
  geht neu über `JournalRepository.completeProcessing` als **eine** PowerSync-Transaktion. In-Memory
  simuliert staged Rollback; der E2EE-Decorator verschlüsselt das ganze Paket vor genau einem
  inneren Aufruf. Alte Statements werden beim Resume erst im erfolgreichen Commit ersetzt.
- **Durable Events:** `PipelineStatementReady` und `PipelineDone` kommen ausschließlich nach dem
  Paket-`Ok`. Ein DB-Fehler ist unabhängig von der Modellstufe fatal und erzeugt eine retrybare
  Fehlerkarte; Cleanup-/Classifier-Fallbacks und Auto-Aufgaben nach dem Commit bleiben fail-soft.
- **Anchor-first Queue:** `enqueue` ist `Future<Result<String>>`; vor Anchor-`Ok` existieren weder
  Jobkarte noch Pipeline-/Foreground-Start. Der Processing-Screen zeigt Pending/Retry, sperrt
  paralleles Einreihen und übergibt Audio erst nach dem persistenten Anker.
- **Genau ein WAV-Besitzer:** `RecordingScreen` → `ProcessingScreen` → Active Job. Gemeinsamer
  idempotenter Teardown deckt Cancel, System-Zurück, Sprachwechsel und ungeplanten Dispose ab;
  Stop-Doppeltap übergibt nur einmal, Verlassen nach Anchor-Fehler löscht die WAV. Recorder und
  Tempverzeichnis sind host-testbar. Ein hängender EventChannel-Cancel ist auf 1 s begrenzt und
  darf die bereits priorisierte Klartextlöschung nicht blockieren.
- **`Result` ist verbindlich:** Result-Speichern/-Bearbeiten/-Verwerfen, Detail-Löschen sowie
  Bootstrap-Migration/Seed ändern Navigation, Job oder Modellstart nur nach `Ok`; `Err` bleibt
  sichtbar und wiederholbar. Doppeltaps sind gesperrt, Seed-Retry bleibt idempotent.
- **Markdown-Klartext minimiert:** eigener Temp-Unterordner, UUID-Pfad und sichtbarer Dateiname nur
  via `ShareParams.fileNameOverrides`; `finally` löscht bei Erfolg/Abbruch/Exception. Ein enger
  Bootstrap-Sweep entfernt nur app-eigene Reste, Share-Fehler bleiben im Detail sichtbar.
- **Rückwärtskompatibel:** vorhandene `transcribing`-, `cleaning`- und `ready`-Zeilen laufen über
  die bestehenden Recovery-Pfade ohne Migration weiter. Rollback = gemeinsamer Code-Rollback;
  DB-Schema, Statuswerte und Chiffratformat bleiben unverändert. Keine Modell-, Prompt-,
  Klassifikations- oder Sprachlogik und kein App/Python-SYNC-Paar geändert.
- **Verifikation:** `scripts/check.sh` (Git-Bash) vollständig grün: `pub get`, `gen-l10n`, Analyze
  ohne Befund, 436 Host-Tests bestanden (+4 Crypto Host-skip). Release-APK gebaut:
  `build/app/outputs/flutter-apk/app-release.apk` (268,7 MB), injizierter Build-Zeitstempel
  `2026-08-01 14:12`. Android-12+-Lifecycle-/Share-Test offen, weil kein ADB-Gerät verbunden war.

**Gate S-2 geschlossen `.90` (2026-07-28, OpenSpec-Change `kategorien-verschluesseln` · 410 Tests grün):**
Kategorie-Namen sind jetzt Chiffrat — der letzte Klartext neben den verschlüsselten Notizen.

- **Der Befund, der die Aufgabe umgedreht hat.** Doku und Code begründeten den Klartext mit
  „kollidiert mit dem `seedDefaultCategories`-SQL". Das stimmte, betraf aber das **falsche Feld**:

  | Feld | Herkunft | Nutzerdaten? | in SQL verglichen? |
  |---|---|---|---|
  | `name` | Default **oder** Nutzer-Eingabe | **ja — das Leck** | nein |
  | `subcategories` | Nutzer-Eingabe | **ja** | nein |
  | `description` | Compile-Konstante, sonst `''` | **nein** | **ja** |

  `description` ist der Classifier-Prototyp: einkompilierte Konstante aus `defaultCategoriesFor`
  oder — bei selbst angelegten Kategorien — **leer** (`settings_screen.dart` setzt
  `description: ''`, die UI hat kein Eingabefeld). Sie zu verschlüsseln hätte **nichts**
  geschützt (derselbe String steht im herunterladbaren App-Binary) und ist zugleich das einzige
  Feld, an dem der Prototyp-Refresh in SQL vergleicht. `name`/`subcategories` werden dagegen in
  **keinem** `WHERE` verglichen (alle Statements filtern über `id`, `user_id`, `sort_order`).
  → Das Richtige verschlüsselt, die Kollision ist damit **verschwunden statt umgangen**.
- **Zufälliges Nonce, kein deterministisches Chiffrat.** Verworfen, weil niemand auf Namen
  vergleicht — der Nutzen wäre null, der Preis (Gleichheit wird verraten: „diese beiden heißen
  gleich") echt.
- **Das Seeding bekommt seinen Katalog übergeben** (`DefaultCategorySeed`), damit die Namen die
  E2EE-Grenze passieren statt darunter zu entstehen. Bewusst als **optionaler** Parameter neben
  `language`: eine Pflicht-Signatur hätte ~40 Testaufrufe angebrochen, ohne etwas sicherer zu
  machen — der Decorator füllt ihn ohnehin immer. Seed-once, Transaktion und Refresh unverändert.
- **Randfall, den die Inhaltsfelder nicht haben:** Ein Kategorie-Name ist eine kurze, frei
  tippbare Zeichenkette — jemand kann `enc:v1:test` eintippen. Das Schema-Präfix ist eine
  Heuristik, kein Beweis; scheitert das Entschlüsseln, wird jetzt der **Rohwert** zurückgegeben
  statt geworfen. Ohne das hätte eine einzige Eingabe die Kategorie-Liste unbenutzbar gemacht.
- **Die Entscheidung hängt an einer Tatsache über die UI** („Nutzer können keine Beschreibung
  schreiben"). Die ist heute wahr, aber nicht naturgegeben — deshalb hält sie ein **Test** wach
  (`category_description_riegel_test.dart`), kein Kommentar.
- **Zwei Test-Befunde nebenbei:** (1) Der alte Test „Kategorien bleiben Klartext" wäre auch nach
  der Umstellung **grün geblieben** — seine At-rest-Zusicherung war `expect(..., completes)`,
  also wahr, sobald der Aufruf zurückkehrt. Er hat nie geprüft, was er behauptete. (2) Der
  `FakeContentCipher` war **deterministisch** (Base64), der echte Cipher zieht eine frische
  Nonce pro `encrypt` — ein Double, das ausgerechnet die geprüfte Eigenschaft anders macht.
  Beides behoben; +10 Tests, die das innere Repo direkt prüfen (also den Zustand, den ein
  Server sähe).
- **Bleibende Grenze, bewusst als eigener Register-Eintrag S-6:** Struktur-Metadaten sind
  weiterhin sichtbar — **wie viele** Kategorien/Unterkategorien, Farbe, Reihenfolge. Inhalt ist
  geschützt, Struktur nicht; das zu verbergen wäre ein Datenmodell-Umbau.
- **Noch nicht live.** Wie AP-2 landet der Change am nicht verdrahteten Decorator; wirksam mit
  AP-4, das auch `migrateCategoriesToCiphertext` aufruft (idempotent, zeilenweise). Die dabei
  aufgetauchte Reihenfolge-Frage (steht beim Bootstrap-Seeding schon ein entsperrter DEK bereit?)
  ist in [Implementierung_Phase2 § AP-4](Implementierung_Phase2_MultiDevice-E2EE.md) notiert.
- Keine Pipeline-Änderung, Deutsch byte-identisch. `analyze` sauber.

**Sauberer Schnitt `.89` (2026-07-28, OpenSpec-Change `sauberer-schnitt-phase2` · 400 Tests grün):**
Der Cut vor AP-4 — Sicherheit, Leichen, Doku, Arbeitskonzept. Vorlauf: ein gemessener Audit
(analyze sauber, 400 Tests, keine verwaisten Dateien, keine hartkodierten Secrets — die Basis
war besser als der Schnitt vermuten lässt).

- **SICHERHEITSLÜCKE (der eigentliche Anlass):** `android:allowBackup` war **nicht gesetzt** und
  stand damit auf dem Android-Default **`true`**. Auto-Backup sichert `shared_prefs` *und* die
  App-Verzeichnisse — also SQLCipher-DB (Chiffrat), `EncryptedSharedPreferences` **mit dem
  DB-Schlüssel** und die Klartext-WAVs aus `pending_audio`. **Schlüssel und Schloss wären
  gemeinsam in einem Google-Konto gelandet**, ohne jeden Sync, im normalen Build; die gesamte
  AP-1/AP-2-Krypto adressiert genau den Angreifer, dem dieser Pfad den Schlüssel gegeben hätte.
  Jetzt `allowBackup="false"` + `backup_rules.xml` (≤ Android 11) + `data_extraction_rules.xml`
  (12+, schließt zusätzlich **`device-transfer`** aus — ein eigener Abflussweg ohne Cloud), plus
  ein CI-Schritt gegen stilles Zurückfallen. **Verifikation braucht eine NEUINSTALLATION**, kein
  Überinstallieren. **Kehrseite, bewusst:** ohne Backup und ohne Sync ist eine Deinstallation
  endgültig — bis AP-5 ist der Markdown-Export der einzige Ausweg (S-0 im Register).
- **Diagnose-Logging entkoppelt:** der dokumentierte Standard-Build setzt `DISPONERE_VERBOSE`
  nicht mehr; ein Verbose-Build weist auf der Startseite sichtbar darauf hin
  („Diagnose-Build · Klartext im Log"), damit man es dem APK ansieht.
- **Neu: [Sicherheits-Register](../konzept/Sicherheits-Register.md)** als alleinige Quelle für
  bewusste Klartext-Ausnahmen — S-0 (geschlossen), S-1 durable WAV, S-2 Kategorie-Namen,
  S-3 Debug-Keystore, S-4 Logging, S-5 Akku-Permission. **Regel: eine Ausnahme ohne Gate ist
  unzulässig.** Konsequenz: **AP-4 ist jetzt zweifach blockiert** (fehlende Infra *und* Gate S-2).
- **Leichen raus:** die 34-zeilige `// Vorher:`-Build-Tag-Historie aus `diagnostics.dart`
  (**43 KB → 5,2 KB**). Vorher Abdeckung geprüft — **`.67`–`.72` (die gesamte Samsung-FGS-Analyse
  mit drei echten Ursachen) und `.79` fehlten hier komplett** und wurden zuerst nachgetragen;
  ohne diese Prüfung wäre das der eigentliche Verlust des Aufräumens gewesen.
- **Drei falsche Code-Kommentare** korrigiert: `kAutoTasks` („Deutsch nutzt die instant-Regex" —
  seit `.79` entfernt), `kVerboseLog` („unsere Release-Builds tun das"), OCR-Platzhalter
  („Dokument-Scan ist Phase 2").
- **Dopplung:** `FlutterSecureStorage`+`AndroidOptions` lag 6× als Kopie → eine Konstante
  [kSecureStore](../../lib/core/secure_store.dart); `AndroidOptions(` kommt in `lib/` jetzt genau
  einmal vor.
- **TODO-Sichtung:** alle 16 `TODO(phase2)` bewertet → 0 verbleiben. 15× auf `phase3`
  umetikettiert (hängen an Arbeit, die die Doku bereits als Phase 3 führt). **1 Befund war kein
  Etikett-Problem, sondern ein erreichbarer Fehler:** `watchJournalEntries` fasst
  Unterkategorie-Namen per `group_concat` mit Komma zusammen und splittet app-seitig an `,` —
  eine Unterkategorie „Haus, Garten" zerfällt in zwei falsche Einträge, und der Editor verbietet
  das Komma nicht. Als `TODO(bug)` mit Reproduktion markiert, **bewusst nicht hier gebaut**
  (braucht l10n-Meldung oder Query-Umbau → eigener Change).
- **Doku-Drift an der Ursache behoben:** die Feldliste „was der Server sieht" wurde doppelt
  geführt und war auseinandergelaufen → [AP3-Backend-Plan § 1](AP3-Backend-Plan.md) besitzt sie
  jetzt allein, die Übergabe verweist. Dazu: Build-Spannen driftfrei formuliert, `CLAUDE.md`- und
  `docs/README.md`-Inventar abgeglichen. **Neue Regel „Eine Aussage, eine besitzende Datei"** +
  vier Auslöser in der Tabelle „Doku aktuell halten".
- **Arbeitskonzept verankert:** `.claude/` und `openspec/` versionierbar (nur
  `settings.local.json`/`scheduled_tasks.lock` ignoriert), `openspec/config.yaml` mit
  Projekt-Kontext und Artefakt-Regeln gefüllt, Abgrenzung `docs/` ↔ OpenSpec und das
  „grün"-Gate in `CLAUDE.md`. Die Spec-Baseline wächst **inkrementell** — die bestehende App wird
  nicht rückwirkend spezifiziert (wäre eine aus dem Code abgeschriebene Spec ohne Absicherung).
- **UNGEPLANTER HAUPTFUND — die Test-Latte war nicht verlässlich grün.** Bei der Abschluss-
  Verifikation fiel `recovery_test.dart` („REGRESSION Verarbeitungs-Reihenfolge") im **Gesamtlauf**
  in ~40 % der Fälle um, **isoliert nie**. Der Weg dahin ist es wert, festgehalten zu werden, weil
  er einen Fehlschluss enthält: ein einzelner grüner Baseline-Lauf auf `HEAD` (separater
  `git worktree`) legte nahe, die neuen Änderungen seien schuld — erst **Wiederholungsmessung**
  (je 4–5 Läufe) zeigte die Baseline **2 von 5 rot**. Der Flake ist also **vorbestehend**; der
  erste grüne Baseline-Lauf war Glück. Lehre: **einen Flake nie über einen Einzellauf beurteilen**
  (dieselbe Falle wie bei der Ollama-Werkbank).
  **Echte Ursache** (Stacktrace): `ActiveJobController._run` ist fire-and-forget (`unawaited`) und
  wartet 400 ms, bevor es `state` liest. Ist der Test vorher fertig, entsorgt `addTearDown` den
  Container — und der Zugriff auf `state` eines entsorgten `StateNotifier` wirft. **Das ist kein
  Testartefakt, sondern ein produktiver Absturzpfad** (Container-Teardown während der
  Aufwärmphase). Fix: `if (!mounted) return;` nach jedem `await` in `_run`.
  **Verifiziert: 8 von 8 Gesamtläufen grün.**
- **Keine Pipeline-Änderung**, Deutsch byte-identisch. `analyze` sauber, 400 Host-Tests grün —
  und zwar **stabil** (s. voriger Punkt), was vorher nicht galt.

**Aufräum-Runde `.88` (2026-07-24, nach acht Bugfix-Runden · 400 Tests grün):** Geplant als Audit
(Leichen, Vereinfachung, Randfälle) — jeder Verdacht **zuerst als Test**, dann der Fix.
**Drei echte Fehler:** (a) **Geister-Kategorie:** das Rückgängig-Gedächtnis des Pinsels
(`_overwritten`) hängt an Wort-**Indizes**; nach einer Textänderung zeigen die auf andere Wörter, und
ein späteres Abwählen setzte dort eine Kategorie, die nie gesetzt wurde → das Gedächtnis endet jetzt
bei der Textänderung (ein Remap wäre Scheingenauigkeit). (b) **Lösch-Modus blieb an**, wenn man einen
Kategorie-Tag oder „+ Kategorie" antippte — man pinselte in der Lösch-Ansicht. (c) Dasselbe beim
**Tab-Wechsel**: man kehrte in einen Modus zurück, den man nicht mehr sah.
**Aufgeräumt:** totes System-Kontextmenü „Aufgabe entfernen" (vom Lösch-Modus abgelöst) und die
ungenutzte `changeTaskCat`-Methode entfernt; **vier Kopien** der Schleife „eine Farbe pro Wort" zu
einer Stelle (`_assignWordCat`); alle Modus-Wechsel zu einer Stelle (`leaveTaskModes`); zwei
Pointer→Wort-Zuordnungen zu einem getesteten Helfer (`wordIndexAt` in `word_marks.dart`);
Aufgaben-Marken + Sperrwörter **einmal pro Build** statt pro Zeigerbewegung (das scannte beim Wischen
je Bewegung den ganzen Text — vermutlich ein Teil des gemeldeten Stotterns).
**Geprüft ohne Befund:** keine toten l10n-Schlüssel (277), keine verwaisten TODOs, Lösch-Kaskaden und
Verwerfen-Pfade (neue Widget-Tests: „Aufgabe gelöscht + Zurück ⇒ bleibt", „Aufgabe gesetzt + Zurück ⇒
nichts angelegt"). +13 Tests.

**✕-Sprechblase schließt `.87` (2026-07-24 · 388 Tests grün):** Das Umschalten („dieselbe Aufgabe
nochmal antippen schließt die Blase") stand seit `.83` im Code und konnte trotzdem **nie**
funktionieren: `onPanDown` feuert schon beim Fingerauflegen — also **vor** `onTapUp` — und setzte
`_removeKey` auf null; der anschließende Tap sah „keine Blase offen" und öffnete sie wieder. Deshalb
blieb sie bei jedem Antippen stehen, in **beiden** Modi. Jetzt wird sie nur beim **Ziehen**
(`onPanStart`) oder beim Antippen einer **anderen** Stelle geschlossen. +2 Regressionstests (je Modus).
**Lehre:** eine wiederholte Meldung nicht mit „ist schon drin" beantworten — erst mit einem Test
belegen; hier hätte er den Fehler sofort gezeigt.

**Flattern + „eine Textstelle, eine Aufgabe" `.86` (2026-07-24 · 386 Tests grün):**
**(1) Flattern beim Kategorie-Markieren:** `wordAt` liefert über einem Leerzeichen `null`, und der
Fallback war das **Anker**-Wort — die Auswahl kollabierte für einen Frame auf ein Wort und wuchs beim
nächsten Move wieder: sichtbares Zucken. Beim ZIEHEN gilt jetzt das zuletzt begonnene Wort
(`wordNear`, gleiche Logik wie in der Aufgaben-Auswahl); das **Antippen** bleibt exakt (kein Wort
unter dem Finger = keine Änderung). **(2) Bestehende Aufgabe wird beim Hinzufügen nicht mehr
überschrieben:** die `.80`-Entscheidung „neue ersetzt die alte" ist zurückgenommen. `selectTaskRange`
bekommt die gesperrten Wörter (`lockedTaskWords`) und **stoppt** davor bzw. startet nicht darauf,
Rückgabe `false` → derselbe Hinweis wie beim Pinsel. Damit gilt für Pinsel UND Aufgaben-Auswahl eine
einzige Regel, und `_dropOverlappingTasks` ist entfallen (Tests entsprechend ersetzt: Start auf einer
Aufgabe → keine Auswahl; Ziehen über eine Aufgabe → stoppt davor; freie Nachbarstelle → wählbar).

**Text springt nicht mehr `.85` (2026-07-24, gemessen statt geschätzt · 385 Tests grün):**
Der `.81`-Rahmen um die Nur-Text-Ansichten war ein **nachgebauter** `Container` (Border 1 +
Padding 14 = 15 px Einzug). Ein Widget-Test, der die Textfläche in allen drei Zuständen **misst**,
zeigte: das `TextField` setzt seinen Text bei **18 px** — `InputDecorator` rückt den Inhalt bei
Outline-Rahmen zusätzlich ein. Die 3 px Differenz ließen den Text beim Antippen einer Kategorie bzw.
beim Wechsel in den Aufgaben-Modus **neu umbrechen**. Fix: alle drei Zustände nutzen jetzt denselben
`InputDecorator` mit derselben `InputDecoration` (`_editFieldDecoration`) — gleiche Geometrie per
Konstruktion; nur der Cursor-Platz (`editableCaretMargin`), den `EditableText` intern abzieht, wird
weiter selbst kompensiert. Der Test bleibt als Regression (`detail_edit_layout_test.dart`) und misst
zusätzlich den Übergang Ansicht → Bearbeiten: dort rückt der Text **bewusst** in den Feld-Rahmen
(14 px runter, 18 px rein) — alles darüber (Titelzeile, Tags, Hinweiszeile) ist gleich hoch und
ebenfalls festgenagelt. **Lehre:** bei Layout-Fragen zuerst messen (Widget-Test mit `getRect`), nicht
aus der Widget-Doku schließen — die letzten drei Runden hätten das abgekürzt.

**Aufgaben-Verwaltung + Layout-/Auswahl-Bugs `.84` (2026-07-24 · 383 Tests grün):**
**(1) Titelzeile:** der ↻-Knopf (30 px) ist höher als der Titeltext und machte die Zeile im
Bearbeiten-Modus größer → alles darunter sprang. Das Icon aus dem Layout zu nehmen (Overflow) ist
KEIN gangbarer Weg: außerhalb der Elternfläche gezeichnete Kinder bekommen keine Pointer-Events mehr.
Also feste Höhe `titleRowHeight = 30` in **beiden** Modi (die Ansicht bekommt etwas mehr Luft).
**(2) Text sprang beim Antippen einer Kategorie:** `TextField` → Pinsel-Ansicht wechselt von
`EditableText` auf `RichText`, und `RenderEditable` layoutet den Text um `editableCaretMargin`
schmaler → andere Zeilenumbrüche. `_EditTextBox` zieht rechts jetzt denselben Betrag ab; damit ist die
Textbreite in allen drei Zuständen identisch. **(3) Textauswahl-Bug:** ging die Tastatur erst **durch**
das Markieren auf, klappte das obere Chrome ein, der Text rutschte hoch und die Auswahl landete eine
Zeile tiefer. `_EditCleanArea` meldet jetzt eine aktive (nicht kollabierte) Auswahl; solange klappt
nichts ein. **(4) Aufgaben-Chip → Verwalten-Chip** (Listen-Icon): das Sheet bietet jetzt **beides** —
Kategorie wählen (Hinzufügen wie bisher) oder rechts oben **„Aufgabe entfernen"** → **Lösch-Modus**:
alle bestehenden Aufgaben pulsieren, Antippen zeigt die ✕-Blase, nach dem Löschen **bleibt** man im
Modus (mehrere hintereinander), raus per Danebentippen oder erneutem Chip-Tap. Der Chip pulsiert im
Lösch-Modus warnfarben. Das Löschen während des Hinzufügens bleibt erhalten; die ✕-Blase schließt
sich beim erneuten Antippen derselben Aufgabe. +1 Widget-Test (Sheet → Lösch-Modus → ✕ → „Fertig").

**Feinschliff Bearbeiten-Modus `.83` (2026-07-24, Geräte-Feedback · 382 Tests grün):**
**(1)** Der Pinsel merkt sich pro Wort die **übermalte** Kategorie (`_overwritten`) und gibt sie beim
**Abwählen** desselben Wortes zurück — vorher war die Stelle danach farblos (dasselbe Prinzip wie bei
der Aufgaben-Auswahl in `.82`). **(2) Markierung:** `getBoxesForSelection` liefert **je Stil-Wechsel**
einen Kasten; jeder wurde einzeln gepolstert → an den Wortnähten überlappten die halbtransparenten
Rechtecke und wurden dunkler. Kästen derselben Zeile werden jetzt **vor** dem Polstern verschmolzen;
vertikal ist die Polsterung negativ (schlanker). **(3) Aufgaben-Auswahl:** dasselbe (letzte) Wort
nochmal antippen hebt die Auswahl auf (vorher blieb immer ein Wort hängen); die ✕-Blase schließt sich
per erneutem Antippen; **Danebentippen verwirft nur die Auswahl** und lässt den Aufgaben-Modus an.
**(4)** Der „+ Aufgabe"-Chip **pulsiert** in der Farbe der gewählten Kategorie — die Zeile „Text
markieren für Aufgabe in …" (`_TaskEditHint`, `taskBrushHintPrefix`) ist ersatzlos entfernt; Kategorie
wechseln = Chip aus/an. **(5) Layout-Sprünge:** Tag-Höhe in Ansicht und Bearbeiten identisch
(`_tagHeight`) und beim Auswählen **konstant** — die Auswahl verdickte den Rand von 1 auf 1.5 px, was
die Pill vergrößerte und alles darunter verschob; die Hinweiszeile sitzt jetzt an der Stelle, an der
die Ansicht ihre „Fließtext / Markdown"-Zeile hat, und ist **gleich aufgebaut** (14px-Zeile + 5px
statt fester Pixelhöhe — eine feste Höhe lief in anderen Schriften über). **Bewusst offen:** die
Titelzeile ist im Bearbeiten-Modus immer sichtbar (Ansicht nur mit Titel) → bei Notizen **ohne** Titel
bleibt dort ein Rest-Sprung; alles andere aufzugeben (Titel setzen zu können) wäre der teurere Preis.

**Korrektur-Runde `.82` (2026-07-24, drei `.81`-Regressionen zurückgenommen · 380 Tests grün):**
`.81` hat an zwei Stellen das Falsche gefixt — hier die belegten Ursachen.
**(1) Queue-Reihenfolge:** nicht die Karten-Sortierung war verdreht, sondern die
**Verarbeitungs-Reihenfolge**. `RecoveryService` reihte in DB-Reihenfolge (`created_at DESC`) ein, und
`_startNextIfIdle` nimmt den **ersten** wartenden Job → nach dem Neustart lief die **neueste** Notiz
statt der ältesten, und die lud dann sichtbar oben. Fix: Recovery reiht **älteste zuerst** ein
(+Regressionstest). Die `.81`-Ergänzung (`runCreatedAt` für wiederhergestellte „fertig zur Ansicht"-
Karten) bleibt richtig, war aber nicht die Ursache.
**(2) Markierung im Span war ein Rückschritt:** runde Ecken weg **und** ruckelig, weil pro
Animationsbild der ganze Span-Baum neu gebaut wurde (mitten in der Wisch-Geste = Layout je Frame).
Der `_HighlightPainter` ist zurück (Text als gecachtes `child`, runde Ecken). Die eigentliche Ursache
der **verschobenen** Markierung ist jetzt belegt: `RenderEditable` layoutet den Text um
`_kCaretGap (1.0) + cursorWidth (2.0)` **schmaler** als das Widget
(`rendering/editable.dart`, `availableMaxWidth`) — der Painter hinter einem `SelectableText`/
`TextField` nimmt denselben Abzug (`editableCaretMargin`). Hinter einem `RichText` (Bearbeiten-Modus)
entfällt er. `TextMarks` bleibt für Farbe/Unterstreichung (durchgehend inkl. Leerzeichen).
**(3) Aufgaben-Auswahl vernichtete Kategorie-Stellen:** wer beim Ziehen über eine kategorisierte
Stelle verrutschte, verlor sie endgültig — `selectTaskRange` übermalte fremde Kategorien ohne
Gedächtnis, und Zurückziehen entfernte nur die Aufgaben-Farbe. Jetzt merkt der Draft pro Wort die
**Ursprungs-Kategorie** (`_taskOverwritten`) und stellt sie beim Zurückziehen **und** beim Abbrechen
wieder her (ersetzt die alte `_activePreMarks`-Heuristik).
**(4) Bestätigen-Blase nicht mittig:** `getBoxesForSelection` liefert **je Stil-Wechsel** einen Kasten
(seit `TextMarks` feiner geteilt) — `boxes.first` war nur der erste Schnipsel. Jetzt über die erste
**Zeile** vereinigt.
**(5) Tag-`×`:** die Sperre galt nur für **gespeicherte** Aufgaben; eine im selben Draft gesetzte wurde
still mitgelöscht (so in `.80` entschieden, am Gerät überraschend). Jetzt **eine** Regel: hängt
irgendeine Aufgabe an der Kategorie, ist das × gesperrt und erklärt sich. Die beiden Sperren sind
zusätzlich als Widget-Tests abgesichert (Pinsel-Sperre + Tag-Sperre zeigen ihren Hinweis).

**Bugfix-Runde Markierungen/Reihenfolge `.81` (2026-07-24, Geräte-Feedback zu `.80` · 375 Tests grün):**
**(1) Karten-Reihenfolge über den App-Neustart:** `enqueueReadyForReview` legte den Job **ohne**
Aufnahmezeit an (`startedAt == null`) → `jobsNewestFirst` sortierte ihn ans Ende; eine noch ladende
Notiz stand danach oben, obwohl sie vor dem Schließen unten war. Jetzt bekommt die Karte
`runCreatedAt = recording.createdAt` — die Reihenfolge ist über Neustarts stabil. +1 Regressionstest.
**(2) Ergebnis-Schirm** (Speichern/Verwerfen) zeigt jetzt ebenfalls die Aufgaben-Unterstreichung
(`_CleanContent` bekommt die Aufgaben der Notiz). **(3)** Aufgaben bleiben **beim Pinseln**
unterstrichen (vorher verschwanden sie, sobald eine Kategorie aktiv war — dabei zeigt genau diese
Unterstreichung, welche Stellen gesperrt sind). **(4) Kein Springen mehr** beim Umschalten
Textfeld ↔ Pinsel ↔ Aufgaben-Auswahl: alle drei nutzen `_editTextStyle` (17/1.72), denselben Strut
wie das `TextField` (`StrutStyle.fromTextStyle(style, forceStrutHeight: true)` — genau das, was
`EditableText` intern verwendet) und denselben Rahmen/Polster (`_EditTextBox`). Der Ansichts-Modus
bleibt unverändert. **(5)** Ein **einzelnes Wort antippen** brach das Markieren ab: der Pinsel-Bereich
hatte nur Pan-Callbacks, also gewann der äußere „Rausklicken"-Tap die Gesten-Arena. Jetzt fängt der
Bereich den Tap selbst (`onTapUp`), Ziehen läuft weiter über Pan. **(6)** Kategorie-Markierung läuft
**durch** (inkl. Leerzeichen) wie die Aufgaben-Auswahl — die Pro-Wort-Pillen von `.7x` sind damit
bewusst zurückgenommen; Aufgaben-Unterstreichung ebenfalls durchgehend statt wortweise zerhackt.
**(7) Verschobene Hervorhebung** (Tag antippen im Ansichts-Modus: Markierung endete vor dem Satz oder
begann davor): die Pulse-Markierung lag als `CustomPaint` mit **eigenem** `TextPainter` hinter dem
Text — ein zweites Layout, das anders umbrechen kann als das rendernde Widget (anderer Strut/
Umgebungsstil). Jetzt steckt sie **im Span** (`TextStyle.background`) über den neuen gemeinsamen
Baustein [core/text/rich_marks.dart](../../lib/core/text/rich_marks.dart) (`TextMarks`: zeichenweise
Farbe/Unterstreichung/Hintergrund → verschmolzene Spans), den **alle vier** Textflächen nutzen
(Anzeige, Ergebnis, Pinsel, Aufgaben-Auswahl, Editierfeld). Verschieben ist damit strukturell
ausgeschlossen; Preis sind eckige statt runder Ecken (bewusst entschieden). `_HighlightPainter`
entfernt. +8 Tests (`rich_marks_test`, Reihenfolge-Regression).

**Bugfix-Runde Aufgaben/Bearbeiten-Modus `.80` (2026-07-24, Geräte-Feedback zum `.77`-Feature · 367 Tests grün):**
Acht gemeldete Punkte, davon 7 Fehler + 1 Fehlannahme. **(1) Doppelte Aufgaben:** markierte man
ein paar Wörter einer schon bestehenden Aufgabe, entstanden zwei — jetzt gilt **eine Aufgabe je
Textstelle**: beim ✓ **ersetzt** die neue Auswahl jede überschnittene Aufgabe
(`EditDraft._dropOverlappingTasks`; bestehende → `removedTaskIds`, pendente sofort weg).
**(2) Löschen war unerreichbar** — der Langdruck im Textfeld markiert Text, das System-Auswahlmenü
ging praktisch nie auf. Neuer Weg: im **Aufgaben-Modus** die unterstrichene Aufgabe **antippen** →
**✕-Sprechblase** (Gegenstück zur ✓-Blase, gepulst hervorgehoben); das Kontextmenü bleibt als
Fallback. **(3)+(4) Widerspruch „Aufgabe ohne ihren Tag"** (Textfarbe der überschreibenden
Kategorie + Unterstreichung in der alten): gemeinsame Wurzel — gespeicherte Aufgaben wurden im
Bearbeiten-Modus nie aktualisiert (nur anlegen/löschen). **Entscheidung (Nutzer): sperren statt
mitziehen** — Wörter einer Aufgabe sind für den Kategorie-Pinsel gesperrt (`taskLockedWords`, kurzer
Hinweis), und das Tag-`×` ist gesperrt, solange eine **gespeicherte** Aufgabe an der Kategorie hängt
(pendente Draft-Aufgaben gehen wie bisher mit ihrem Tag mit — kein Dead-End). **(5)** Eine komplett
übermalte Kategorie verliert ihren Tag **sofort** im Bearbeiten-Modus (`pruneEmptyTags`, am
Strich-Ende — nicht pro Wort, sonst verschwände ein Tag mitten im Zurückziehen). **(6)** Der
Kategorie-Pinsel markiert jetzt **zusammenhängend** wie die Aufgaben-Auswahl (Anker…aktuelles Wort;
Zurückziehen stellt über `restoreWordCat` die **ursprüngliche** Kategorie wieder her statt nur zu
entmarkieren). **(7) Raustippen** (äußerer Tap, gewinnt die Gesten-Arena nur „daneben"): beendet
Pinsel/Aufgaben-Auswahl, löscht die Kategorie-Hervorhebung im Anzeige-Modus und hebt die
Text-/Tastatur-Auswahl auf (Fokus weg + Selektion kollabiert). **(8) Kein Bug:** die Pipeline
speichert Aufgaben **auch ohne Kategorie** (`categoryId: src?.categoryId`) — sie landen im
Aufgaben-Tab unter „Ohne Kategorie" und sind grau unterstrichen; nur **manuell** bleibt eine
Kategorie Pflicht (so entschieden). +10 Tests (Überlappung, Tag-Sperre, Prune, Restore,
`taskLockedWords`, Widget-Test „antippen → ✕ → Fertig löscht").

**Leiche raus `.79` (2026-07-23, verhaltensneutral · 356 Tests grün; nachgetragen 2026-07-28):**
Die vestigiale deutsche Aufgaben-Regex **vollständig entfernt** — `task_extraction.dart`, das
`autoTasks`-Feld in allen 6 Sprach-Configs, 28 Tests und der tote Pipeline-Zweig. **Alle** Sprachen
nutzen ohnehin den Hybrid-LLM-Schritt (`extractTasks`); die Regex war seit der Umstellung nur noch
Rollback-Reserve. Historie bleibt im git. Zusätzlich eine **Test-Lücke** geschlossen:
`applyEntryEdit` wird jetzt auch am `EncryptedJournalRepository`-Decorator getestet (Chiffrat
at-rest, atomar, Round-trip). Doku entstaubt (CLAUDE/STATUS/Test-Suite/Übergabe/Mehrsprachigkeit).

**Best-Practice-Härtung `.78` (2026-07-23, kein Nutzer-Verhaltenswechsel · 383 Tests grün):** Nach der Code-Bewertung die 5 Punkte abgearbeitet: **(1)** Bearbeiten-Draft-Logik aus dem 1200-Zeilen-`detail_screen`-State in eine **reine, host-getestete [EditDraft](../../lib/features/journal/edit_draft.dart)-Klasse** extrahiert (Widget delegiert nur noch; Wort-Marks, Aufgaben-Auswahl, Commit-Datenbau) + **11 Unit-Tests**; Widget-Tests unverändert grün. **(2)** Edit-Commit **atomar**: neue Repo-Methode `applyEntryEdit` (Statements ersetzen + Recording + Aufgaben in **einer** Transaktion) über alle 3 Impls, geteilte Row-Writer (kein SQL-Duplikat) + Tests. **(3)** **Lints verschärft** (`unawaited_futures`, `prefer_final_locals`, `avoid_dynamic_calls` u.a.), 9 Stellen gefixt. **(4)** **CI** (`.github/workflows/ci.yml`: analyze + test bei Push/PR). **(5)** Verbose-Logging bleibt opt-in (dart-define, Release aus). Analyze sauber.

**Audit Kategorien/Aufgaben im Bearbeiten-Modus `.77`+ (2026-07-23):** Gesamter Lebenszyklus geprüft (Anlegen/Bearbeiten/Löschen/Recovery/App-Kill/Abbruch). **3 Fehler behoben:** (1) Body-Text-Änderung remappt jetzt auch die Wort-Indizes gesetzter neuer Aufgaben (sonst verschob sich `sourceText`); (2) Tag-`×` entfernt pendente neue Aufgaben derselben Kategorie mit (keine Aufgabe ohne Kategorie-Stelle); (3) Commit nimmt den zusammenhängenden Gesamtbereich einer Aufgabe (robust bei aufgetrennter Markierung). **Bestätigt sauber:** Lösch-Kaskaden (Notiz→Statements weg/Aufgaben bleiben; Kategorie→umhängen; Alles-Löschen→inkl. Aufgaben), keine doppelten Aufgaben bei Recovery, kein Halbschreiben bei App-Kill (Draft nur im Speicher). **Entscheidung:** Aufgabe über schon kategorisierten Text → **überschreibt** (wie Kategorie-Pinsel). +1 Regressionstest (371 grün). Verhaltens-Überblick neu dokumentiert: [App-Durchlaeufe.md](../App-Durchlaeufe.md).

**Basis-Build:** `2026-07-22.77` (Aufgaben im Bearbeiten-Modus, Interaktion nach Geräte-Feedback überarbeitet · Titel-/Notiz-Bugfixes · Temporäre Aufnahmesprache · Crash-Recovery) · **370 Tests grün** (+4 Crypto Host-skip) · `flutter analyze` sauber · Gold 63/65 · Neutral 29/29

**Aufgaben-Interaktion überarbeitet `.77` (2026-07-22, nach `.76`-Gerätetest):** (1) Hinzufügen-Sprechblase = nur ✓ (kein Textfeld — der Text steht ja markiert; `sourceText==text`, umbenennen bleibt im Aufgaben-Tab). (2) Bestehende Aufgaben sind **auch im normalen Bearbeiten-Textfeld** unterstrichen (`_MarkedTextController`), nicht erst im Aufgaben-Modus. (3) Kollision behoben (Markierung + Löschen-Sprechblase gleichzeitig) — Löschen ist entkoppelt. (4) Eine Aufgabe ist **immer ein zusammenhängender Bereich** (Ziehen wählt eine contiguous Spanne). (5) **Löschen** läuft im normalen Textfeld: unterstrichene Aufgabe **lange drücken** → System-Auswahlmenü mit „Aufgabe entfernen" (kurz = Text bearbeiten); im Hinzufügen-Modus keine Löschblase. Abbrechen einer Auswahl entkategorisiert eine bereits kategorisierte Stelle nicht (Vorbestand-Snapshot). +3 Task-Edit-Tests (View-Underline, +Aufgabe-Menü, Markieren→✓→Fertig speichert Task+Statement).

**Aufgaben im Bearbeiten-Modus + 2 Bugfixes `.76` (2026-07-22):**
- **Bug Titel:** Inline-Titel bearbeiten schloss die Tastatur sofort (das obere Chrome inkl. Titel-Feld klappte beim Tastatur-Öffnen weg) → Titel-Zeile bleibt beim Titel-Tippen stehen (`_titleEditing`-Guard).
- **Bug Aufgabe ohne Notiz:** wo sonst „Zur Notiz" steht, jetzt dezenter Hinweis „Notiz gelöscht" (nur wenn die Ursprungsnotiz gelöscht wurde).
- **Feature:** Auto-Aufgaben werden im Fließtext **dezent unterstrichen** (Kategoriefarbe). `Task` hat neuen **`sourceText`-Anker** (getrennt vom editierbaren Label, durch Schema/PowerSync/E2EE) — Unterstreichung hängt am Anker, nicht am Label. Im Bearbeiten-Modus neben „+ Kategorie" ein **„+ Aufgabe"**: kurzes Kategorie-Menü → Aufgaben-Modus, über Text **wischen** legt eine Aufgabe an (unterstrichen + Kategoriefarbe + Puls); aktive Aufgabe = **Sprechblase** mit editierbarem Label + ✓; bestehende Aufgabe antippen → Sprechblase „Aufgabe entfernen". Eine markierte Aufgabe erzeugt **auch** eine Kategorie-Textstelle (Statement); Entfernen lässt die Kategorie-Stelle stehen. Erledigen behält die Unterstreichung, Löschen entfernt sie. Pure Logik (`taskAnchorRanges`) + View-Underline + Edit-Chip/Menü host-getestet; die Wisch-/Sprechblasen-Interaktion ist am Gerät zu prüfen.

**Sprachwechsel während der Aufnahme `.74`→`.75` (2026-07-21):** Eine Notiz trägt genau **eine** Sprache (`recordings.language`); die maßgebliche Transkription beim Stopp dekodiert die **ganze** WAV mit **einem** Flag — eine Sprache kann also nicht rückwirkend für schon aufgenommenes Audio gelten. Entscheidung: **verwerfen & neu beginnen.** Bei jedem Sprachwechsel (mit Änderung) kommt die **Rückfrage** „Sprache wechseln?" → **Verwerfen** wirft die bisherige Aufnahme weg und startet frisch in der neuen Sprache (`_restartInLanguage`: Teardown + Zustand-Reset + `_initRecording`); **Abbrechen** behält die alte Sprache (Aufnahme bleibt pausiert). `.75`: der `.74`-Sonderfall „vor dem ersten Sprechen nahtlos umstellen (`_dataBytes==0`)" ist **entfernt** — er griff am Gerät nie (die Aufnahme läuft ab dem Start sofort mit), immer-rückfragen ist einfacher. `_doCancel` nutzt jetzt den gemeinsamen `_teardownRecording`. Mehrsprachig-pro-Notiz bewusst verworfen (Pipeline-Umbau, widerspricht „ein Paket"). Tippen unverändert. **Klassifikation:** stimmt gleichsprachig (Query+Prototyp+Neutral in der Notiz-Sprache) — aber nur für Default-Kategorien nativ; **eigene/umbenannte Kategorien + künftige Unterkategorien brauchen native Prototypen pro Sprache** → als **Muss-Backlog (Phase 3)** festgehalten in [Mehrsprachigkeit_Plan.md § Backlog — dynamische Kategorien](Mehrsprachigkeit_Plan.md) + `TODO(phase3)` im Code.

**Temporäre Aufnahmesprache `.73` (2026-07-21, Design-Handoff „Option 1b"):** Neuer **Sprach-Chip** im Kopf der **Aufnahme- UND Tipp-Screens** ([recording_language_chip.dart](../../lib/features/capture/recording_language_chip.dart)) zeigt den aktuellen Erkennungs-Sprachcode (z. B. „EN") und öffnet per Tap ein Popover mit allen 6 Sprachen. Die Wahl gilt **nur für diese eine Aufnahme/Notiz** — App-Sprache (Einstellungen) bleibt unberührt, nichts wird persistiert (transient im Screen-`_language`, fließt über `language:` in die Pipeline). **Vorgabe umgesetzt:** beim Öffnen des Popovers **pausiert die laufende Aufnahme**; der Nutzer setzt danach selbst über Pause/Fortsetzen fort. Reusable Widget (OverlayPortal + LayerLink, Tap-außerhalb schließt), grüne App-Tokens statt Mockup-Grün. +3 Chip-Tests. Scannen existiert (noch) nicht → nur Aufnahme/Tippen. Offen (Handoff 1a): Home-Screen-Variante vor dem Start — separat, bei Bedarf.

> ⚠️ **Offen (vor Store-Build zwingend):** Die aktuellen Geräte-Builds laufen mit `--dart-define=DISPONERE_VERBOSE=true`. `vlog` schreibt dabei **Roh-Transkripte und Titel im Klartext ins Android-Log** — bewusst noch an für die Geräte-Diagnose der Hintergrund-Verarbeitung (Entscheidung 2026-07-20), muss aber später raus (`TODO(phase3)` in [diagnostics.dart](../../lib/core/diagnostics.dart)).

**Foreground-Service zum Laufen gebracht `.67`–`.72` (2026-07-20, sechs Runden am Gerät;
nachgetragen 2026-07-28 aus den Build-Tags):** Der in `.66` eingeführte Service startete und
starb sofort wieder. Sechs Runden, drei **echte** Ursachen, mehrere widerlegte Vermutungen —
die lehrreichste Debugging-Sequenz der Phase, deshalb vollständig festgehalten:

- **`.67`** — Job-Karten nach Aufnahmezeit sortiert (`jobsNewestFirst`); Benachrichtigung erst
  beim Verlassen der App (Lifecycle).
- **`.68`** — **Race behoben:** ein statischer `_busy`-Riegel **verwarf** Start-/Stopp-Anfragen,
  wenn gerade eine andere lief. Verließ man die App, während noch ein Stopp lief, fiel der Start
  still weg. Jetzt wird jede Anfrage **serialisiert** und am Ende auf den zuletzt gewünschten
  Zustand abgeglichen.
- **`.69`** — **Ursache 1 (aus dem Geräte-Log):** Wir forderten die Benachrichtigungs-Erlaubnis
  (`POST_NOTIFICATIONS`) genau **beim Verlassen** der App an — `GrantPermissionsActivity` steht
  exakt in dem Moment im Log. Der Dialog ist dann nicht mehr beantwortbar, und **ohne Erlaubnis
  beendet Android einen Foreground-Service sofort**. Die Verarbeitung lief danach gedrosselt
  (bereinigen 58,9 s statt ~15 s). Fix: Erlaubnis beim **Einreichen** holen (App sicher im
  Vordergrund), beim Verlassen nur noch prüfen.
- **`.70`** — **Ursache 2 (Doku-Recherche):** `flutter_foreground_task` **verlangt** beim
  `startService` einen top-level `callback` (`@pragma('vm:entry-point')`, setzt einen
  `TaskHandler`) plus `initCommunicationPort()` in `main()`. Wir hatten ihn bewusst weggelassen
  (wir wollten **kein** Task-Isolate) — ohne ihn hält das Plugin den Service nicht: er startet,
  die Benachrichtigung blitzt auf, er stoppt sofort (`num:1 → num:0`). Fix: **No-op**-TaskHandler.
  Der Handler tut nichts; die Pipeline bleibt im Haupt-Isolate, der Service hält nur den Prozess
  auf Vordergrund-Priorität. **Verworfene Vermutung:** ein verbotener Hintergrund-Start würde
  eine `ForegroundServiceStartNotAllowedException` *werfen* (wir fangen sie) — war es also nicht.
- **`.71`/`.72`** — **Ursache 3, die nicht bei uns lag:** Der Service startet jetzt erfolgreich,
  wird aber ~650–700 ms später **vom System** beendet (`SecFgsManager`, ohne unser Stop-Log) —
  Android 13, App-Akku „Unbeschränkt", Issue #340 trifft nicht. Also **Samsung**, nicht wir.
  Zwei belegt-begründete Hebel versucht: explizite Akku-Ausnahme über
  `requestIgnoreBatteryOptimization` (die per-App-Einstellung „Unbeschränkt" ist **nicht**
  dasselbe wie die `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`-Whitelist) und
  Benachrichtigungs-Wichtigkeit `LOW → DEFAULT` (manche Samsung-Versionen werfen
  LOW-FGS-Notifications raus). **Fallback, falls das nicht reicht:** die Crash-Recovery — die
  Notiz geht nie verloren. Nebenher in `.71`: tote „Fertig zur Ansicht"-Karten nach
  „Alles löschen" (`clearAll` + Selbstheilung in `_openJob`).
  → Die dafür nötige Permission ist Play-beschränkt: **S-5** im
  [Sicherheits-Register](../konzept/Sicherheits-Register.md).

**Hintergrund-Verarbeitung `.66`:** Android fror den Prozess ein, sobald die App in den Hintergrund ging (Verarbeitung pausierte). Jetzt hält ein **Foreground-Service** (`flutter_foreground_task`, Typ `dataSync`, leise Benachrichtigung) den Prozess am Leben, solange Jobs laufen/warten; leere Queue → Service stoppt. Beim echten Schließen (aus dem Verlauf wischen) endet er mit dem Prozess — Recovery fängt das ab. Neue Dependency + Manifest-Einträge (`FOREGROUND_SERVICE_DATA_SYNC` + Service-Deklaration).

**Recovery-Nacharbeiten `.64`/`.65` (nach Geräte-Test):**
- **`.64`** — Wartende (queued) Aufnahmen gingen ganz verloren (Anker entstand erst beim LAUFEN) → `enqueue` legt den durablen Anker jetzt **sofort beim Einreihen** an. Kill während der Transkription verlor die Aufnahme, weil das Orphan-Cleanup die noch gebrauchte WAV löschte (voller Pfadvergleich schlug fehl: `/data/user/0/…` vs. `/data/data/…`) → Vergleich jetzt über den **Dateinamen**.
- **`.65`** — **Persistenter „fertig zur Ansicht"-Zustand:** Pipeline endet auf **`ready`** (neu) statt `done`; erst „Speichern" hebt auf `done` (= Timeline). Recovery bringt `ready`-Notizen als Job-Karte zurück, statt sie still anzunehmen. Bestehende `done`-Einträge unberührt (keine Migration).

**Crash-Recovery `.63` (2026-07-20):** Eine Notiz, deren Verarbeitung durch App-Schließen abbrach, ging verloren (lag unsichtbar mit status != done in der DB, nichts setzte fort). Jetzt: durabler Anker VOR der Transkription (Recording `transcribing` + WAV in `application-support/pending_audio`, überlebt Neustart); beim Start scannt der `RecoveryService` alle unfertigen Einträge und nimmt sie wieder auf — `cleaning`/`classifying`/`summarizing` → Stufen 2–4 aus dem Rohtranskript neu (`pipeline.resume`), `transcribing` + WAV → erneut transkribieren (`pipeline.run` mit vorhandener Id/createdAt), sonst entfernt; verwaiste WAVs werden gelöscht. Recovery-Jobs laufen wie minimierte Jobs. +6 Host-Tests. **Live-Vorschau:** Worker-Yield aus `.62` rückgängig — läuft jetzt wieder immer; Fast-Speech-Fix bleibt.
**Offen (STT-Fenster-Kosten):** die WAV liegt jetzt unverschlüsselt in app-support bis zur STT (statt temp) — nötig für die Recovery; wird nach dem Rohtranskript sofort gelöscht.

**Live-Vorschau + parallele Prozesse `.62` (2026-07-19):**
- **Live-Bug bei schnellem Reden behoben:** der Commit leerte den ganzen Vorschau-Puffer und verwarf so das Audio, das *während* des mehrsekündigen Decodes hereinkam → schnelles Dauerreden wurde „nicht mehr nachgeholt". Jetzt wird nur der dekodierte Teil entfernt (selbstkorrigierend).
- **Worker teilen:** Live-Vorschau + Pipeline nutzen denselben Whisper-Worker (Singleton, seriell) → läuft ein Hintergrund-Job, setzt die Vorschau aus, damit die Verarbeitung nicht ausgebremst wird. Aufnahme (WAV) immer unbeeinflusst.
- **Concurrency verifiziert:** Jobs serialisiert (genau einer läuft, Rest FIFO-Queue, kein Verlust). **Qualität der Notiz-Verarbeitung leidet NICHT**, wenn man parallel eine neue Notiz startet (jeder finale Lauf nutzt die vollständige WAV unabhängig).

**Geräte-Nacharbeiten `.61` (2026-07-19, nach `.60`-Test):**
- **Fertig-Button-Spam:** schnelles Mehrfach-Tippen auf das gesperrte „Fertig" stapelte SnackBars → Guard, nur eine Meldung (2 s).
- **Aufnahme-Ende abgeschnitten** bei schnellem, pausenlosem Reden + sofortigem Stopp (finale `raw_transcript`): `AudioRecord.stop()` verwirft ungelesene Ringpuffer-Samples → jetzt ~300 ms Nachlauf vor `recorder.stop()` (Loop liest den Puffer leer) + robusteres Drainen (stabil über 3×25 ms).
- **Notiz blitzte kurz in der Liste auf**, bevor sie zur Job-Karte wurde: `journalEntriesProvider` versteckt jetzt auch `savedRecordingId` (früh gesetzt) — Regressionstest ergänzt.
- **Bekannte Grenze:** laute Hintergrundmusik kann die **Live-Vorschau** auf die Musik statt die Stimme ziehen (ohne Voice-Isolation nicht sauber lösbar); die maßgebliche `raw_transcript` beim Stopp ist davon unabhängig und korrekt.

**UI-Politur `.60` (2026-07-19, nur am Gerät fein prüfbar):**
- **Bearbeiten-Modus:** „Fertig" gesperrt (gedimmt), solange Titel/Zusammenfassung generieren — Tap zeigt Hinweis, committet erst nach Abschluss. Verwerfen bricht laufende Generierung ab (Cancel-Token).
- **Aufnahme-Stop-Cutoff behoben:** `_finalizeWav` stoppt jetzt erst den Recorder und drainet den PCM-Stream adaptiv, bevor es abbaut (vorher ging beim schnellen Stop das Ende verloren).
- **Ladeprozess abbrechbar:** „Abbrechen" im ProcessingScreen-Header (neben Minimieren, nicht auf der Job-Karte) mit Rückfrage; `ActiveJobController.cancel()` stoppt die Pipeline wirklich + löscht den Teil-Eintrag (neues Event `PipelineRecordingSaved`).
- **Ansichtsmodus:** Roh- und Bereinigt-Text im Detail sind `SelectableText` (kopierbar).
- **Live-Vorschau robuster** bei pausenlosem/schnellem Reden + Dauergeräuschen: periodischer Commit ~5 s statt erst 8 s (sonst wirkte die Vorschau „eingefroren"). **Verifiziert:** die gespeicherte `raw_transcript` kommt aus der vollständigen WAV (30-s-Fenster, keine Längengrenze) und ist von Stille/Geräuschen unabhängig — Hintergrundmusik/Dauergeräusche stoppen die Aufnahme **nie** (jeder PCM-Chunk wird bedingungslos geschrieben; Invariante in `_consumePcm` fixiert).

---

## Wo wir stehen

**Phase 1 (Lokaler MVP) ist am Gerät abgenommen** (Samsung, Android 12+, sechs QC-Runden).
Die Kette reden → transkribieren → bereinigen → sortieren → farbige Timeline läuft on-device,
verschlüsselt, offline. DoD-Checkliste komplett: [Qualitaetspruefung_Phase1.md](../phase1/Qualitaetspruefung_Phase1.md) §3.

**Phase 2 läuft** — das Geräte-Unabhängige ist vorgezogen und steht: **Edit-Modus** (Text
editieren, Wort-/Passagen-Markierung pro Kategorie, Kategorie-Korrektur, Summary neu generieren),
**Aufgaben-Tab** (auto + manuell, „Zur Notiz"-Link), **Kategorien + Unterkategorien**,
Android-Zurück-Navigation, Wellenform aus echtem PCM-Pegel, **Live-Transkript** (Silence-
segmentiert, am Gerät abgenommen) und **Mehrsprachigkeit v1** (6 Sprachen de/en/es/fr/it/pt:
Settings-Auswahl steuert UI + Pipeline; [Plan/Details](Mehrsprachigkeit_Plan.md)).

**Vollständiger Stand + Reihenfolge des Offenen:** [phase2/Uebergabe_Phase2.md](Uebergabe_Phase2.md).

## Nächster Schritt

Phase-2-Kern läuft. **AP-0 ✅** (geräteverifiziert), **AP-1 Crypto-Layer ✅** (geräteverifiziert) und
**AP-2 E2EE-Grenze ✅ isoliert gebaut** (Decorator + Tests, noch nicht live) — Branch
`feature/user-identity`, s. Abschnitte unten. **AP-3 Backend ✅ geplant** (2026-07-14):
voll self-hosted · E-Mail Magic-Link · EU — Bauplan/DDL/Sync-Rules/Runbook in
[AP3-Backend-Plan.md](AP3-Backend-Plan.md). **Als Nächstes:** du provisionierst die EU-Infra
(Postgres + GoTrue + PostgREST + PowerSync, Docker; Runbook §3), ich baue die Repo-Artefakte
(`server/schema.sql`, `sync_rules.yaml`, Connector-Gerüst). Dann **AP-4** (`connect()` + E2EE-Decorator
live + Bestands-Migration Klartext→Chiffrat). **AP-4-Client-Gerüst vorgebaut** (2026-07-14, noch nicht
live): `SupabaseConnector` ([lib/data/sync/](../../lib/data/sync/supabase_connector.dart)) + `SyncConfig`
(dart-define-Guard, Default aus) + `supabase_flutter`; `connect()`-Sketch als `TODO(ap4)` in
`database.dart`. **Account-Modell** steht: local-first, optional, erst bei AP-3. **Markdown-Export
(AP-7-Rest) ✅**, Edit-Modus komplett.
**Geräte-Test AP-0 ✅ (2026-07-13, Build `.43` auf R3CN910C7ZK):** `.43` über den Bestand installiert
(Daten erhalten) → der vorhandene Eintrag vom 11. Juli (angelegt unter `user_id='local'`) erscheint
nach dem Start weiter in der Timeline, obwohl diese jetzt auf die neue UUID filtert → `migrateLocalUserId`
hat die Bestands-Zeilen real umgeschrieben (kein Datenverlust). Kategorien/Farben intakt, Badge weiter
„Lokal · Offline". Parallel offene Geräte-Tests: IT tagebuch-artig (Pipeline-Fix `.37`) + DE-Regression.

## AP-0 — stabile User-Identität (2026-07-13, Build `.43`)

Das harte `'local'` (Phase-1-Platzhalter) ist überall durch eine echte, geräteübergreifend gedachte
User-ID ersetzt — Fundament für Sync/E2EE (AP-1…AP-8), komplett ohne Backend/2. Gerät testbar.
- **Quelle:** `UserIdentityStore` ([lib/core/identity/user_identity.dart](../../lib/core/identity/user_identity.dart))
  erzeugt beim Erst-Setup eine UUID v4, persistiert im Secure Storage (Muster wie DB-Key/Sprache).
  `main()` lädt sie und injiziert `currentUserIdProvider` (wie `languageInitProvider`).
- **Verdrahtung:** `journalEntriesProvider`/`categoriesListProvider`/`tasksProvider` + processing/
  detail/settings/bootstrap lesen `currentUserIdProvider` statt `'local'`.
- **Migration:** `JournalRepository.migrateLocalUserId(to:)` schreibt Bestands-Zeilen
  (categories/recordings/statements/tasks) einmalig beim Start von `'local'` auf die neue ID um —
  **atomar + idempotent**, No-op wenn Ziel = `'local'`. Läuft in bootstrap VOR dem Seed (sonst
  legte der Seed ein zweites Kategorie-Set an). Konstante `kLegacyLocalUserId` = Migrations-Quelle
  UND Provider-Default (Tests seeden weiter unter `'local'` → kein Test-Umbau).
- **Tests:** +4 (In-Memory-Migration ×3, echter SQL-Pfad ×1). 291 grün; der SQL-Pfad lief auf dem
  Host **nicht** geskippt (native SQLite ladbar) → real verifiziert. Keine Klassifikations-/Pipeline-
  Änderung → Deutsch byte-identisch, Gold unberührt.
- **Account-Modell entschieden (2026-07-13): local-first, Account OPTIONAL, erst bei AP-3 (Sync).**
  Kein Login beim Erststart; der Account autorisiert nur den Sync-Download, entsperrt keinen Inhalt
  (Sicherheits-Anker = Passphrase, AP-1/AP-5). Lokale ID → Account-ID beim Anlegen via
  `migrateLocalUserId`. Details: [Implementierung §11](Implementierung_Phase2_MultiDevice-E2EE.md).

## AP-1 — Crypto-Layer (2026-07-14, ✅ geräteverifiziert)

Die Verschlüsselungs-Mechanik (isoliert, ohne Sync/DB — Implementierung §5). **Verschlüsselt noch
nichts in der echten DB** (das ist AP-2); nur die Schlüssel-Hierarchie + Inhalts-Chiffre.
- **libsodium via `sodium_libs` 3.4.6+4** (`sodium` 3.4.6). Hinweis: `sodium_libs` ist auf pub.dev
  „discontinued, replaced by sodium" — v4 ist mit unseren SDK-Constraints inkompatibel, v3-Paar
  funktioniert. `TODO(phase3)`: auf `sodium` v4 migrieren, wenn Constraints es zulassen.
- **Interfaces** (`domain/services/`, sodium-frei): `KeyManager` (Setup/Unlock/Recovery/Passphrase-
  Wechsel) + `ContentCipher` (Feld ↔ Blob). **Modell** `domain/models/crypto_vault.dart`
  (`EncryptedVault`+`KdfParams`+`KeySetupResult` — nur Wrapper, kein Klartext-Schlüssel; JSON-fähig,
  spätere `user_keys`-Basis). **Impl** `lib/core/crypto/` gegen libsodium: `crypto_pwhash`
  (Argon2id, MODERATE-Default, übersteuerbar) → KEK; DEK = `secretbox_keygen`, zweifach gewrappt
  (Passphrase-KEK + Recovery-Key); Inhalt = `secretbox_easy`, Blob `base64(nonce++cipher)`, frische
  Nonce je Aufruf. Passphrase-Wechsel wrappt nur den DEK neu (Daten unberührt).
- **Tests:** Host-Unit-Tests (`test/crypto/crypto_test.dart`) überspringen SAUBER, wenn libsodium am
  Host nicht lädt (wie das PowerSync-Repo) — bestätigt: lädt am Windows-Host NICHT. 291 Host-Tests
  grün + 4 Crypto übersprungen; `flutter analyze` sauber.
- **Geräte-Verifikation ✅** (`integration_test/crypto_real_test.dart` auf R3CN910C7ZK/arm64,
  2026-07-14): `.so` lädt, Round-trip + frische Nonce + Manipulation-wirft, Passphrase-Wechsel (nur
  DEK re-wrap, alte Daten lesbar, alte Passphrase sperrt aus), Recovery entsperrt denselben DEK —
  **alle grün**. Gemessen: **Argon2id MODERATE createVault≈701 ms · unlock≈681 ms** (interaktiver
  Unlock ok; auf dem schwächeren Floor-Gerät ggf. nachmessen — `KdfParams`-Override im `SodiumKeyManager`).

## AP-2 — E2EE-Grenze (2026-07-14, ✅ isoliert gebaut · noch nicht live)

`EncryptedJournalRepository` ([lib/data/repository/encrypted_journal_repository.dart](../../lib/data/repository/encrypted_journal_repository.dart))
— ein **Decorator** um ein beliebiges `JournalRepository`, der Inhalt beim Schreiben ver- und beim
Lesen entschlüsselt; Domain-Modelle bleiben nach außen Klartext, die Persistenz/der Server sieht nur
Chiffrat.
- **Verschlüsselt:** `recordings.rawTranscript/cleanedText/summary[].text`, `statements.text`,
  `tasks.text`. **Klartext (Metadaten):** id/user_id/Zeitstempel/status/language/category_id/
  subcategory/confidence/order_index. **Kategorien bleiben Klartext** (App-Config; `description` =
  Classifier-Prototyp, den `seedDefaultCategories` in SQL vergleicht — Verschlüsselung bräche das;
  Kategorie-Sensibilität ist offene Entscheidung, Implementierung §11).
- **Schema-Präfix `enc:v1:`** vor dem Chiffrat → **tolerantes Lesen**: Werte ohne Präfix = Alt-Klartext
  werden unverändert durchgereicht (additive Live-Migration später).
- **Isoliert:** noch NICHT in `providers.dart` verdrahtet — App läuft weiter auf dem Klartext-Repo
  (SQLCipher schützt at-rest). Live-Flip + Bestands-Migration Klartext→Chiffrat kommt mit AP-4
  (zusammen mit Vault/Unlock). `TODO(ap4)` im Repo vermerkt.
- **Tests:** `test/repository/encrypted_repository_test.dart` (8) über In-Memory-Repo + reversiblem
  `FakeContentCipher` (libsodium lädt am Host nicht; echte Krypto ist AP-1-geräteverifiziert): Chiffrat
  at-rest, Round-trip, `user_id`-Filter + `category_id`-Aggregation intakt, Alt-Klartext lesbar,
  Kategorien Klartext. **299 Host-Tests grün** (+4 Crypto skip); `flutter analyze` sauber.

## Markdown-Export (AP-7-Rest, 2026-07-14, Build `.44`) — Edit-Modus komplett

Detail → Bereinigt-Tab → „Markdown" → **„Markdown teilen"** exportiert den Eintrag als `.md` über
das System-Teilen-Sheet (`share_plus`; Datei `disponere-<datum>.md`). Neben dem schon vorhandenen
„Markdown kopieren". Verdrahtung über einen Riverpod-Seam `markdownShareProvider`
([lib/core/share/markdown_share.dart](../../lib/core/share/markdown_share.dart)) → host-testbar ohne
Plattform-Kanal. 1 neuer Widget-Test (Sharer bekommt Markdown + `.md`-Name), +1 ARB-Key
`shareMarkdown` in allen 6 Sprachen. **300 Host-Tests grün.** **Am Gerät bestätigt** (Build `.44`,
2026-07-14: Teilen-Sheet öffnet mit der `.md`). Edit-Modus damit final abgeschlossen.

## Ladeprozess minimieren (2026-07-15) — Design `Ladeprozess Minimieren.dc.html`

Der volle Ladeschirm (Transkribieren → Bereinigen → Sortieren → Zusammenfassen) lässt sich jetzt
wegtippen („Minimieren"), während die Pipeline im Hintergrund weiterläuft — bisher blockierte
`ProcessingScreen` die Navigation vollständig (im Code als `TODO(perf)` vermerkt).
- **Fortschritt lebt jetzt in `activeJobProvider`** ([lib/core/di/active_job_provider.dart](../../lib/core/di/active_job_provider.dart),
  `ActiveJob`/`ActiveJobController`) statt im `State` von `ProcessingScreen` — überlebt daher
  `Navigator.pop`. `ProcessingScreen` ist nur noch seine Anzeige (plus ein synchroner Schritt-0-
  Fallback fürs allererste Frame, bevor der Provider seedet).
  `ResultScreen` bekommt denselben Minimieren-Button im Header; Speichern/Speichern & bearbeiten/
  Verwerfen räumen den Job danach ab (`.clear()`).
- **Job-Karte** (`JobCard` in [journal_screen.dart](../../lib/features/journal/journal_screen.dart)) ersetzt
  in Home den „Zuletzt"-Slot und erscheint im Journal oben unter „Gerade eben" — Spinner + Stufenname
  während der Verarbeitung, Haken + „Fertig · Bereit zur Ansicht" danach; Tippen öffnet den
  Ladeschirm (läuft noch) bzw. direkt das Ergebnis (fertig).
  `journalEntriesProvider` filtert dabei jetzt auf `status == done` — das Rohtranskript wird zwar
  sofort persistiert (Pipeline-Kontrakt), soll aber erst als Eintrag erscheinen, wenn die Pipeline
  durchgelaufen ist (vorher unsichtbar, weil `ProcessingScreen` die Navigation blockierte; jetzt
  durch Minimieren real erreichbar).
- **Nicht abgedeckt (TODO im Code):** ein zweiter Job während einer noch läuft (z. B. Aufnahme
  starten, obwohl eine minimierte noch verarbeitet) wird nicht eingereiht — der neue Start ersetzt
  den alten stillschweigend; die alte Pipeline bricht beim Abbruch der Subscription ab (Rohtranskript
  bleibt als Datenleiche in der DB, taucht aber wegen des Status-Filters nirgends auf).
- **Visueller Abgleich gegen das Mockup** (Golden-Screenshots mit echter `HankenGrotesk`-Schrift,
  danach wieder entfernt — kein Teil der Suite) deckte zwei echte Bugs auf, beide gefixt:
  (1) `_ResultHeader` überlief bei realistischem Datum, weil der Minimieren-Button der Zeile Platz
  wegnahm — jetzt bleibt „NEUER EINTRAG" (kurz, konstant) immer voll sichtbar, das variable Datum
  weicht mit Ellipsis aus (`Flexible`, richtige Priorität). (2) **Der eigentliche Kern-Bug:**
  `ProcessingScreen._start()` hatte noch einen `mounted`-Guard aus der alten Architektur — minimierte
  der Nutzer INNERHALB des 400-ms-Anlauf-Delays, brach der Start lautlos ab, die Aufnahme ging
  komplett verloren (nie transkribiert, nie gespeichert). Fix: die `ActiveJobController`-Referenz wird
  synchron in `initState` gesichert und der Start hängt nicht mehr am Mounted-Status. Zusätzlich fing
  ein `_minimized`-Flag ab, dass `ref.listen` während der Pop-Exit-Transition (Element bleibt
  gemountet, bis die Animation fertig ist) noch einmal feuert und den bereits verlassenen Screen per
  `pushReplacement` auf ResultScreen umzulenken versucht. `allLocalHint` bekam dabei den vollen
  Mockup-Text („… du kannst währenddessen weitermachen.") in allen 6 Sprachen.
- **Tests:** `test/features/minimize_test.dart` (neu, 2 Tests) — deckt genau den Kern-Bug oben ab
  (Minimieren vor dem Anlauf-Delay lässt die Pipeline trotzdem bis `PipelineDone` durchlaufen) sowie
  den `journalEntriesProvider`-Status-Filter. Bestehender `test/features/typing_test.dart`-Flow
  (Tippen → ProcessingScreen → ResultScreen) unverändert grün. **303 Host-Tests grün** (+4 Crypto
  Skip). 5 neue ARB-Keys in allen 6 Sprachen (`minimizeAction`, `jobDoneTitle`, `jobDoneSubtitle`,
  `jobActiveSubtitle`, `justNowLabel`) + `allLocalHint`-Copy-Update.
- **Geräte-Befund `.45` (2026-07-16): Doppel-Eintrag im Journal.** Eine fertig verarbeitete Aufnahme
  stand doppelt da — einmal als Job-Karte („Fertig · Bereit zur Ansicht"), einmal als normaler
  Listeneintrag. Ursache: die Pipeline setzt `status=done` bereits automatisch beim Abschluss
  (kein echter „Speichern"-Schritt dahinter, das war schon vor „Minimieren" so — nur sichtbar
  wurde es erst jetzt, weil man währenddessen navigieren kann). Der reine Status-Filter in
  `journalEntriesProvider` reichte darum nicht. **Fix:** zusätzlich blendet der Provider die
  Aufnahme des GERADE AKTIVEN Jobs aus (`activeJobProvider.select((j) => j?.recordingId)`) — aus
  Nutzersicht ist ein Eintrag erst „richtig" da, wenn im Ergebnis-Screen „Speichern"/„Speichern &
  bearbeiten" getippt wurde (räumt den Job über `.clear()` ab); bis dahin bleibt er exklusiv die
  Job-Karte, unabhängig vom technischen DB-Status. „Verworfen" entfernt den Eintrag ohnehin
  komplett (unverändert). Test: `minimize_test.dart` (3. Test). **Build `.46`.**
- **Geräte-Befund `.46` (2026-07-16): zweite Aufnahme überschrieb die erste → jetzt QUEUE (`.47`).**
  Startete man eine neue Aufnahme, während eine minimierte noch verarbeitet wurde, ersetzte der neue
  Job den alten stillschweigend (das war der bewusst offengelassene TODO-Punkt). **Entscheidung:
  Warteschlange, keine Parallelverarbeitung** — zwei volle Pipelines gleichzeitig (Whisper + Qwen +
  e5 doppelt, STT auf Main-Isolate) wären fürs Mittelklasse-Floor-Gerät zu viel Last. Umbau
  `ActiveJobController` von einem einzelnen `ActiveJob?` auf eine **`List<ActiveJob>` + `JobStatus`
  (queued/running/done/error)**: es läuft stets nur EIN Job, weitere warten (`queued`) und starten
  automatisch, sobald der laufende fertig ist (`onDone` → `_startNextIfIdle`). Aufnehmen bleibt
  jederzeit möglich. UI: `JobCard` kennt jetzt auch „Wartet …" (queued, Uhr-Icon) und einen
  Fehler-Zustand; **Journal** listet alle aktiven Jobs unter „Gerade eben" (neueste zuerst), **Home**
  zeigt den neuesten. `ProcessingScreen`/`ResultScreen` sind jetzt jobId-basiert (`enqueue` gibt die
  ID zurück; Karten-Tap öffnet genau seinen Job). `journalEntriesProvider` blendet die recordingIds
  **aller** aktiven Jobs aus (nicht nur eines). **Zwei subtile Bugs dabei gefixt:** (1) Riverpod
  verbietet Provider-Mutation in `initState` → `enqueue` läuft jetzt im Post-Frame-Callback (feuert
  noch im selben Frame, kein Datenverlust); (2) die synchrone `enqueue`-Benachrichtigung feuerte
  `ProcessingScreen`s `ref.listen` VOR `setState(_jobId=…)` → Screen schloss sich fälschlich selbst
  (Guard: Listener ignoriert Änderungen, solange `_jobId` noch nicht adoptiert ist). Tests:
  `minimize_test.dart` (4. Test: zwei Aufnahmen nacheinander, beide persistiert — keine geht
  verloren). 3 neue ARB-Keys × 6 Sprachen (`jobQueuedTitle`, `jobQueuedSubtitle`, `jobErrorSubtitle`).
  **305 Host-Tests grün.** **Build `.47`.**
- **Noch offen:** Geräte-Test von `.47` steht aus.

## Journal-Mehrfachauswahl (2026-07-16, Build `.48`)

Langdruck auf eine Notiz in der Journal-Liste startet einen Auswahl-Modus (Nutzerwunsch). Aktionen
per Nachfrage festgelegt: **Löschen** + **Als Markdown teilen** (Umkategorisieren bewusst ausgelassen —
semantisch heikel bei mehreren Kategorie-Statements pro Eintrag, gehört in den Einzel-Bearbeiten-Modus).
- **UX:** Langdruck → Auswahl-Modus; die Kopfzeile wird zu „N ausgewählt" + `X` (schließen) + „Alle
  auswählen"/„Auswahl aufheben"; Karten zeigen einen Auswahl-Kreis (leer/Haken) + Akzent-Rahmen;
  weiteres Tippen toggelt. Unten eine Aktionsleiste **Teilen · Löschen** (bei 0 Auswahl ausgegraut).
  Such-/Filterzeilen und die „Gerade eben"-Jobkarten sind im Auswahl-Modus ausgeblendet.
- **Löschen:** Bestätigungsdialog („N Notizen löschen?") → `repo.deleteRecording` je Eintrag → Modus
  verlassen. **Teilen:** alle gewählten Einträge via `buildEntryMarkdown` (bestehender Export) zu EINER
  `.md` (getrennt mit `---`), über `markdownShareProvider` (System-Teilen-Sheet).
- **Zustand als Provider** (`journalSelectionProvider`, `Set<String>?`), nicht lokaler State — damit der
  **Shell-`PopScope`** den Android-Zurück abfangen und erst nur die Auswahl verlassen kann (Muster wie
  `tasksOpenListProvider`; sonst würde derselbe Back-Gesture zusätzlich den Tab wechseln). Immer neue
  Sets zuweisen (Identität ändert sich → Provider rebuildet).
- **Tests:** `journal_selection_test.dart` (3): Langdruck→Tap→Sammel-Löschen (gegen In-Memory-Repo),
  Alle auswählen→Teilen (injizierter Sharer, prüft dass alle Einträge im Markdown landen), X verlässt
  den Modus. `JournalEntryCard` bekam optionale Auswahl-Parameter (Default aus → Home „Zuletzt"
  unverändert). 3 neue ARB-Keys × 6 Sprachen (`selectedCount`, `selectAll`/`clearSelection`,
  `selectionShare`/`selectionDelete`, `deleteSelectedTitle`/`deleteSelectedBody`). **308 Host-Tests grün.**
- **Press-Feedback (`.49`→`.50`, Nutzerwunsch):** Erst nur an der Journal-Karte (`.49`); auf Feedback
  („auf Home sichtbar, in der Liste weniger; auch beim normalen Tap fehlt es; generell auf Buttons")
  zu einem **geteilten `PressableScale`** ([lib/core/widgets/pressable_scale.dart](../../lib/core/widgets/pressable_scale.dart))
  verallgemeinert: Kind schrumpft beim Drücken (0.97, 110 ms), federt zurück — Tap UND Langdruck.
  **Wichtig:** nutzt rohe Pointer-Events (`Listener`) statt `GestureDetector.onTapDown`, damit das
  Feedback AUCH in scrollenden Listen SOFORT erscheint (in der `ListView` verzögert onTapDown durch
  die Scroll-Unterscheidung → genau der „in der Liste weniger sichtbar"-Effekt); ein Scroll (Pointer >
  `kTouchSlop`) löst das Feedback wieder. Angewandt: Journal-Karten/`JobCard`/Auswahl-Aktionsleiste,
  **Aufgaben** (Listen-Karten, +, Neu, Speichern/Löschen, Kategorie-Pills), **Ergebnis** (Speichern/
  Speichern&bearbeiten/Verwerfen, Minimieren), **Home** (Mic-Taste, Fan Tippen/Scannen, Beschränken-
  Pill), **Verarbeiten**-Minimieren, **Tippen**-Absenden.
- **Aufgabe erledigen/zurückholen sichtbar (`.50`, Nutzerwunsch):** `_TaskRow` ist jetzt StatefulWidget
  — beim Antippen der Checkbox zeigt die Zeile SOFORT den neuen Zustand (Häkchen poppt via
  `AnimatedScale`, Text durchgestrichen) + Haptik (`selectionClick`), federt ein und blendet aus
  (`AnimatedOpacity`/`AnimatedScale`, 240 ms); **erst NACH** der Animation (`onEnd`) läuft `setTaskDone`
  (Persistenz), das die Zeile in den anderen Abschnitt (Offen/Erledigt) verschiebt. Gilt für beide
  Richtungen. Bestehender `tasks_test.dart` deckt den Toggle-durch-Animation-Pfad ab (pumpAndSettle) →
  grün. **Noch NICHT mit Press-Feedback:** Einstellungen, Detail-Screen, Kategorie-Editor,
  Aufnahme-Screen, diverse Dialoge (Folge-Runde bei Bedarf). **308 Host-Tests grün.**
- **Feinschliff Interaktion (`.51`, Nutzerfeedback nach `.50`):**
  - **Press-Feedback jetzt wirklich app-weit:** zusätzlich Detail-Screen (Zurück/Löschen/Bearbeiten,
    Tabs, Markdown-Chips), Einstellungen (Zeilen/Zurück/FAQ/Kategorie-Zeilen/Dashed-Button),
    Kategorie-Editor (Farb-Swatches/Unterkategorien/Speichern/Löschen), Sprache, Erscheinungsbild
    (Theme-Kacheln/Akzent-Swatches), Aufnahme (Abbrechen/Stopp/Pause), Onboarding, Bestätigungs-
    Dialoge, Journal-Filter-Chips/Zeit-Pills, Aufgaben-Segmente. Aktiv-Zustände von Chips/Tabs/
    Sprachzeilen wechseln jetzt per `AnimatedContainer` statt hart.
  - **Haptik** beim Antippen einer Aufgabe (öffnet Bearbeiten) und beim Detail-Bearbeiten/Fertig.
  - **Markdown-Schalter** (`_SubToggle`): statische `TextDecoration.underline` ersetzt durch eine
    eigene Unterstreichung, die beim Umschalten aus der Mitte herauswächst. **Gotcha:**
    `CrossAxisAlignment.stretch` braucht eine begrenzte Breite — in der Row war sie unendlich
    (Absturz „BoxConstraints forces an infinite width", von den Detail-Tests gefangen) → `IntrinsicWidth`.
  - **Kategorie-Tags im Detail:** farbige Tap-Welle (Material-Ink in der Tag-Farbe, auf die Pill
    geclippt) — analog zur Nav-Leiste; der bestehende Auswahl-Puls bleibt.
  - **Ruhigere Übergänge:** Journal-Suche blendet die Trefferliste über (`AnimatedSwitcher`, Key =
    Treffer-IDs → nur bei echter Ergebnis-Änderung, nicht pro Tastendruck; Auswahl-Toggles/Job-
    Updates bleiben an Ort und Stelle inkl. Scroll-Position). Auswahl-Kopfzeile blendet + resized
    (`AnimatedSwitcher` + `AnimatedSize`), Aktionsleiste wächst mit. **Bewusst NICHT
    `AnimatedCrossFade`:** das hält beide Kopfzeilen dauerhaft im Baum — die unsichtbare (Opacity 0
    hit-testet weiter!) läge über der sichtbaren und könnte deren Taps abfangen.
- **Geräte-Befunde `.51` → Fixes in `.52`:**
  - **🐛 Aufgaben-Anlegen war KAPUTT (alter AP-0-Rest, nicht aus dieser Runde):**
    `_TaskEditSheet._save` schrieb `userId: t?.userId ?? 'local'` — den harten Phase-1-Platzhalter.
    Seit AP-0 filtert `tasksProvider` aber auf die stabile User-ID (UUID) → neu angelegte Aufgaben
    wurden gespeichert, waren aber **nie sichtbar**. Fix: `ref.read(currentUserIdProvider)`.
    **Warum kein Test das fing:** `currentUserIdProvider` defaultet im Test auf `kLegacyLocalUserId`
    (`'local'`), damit die Fixtures passen — 'local' == 'local' → grün. Neuer Regressionstest
    (`tasks_test.dart`) überschreibt den Provider mit einer ECHTEN ID und prüft `saved.userId`.
    Das war der letzte verbliebene `'local'`-Schreibpfad im `lib/` (per Grep verifiziert).
  - **Tab-/Segment-Wechsel wirkte träge, „Schatten am letzten Feld":** die in `.51` ergänzte
    `AnimatedContainer`-Blende ließ die Markierung der ZULETZT gewählten Lasche 180 ms nachleuchten.
    Aktiv-Zustand wechselt wieder **sofort** (Detail-Tabs, Ergebnis-Tabs, Aufgaben-Segmente,
    Filter-Chips, Zeit-Pills, Sprachzeilen); nur der PRESS animiert.
  - **Markdown-Unterstreichung ging nicht:** zwei Sackgassen — `AnimatedContainer.transform`
    (Matrix4Tween **zerlegt** die Matrix; Skalierung auf 0 ist singulär) und dann
    `IntrinsicWidth` + `FractionallySizedBox` (dessen intrinsische Breite **teilt durch den
    widthFactor** → bei 0 unendlich → Layout-Assertion, von den Detail-Tests gefangen).
    Jetzt: `Stack` — der Text bestimmt die Breite, der Balken liegt positioniert darunter und
    wächst per `AnimatedFractionallySizedBox` aus der Mitte (im `Positioned` fragt niemand Intrinsics).
  - **Press-Feedback konnte hängenbleiben:** wird ein Button mitten im Druck deaktiviert,
    verschwand der `Listener` → Pointer-Up kam nie an. `didUpdateWidget` löst den Druck jetzt.
  - **Detail: Kategorie-Auswahl an den Bereinigt-Tab gekoppelt** (Nutzerwunsch): Tag antippen
    außerhalb von „Bereinigt" springt dorthin (der Pinsel wirkt nur dort); den Tab verlassen hebt
    die Auswahl (Hervorhebung/Pinsel) auf, statt einen unsichtbar „aktiven" Tag zurückzulassen.
    2 neue Tests. **311 Host-Tests grün.**
  - **`.53` Nachtrag (gleicher Grund, zweiter Pfad):** auch **„+ Kategorie"** (`_addDraftTag`)
    springt jetzt auf „Bereinigt" — die frisch hinzugefügte Kategorie wird sofort zum Pinsel, war
    aus dem Zusammenfassungs-Tab heraus also im falschen Fenster ausgewählt. +1 Test (**312 grün**).
- **Noch offen:** Geräte-Test von `.48`–`.53` steht aus.

## Notiz-Titel (2026-07-18, Build `.54`) — Design `Notiz-Titel Optionen.dc.html`

Jede Aufnahme bekommt einen kurzen **automatischen Titel** (LLM), sichtbar auf der Journal-Karte
und im Detail-Kopf, editierbar, und als `#`-Überschrift im Markdown-Export. Design: bewusst
zurückhaltend (ein Auto-Titel liegt bei offenem Inhalt öfter daneben, soll nicht wie eine feste
Tatsache wirken) — finale Lösung aus dem Design-Projekt = „1a ohne Pill + 1c/2a".
- **Pipeline-Schritt** (`CleanupService.title`, `GemmaCleanupService`): läuft nach der Summary unter
  der bestehenden Stufe „Zusammenfassen" (keine neue `PipelineStage`). Eingabe = die verdichteten
  Summary-Bullets (klein → beste Chance fürs 1.5B), sonst der Anfang des bereinigten Texts. Prompt
  `titlePrompt` (Klartext-Antwort, 3–6 Wörter, Zielsprache, nichts erfinden) in **allen 6 Sprachen**.
  **Fail-soft + LEISE:** schlägt der Schritt fehl, bleibt `title` null → die UI blendet die Zeile aus
  (bewusst KEIN Fehlerzustand, kein „Unbenannt").
- **Guard `acceptTitle`** (statisch, host-getestet wie `acceptSummary`): strippt Verpackung
  (führendes `#`/„Titel:"-Label/Anführungszeichen/Schluss-Punkt), nimmt nur die erste Zeile,
  repariert Mojibake; verwirft (⇒ null) bei >60 Zeichen · >10 Wörtern · CJK/Fremdsprache
  (`looksLikeLanguage`) · JSON-Optik · **Echo** (kein geteiltes Inhaltswort mit der Quelle → das
  1.5B hat das Few-Shot-Beispiel abgeschrieben, gleiche Logik wie `relateOrFallback`).
- **Datenmodell:** `recordings.title` + `title_confirmed` (additiv, Altbestand NULL = kein
  Titel/unbestätigt; keine Migration). `Recording.title/titleConfirmed`, Repo-Mapper + INSERT,
  **E2EE-Decorator** verschlüsselt `title` (inhaltstragend), `titleConfirmed` bleibt Klartext.
- **UI:** Journal-Karte = gedämpfte kursive Zeile zwischen Kopf und Vorschau (immer kursiv, nicht
  antippbar, leer ⇒ verborgen; erscheint via geteilte `JournalEntryCard` auch auf Home). Detail-Kopf
  = leise Zeile über dem Datum, **unbestätigt kursiv `text3`, bestätigt normal `text2`, kein Badge**.
  Tap → Inline-`TextField` (`_EntryTitle`) → Commit setzt `titleConfirmed`; leer ⇒ `''` ⇒ Zeile weg.
  Bearbeiten-Modus: ↻-Icon (`_TitleRegenIcon`) generiert neu → unbestätigter Draft-Vorschlag, erst
  „Fertig" speichert. Body-Edit fasst `titleConfirmed` nicht an.
- **Markdown:** `# <Titel>` statt „# Eintrag" (Fallback bleibt), Dateiname `entryExportFileName` mit
  Titel-Slug (`disponere-<datum>-<slug>.md`, max 40, sonst nur Datum). 1 ARB-Key `entryTitleLabel` ×6.
- **Tests:** `title_guard_test.dart` (14), Titel-Assertions in entry_markdown/pipeline/encrypted+
  powersync-Repo/journal_card/detail_edit + `titlePrompt`-Check über alle 6 Configs. **339 Host-Tests
  grün** (+4 Crypto Skip); `flutter analyze` sauber.
- **Geräte-Befund `.54` → Fix `.55`:** (1) Titel-Regeneration im Bearbeiten-Modus warf bei
  Guard-Reject eine ROTE „fehlgeschlagen: Titel unbrauchbar"-Meldung — laut Design ist ein
  Titel-Fehlschlag aber KEIN Error-State → jetzt nur ein leiser neutraler Hinweis (`titleRegenFailed`
  ×6), alter Titel bleibt. (2) Titel kam „manchmal" durch, sonst stand „Eintrag": der Echo-Guard
  („Titel muss ein Inhaltswort mit der Quelle teilen") lehnte legitime ABSTRAHIERENDE Titel
  („Stressiger Arbeitstag") ab → `title=null` → Markdown/Anzeige-Fallback „Eintrag". Ersetzt durch
  einen gezielten Check: nur der **exakte Few-Shot-Beispieltitel** wird abgelehnt (`titleExample` pro
  Sprache), abstrahierende Titel kommen durch. **Bestandseinträge ohne Titel bleiben „Eintrag" bis zur
  manuellen Neu-Generierung** (der Pipeline-Schritt lief nur beim Anlegen).
- **Geräte-Befund `.55` → Fix `.56`:** (1) „Kein Titel trotz viel Text" — der Guard verwarf zu
  lange 1.5B-Ausgaben KOMPLETT (>60 Zeichen/>10 Wörter); jetzt wird stattdessen **gekürzt**. (2)
  **Dopplungen** — Guard fasst doppelte Komma-Klauseln + Wort-Wiederholungen zusammen (`_dedupeTitle`),
  Titel-Input auf die **ersten 3 Bullets** begrenzt. (3) Titel jetzt AUCH im **Ergebnis-Screen** direkt
  nach der Aufnahme (unter „NEUER EINTRAG", kursiv/gedimmt). `[GemmaTitle]`-Verbose-Logging.
- **Geräte-Log `.56` → Qualitäts-Fix `.58`:** Das `[GemmaTitle]`-Log zeigte das echte 1.5B-Verhalten:
  gute Titel möglich („Brutally effective kettlebell complex"), aber oft (a) **Aufzählung** des Inhalts
  („Feet straight, knees bent, hips back, …"), (b) **„Notiz:"-Echo** (Modell vervollständigt die
  Vorlage), (c) bei kurzem/leerem Input **Prompt-Anweisung als Titel** („3 bis 6 Wörter, sachlich, …").
  Fixes: **Prompt** (6 Sprachen) „Fasse das HAUPTTHEMA in EINER Phrase zusammen — zähle NICHT auf" +
  abschließender **„Antwort:"-Primer** (Few-Shot-Completion gegen das Label-Echo); **Kürzung** füllt
  bei zu kurzer erster Klausel weitere bis ~7 Wörter auf (statt nur „Feet straight"); neuer
  **Prompt-Echo-Guard** (Titel, der wörtlich im Prompt-Text steckt → verworfen → Zeile leer statt
  Müll). Titel ist **pro Notiz-Sprache** (`recordings.language`), nicht UI-Sprache — de-Notiz →
  de-Prompt/-Guard, en-Notiz → en. **Altbestand:** unter `.56` gespeicherte Müll-Titel (z. B. „3 bis
  6 Wörter") bleiben, bis die Notiz per ↻/Löschen neu betitelt wird (Titel wird nur beim Anlegen erzeugt).
- **345 Host-Tests grün** (+4 Crypto Skip), `flutter analyze` sauber.
- **Noch offen:** Geräte-Beobachtung von `.58` (ob Aufzählung/Echo seltener werden — 1.5B-Titelqualität
  ist geräte-/nichtdeterministisch, nur am Gerät prüfbar).

## Bug-Fix: Job-Sprache lief live statt eingefroren (2026-07-18, Build `.59`)

**Nutzer-Befund:** ändert man die App-Sprache, während eine Aufnahme/Notiz minimiert im Hintergrund
(`activeJobProvider`) verarbeitet wird oder noch in der Queue wartet, kommt am Ende "fast nichts mehr
raus". **Ursache:** `RecordingScreen`/`TypingScreen` fingen die Sprache zwar korrekt beim Start ein
(`_language`), gaben sie aber nie an `ProcessingScreen`/`enqueue` weiter — `ActiveJobController._run()`
las stattdessen `_ref.read(languageProvider)` **live im Moment des Job-Starts**. Lief ein Job
minimiert/queued weiter, während der Nutzer in den Einstellungen die Sprache wechselte, transkribierte
Whisper mit dem FALSCHEN Sprach-Flag und Cleanup/Summary/Titel-Guards (`looksLikeLanguage` etc.)
verwarfen den Großteil der Ausgabe.
- **Fix:** `ActiveJob` bekommt ein neues `language`-Feld, beim `enqueue()` fest verdrahtet (aus
  `RecordingScreen._language`/neu `TypingScreen._language`, sonst Fallback `ref.read(languageProvider)`
  in `ProcessingScreen`). `_run()` nutzt `job.language` statt live nachzulesen — ein späterer
  Sprachwechsel kann einen bereits gestarteten/wartenden Job nicht mehr beeinflussen.
  `TypingScreen` wurde dafür zu `ConsumerStatefulWidget` (fing bisher gar keine Sprache ein).
- **Test:** `minimize_test.dart` (neuer Test) — Job mit `language:'en'` einreihen, Sprache auf `'de'`
  wechseln während der Job läuft, prüft dass `FakeCleanupService.lastCleanLanguage == 'en'` bleibt.
  Gegen den alten Code (`_ref.read(languageProvider)` statt `job.language`) verifiziert rot.
- **Offener Nebenpunkt (nicht umgesetzt, siehe [Mehrsprachigkeit_Plan.md § Offene Entscheidungen](Mehrsprachigkeit_Plan.md)):**
  Nutzerwunsch, den Sprach-Fallback (aktuell überall `'de'`) generell auf Englisch umzustellen —
  `TODO(phase3)`, größerer Umbau, dort festgehalten statt hier umgesetzt.
- **346 Host-Tests grün** (+4 Crypto Skip), `flutter analyze` sauber.
- **Noch offen:** Geräte-Test.

## Mehrsprachiger Geräte-Test 2026-07-11 (Build `.38`) — Befund & Fixe

Gleicher Text in 6 Sprachen aufgenommen, Logs analysiert:
- **Roh-Transkript (Whisper) in JEDER Sprache perfekt** (null Zeichenfehler). Cleanup/Summary/Kategorien
  in allen Sprachen brauchbar; native Klassifikation wirkt (Kategorien werden vergeben).
- **Zeichenfehler behoben:** Qwen reichte bei Akzenten byte-level-BPE-Platzhalter durch (í→ÃŃ, ß→ÃŁ,
  È→ÃĪ; teils Latin-1 é→Ã©). `fixMojibake` deckte nur de-Umlaute → jetzt **alle Latin-Akzente**
  (generiert+verifiziert, gemischter Text bleibt heil).
- **Aufgaben-Parser gehärtet:** ES/IT/FR-Task-Extraktion schlug fehl („kein JSON-Array") — das 1.5B-Qwen
  gab Prosa/bare Zahlen statt `[…]`. der damalige Parser akzeptierte auch bare Zahlen (in `.41` dann ganz durch die Hybrid-Erkennung ersetzt). **Rest-Grenze:**
  liefert das Modell reine Prosa, gibt es weiter 0 Aufgaben; EN neigt zu Über-Selektion (1 von 2 Tasks
  unpassend). Non-de-Task-Qualität bleibt geräte-abhängig (`TODO(phase3)` Prompt-Tuning).
- **Offen — Geschwindigkeit (eigenes Thema):** lange Einträge dauern 3–4,5 min. Transkribieren 2–3 min
  **und** Bereinigen 2–4 min. Nutzer-Idee „Roh-STT via Live-Transkript überspringen" ist real (~40 %),
  aber Architektur-Umbau mit Qualitäts-Risiko (Live committet bei Dauerreden an 8-s-Kappung → Bruchstellen);
  **größerer Hebel wäre das Bereinigen.** Braucht einen eigenen Plan + Geräte-A/B.

## Update Build `.39`/`.40`/`.41`/`.42` (2026-07-12)

- **Aufgaben: LLM für ALLE Sprachen** (inkl. Deutsch). Der gleiche Text ergab de=1 Aufgabe (Regex),
  EN/ES=3 (LLM) — die Regex unterschätzt. Deutsch nutzt jetzt auch `extractTasks`; die Regex ist
  deaktiviert (`autoTasks:false`), bleibt für Rollback bis zur Geräte-Bestätigung (dann löschen).
- **`.41` Aufgaben-Erkennung ist jetzt HYBRID:** deterministischer Intent-Marker-Vorfilter je
  Sprache (`LanguageConfig.taskMarkers` minus `taskExcludeMarkers`, hohe Recall) + LLM-ja/nein je
  Kandidat (`extractTasks`, Ausgabe 1/0). Löst die instabile Listen-Auswahl ab (verpasste am Gerät
  die Finanzen-Aufgabe). PC-Messung de 6/6 · es 3/3 Recall UND Precision (fängt die möchte-/
  einkaufen-Aufgabe, weist Vergangenheit/Redewendung/Wunsch ab); nur Kandidaten gehen an den LLM
  (spart Zeit). Verifizieren via `scratchpad/task_hybrid.py`.
- **Aufgaben-Tab-Navigation** (`tasksOpenListProvider`): Re-Tap auf den Tab in einer Kategorie führt
  zur Übersicht; Android-Zurück in einer Kategorie geht erst zur Übersicht, nicht auf Aufnehmen.
- **Kategorien non-de:** Nutzer-Entscheid = **native Per-Sprache-Kalibrierung (Phase 3)**. PC-Befund:
  die ES-Prototypen trennen kaum (Scores ~0,86, Trabajo *ties* den Sieger in 3/5 Sätzen) → Geräte-
  int8-Drift kippt alles auf Trabajo. Pivot-zu-Deutsch wurde erwogen und verworfen. TODO(phase3):
  Gold-Set + Prototyp-Nachschärfung + Margen-Sweep je Sprache (`scratchpad/es_investigate.py` als Start).

- **`.42` Kontrast-Fix:** primäre Aktions-Buttons ('Im Journal speichern', 'Fertig' im Bearbeiten-
  Modus, 'sortieren & speichern') nutzten `c.text` als Fill + `c.onAccent` als Label → auf hellen
  Themes (Hell/Papier/Ruhe/Tagesverlauf-Tag) dunkel auf dunkel. Label jetzt `c.bg` (auf dunklen no-op).
- **`.42` Aufräumen:** die überholte Listen-Auswahl (`parseTaskIndices`, `taskPrompt`) entfernt; die
  de-Regex (`task_extraction.dart`/`autoTasks`) als vestigialer Rollback mit `TODO(phase3)` markiert.
- **Aufzählungs-Split (Ansatz A) = eigener Branch (offen):** eine Aufzählung mit gemischten Kategorien
  ('einkaufen, Wäsche waschen und Stromrechnung bezahlen') soll bei der SEGMENTIERUNG feiner getrennt
  werden, damit Klassifikation/Färbung/Aufgaben jedes Item einzeln behandeln (LLM-Split verworfen: das
  1.5B erfindet). `TODO(phase3)` in `text_utils.splitSentences`.

## Bekannte Lücken / Baustellen (weiterhin offen)

- **Cleanup-Qualität hat keinen Auto-Test** — `integration_test/pipeline_real_test.dart` ist `SKIP`
  (flutter_gemma läuft nicht im Harness). Prüfwege: `scratchpad/cleanup_probe.py` (Ollama-Proxy) +
  Gerätetest per `adb logcat`.
- **Transkription auf Main-Isolate** — betrifft nur den e5-Classifier (STT läuft im Worker-Isolate).
  Relevant für die gegateten Live-Kategorien (s.u.); Classifier-in-Isolate ist als `TODO(phase2)` vermerkt.
- **Live-Transkript** — ✅ **am Gerät abgenommen** (Build `2026-07-10.35`): Pseudo-Live, chunked
  Whisper im STT-Worker, **Silence-segmentiert** (committet nur an Sprechpausen via RMS-VAD
  `SilenceTracker`, `_maxPhraseBytes`-Kappung ~8 s), ein Decode/Tick, Halluzinations-Guards (kurze/
  stille Puffer nicht dekodieren), Vorschau wegwerfbar (nicht persistiert). Latenz-Tuning:
  `numThreads 2→4`, Kappung 20→8 s, Schwelle 0,08→0,10/300 ms. **Grenze bewusst akzeptiert:** nie
  „sofort" wie Streaming-Tastaturen — Whisper ist ~0,6× Echtzeit + nicht streaming. Echtes
  Wort-für-Wort bräuchte ein **Streaming-Transducer** (sherpa `OnlineRecognizer`) als 2. Modell —
  zurückgestellt (Lizenz/Pro-Sprache, CLAUDE.md-Entscheidung). Live-Kategorie-Chips optional/gegatet
  (`DISPONERE_LIVE_CATEGORIES`, Default AUS — e5 läuft auf Main).
- **`cleanupOldModels()` ist best-effort** — bei stillem Fehlschlag alte Modell-Dateien manuell (App-Deinstall).
- **Klassifikator-Rest-Grenze** — mehrdeutige Einzelsätze kippen am Gerät durch int8-Drift knapp
  daneben; nicht schwellbar, Korrektur via Edit-Modus (siehe [Übergabe](Uebergabe_Phase2.md) §4).
- **Mehrsprachige Pipeline stabilisiert** (Build `.37`, Branch `feature/pipeline-multilingual`):
  Klassifikation läuft **nativ pro Aufnahme-Sprache** (behebt die non-de-Über-Ablehnung; PC-Messung
  IT/ES/FR 0→100 %), Auto-Aufgaben **universell** (LLM-Schritt non-de, de=Regex bis validiert),
  **Sprach-Tests über alle 6 Configs** (286 grün). Details:
  [Mehrsprachigkeit_Plan §✅ Behoben](Mehrsprachigkeit_Plan.md). **Offen (Phase 3):**
  Feinkalibrierung je Sprache am Gerät (volles Gold-Set/Margen-Sweep, int8-Drift); Deutsch-Aufgaben
  auf LLM vereinheitlichen, sobald LLM ≥ Regex belegt; **Geräte-Test des Fix (IT tagebuch-artig +
  DE-Regression) steht aus**.
- **Diagnose-Logs geben Nutzerinhalt aus** — per `kVerboseLog` gegatet, **Default AUS** (sichere
  Produktions-Haltung). Zum Testen am Gerät explizit einschalten: `--dart-define=DISPONERE_VERBOSE=true`
  (unsere Release-Builds tun das).
