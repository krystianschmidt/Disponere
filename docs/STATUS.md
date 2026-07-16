# STATUS — lebender Arbeitsstand

> Der tägliche „wo stehen wir gerade"-Punkt. **Kurz halten (≤ 1 Bildschirm).**
> Am Ende jeder Session fortschreiben (Datum, Stand, nächster Schritt). Die
> ausführliche Historie/Übergabe steht in den Phasen-Snapshots, nicht hier.
> **Vollständiges Arbeitsprotokoll Phase 0/1** (jede Runde, verworfene Ansätze, Geräte-Befunde):
> [phase1/Verlauf_Phase1.md](phase1/Verlauf_Phase1.md).

**Letztes Update:** 2026-07-16 · **Phase 1 ✅ abgeschlossen & abgenommen** · **Phase 2 läuft**
**Basis-Build:** `2026-07-15.45` (noch nicht am Gerät getestet) · **303 Tests grün** (+4 Crypto Host-skip) · `flutter analyze` sauber · Gold 63/65 · Neutral 29/29

---

## Wo wir stehen

**Phase 1 (Lokaler MVP) ist am Gerät abgenommen** (Samsung, Android 12+, sechs QC-Runden).
Die Kette reden → transkribieren → bereinigen → sortieren → farbige Timeline läuft on-device,
verschlüsselt, offline. DoD-Checkliste komplett: [Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md) §3.

**Phase 2 läuft** — das Geräte-Unabhängige ist vorgezogen und steht: **Edit-Modus** (Text
editieren, Wort-/Passagen-Markierung pro Kategorie, Kategorie-Korrektur, Summary neu generieren),
**Aufgaben-Tab** (auto + manuell, „Zur Notiz"-Link), **Kategorien + Unterkategorien**,
Android-Zurück-Navigation, Wellenform aus echtem PCM-Pegel, **Live-Transkript** (Silence-
segmentiert, am Gerät abgenommen) und **Mehrsprachigkeit v1** (6 Sprachen de/en/es/fr/it/pt:
Settings-Auswahl steuert UI + Pipeline; [Plan/Details](phase2/Mehrsprachigkeit_Plan.md)).

**Vollständiger Stand + Reihenfolge des Offenen:** [phase2/Uebergabe_Phase2.md](phase2/Uebergabe_Phase2.md).

## Nächster Schritt

Phase-2-Kern läuft. **AP-0 ✅** (geräteverifiziert), **AP-1 Crypto-Layer ✅** (geräteverifiziert) und
**AP-2 E2EE-Grenze ✅ isoliert gebaut** (Decorator + Tests, noch nicht live) — Branch
`feature/user-identity`, s. Abschnitte unten. **AP-3 Backend ✅ geplant** (2026-07-14):
voll self-hosted · E-Mail Magic-Link · EU — Bauplan/DDL/Sync-Rules/Runbook in
[AP3-Backend-Plan.md](phase2/AP3-Backend-Plan.md). **Als Nächstes:** du provisionierst die EU-Infra
(Postgres + GoTrue + PostgREST + PowerSync, Docker; Runbook §3), ich baue die Repo-Artefakte
(`server/schema.sql`, `sync_rules.yaml`, Connector-Gerüst). Dann **AP-4** (`connect()` + E2EE-Decorator
live + Bestands-Migration Klartext→Chiffrat). **AP-4-Client-Gerüst vorgebaut** (2026-07-14, noch nicht
live): `SupabaseConnector` ([lib/data/sync/](../lib/data/sync/supabase_connector.dart)) + `SyncConfig`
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
- **Quelle:** `UserIdentityStore` ([lib/core/identity/user_identity.dart](../lib/core/identity/user_identity.dart))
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
  `migrateLocalUserId`. Details: [Implementierung §11](phase2/Implementierung_Phase2_MultiDevice-E2EE.md).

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

`EncryptedJournalRepository` ([lib/data/repository/encrypted_journal_repository.dart](../lib/data/repository/encrypted_journal_repository.dart))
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
([lib/core/share/markdown_share.dart](../lib/core/share/markdown_share.dart)) → host-testbar ohne
Plattform-Kanal. 1 neuer Widget-Test (Sharer bekommt Markdown + `.md`-Name), +1 ARB-Key
`shareMarkdown` in allen 6 Sprachen. **300 Host-Tests grün.** **Am Gerät bestätigt** (Build `.44`,
2026-07-14: Teilen-Sheet öffnet mit der `.md`). Edit-Modus damit final abgeschlossen.

## Ladeprozess minimieren (2026-07-15) — Design `Ladeprozess Minimieren.dc.html`

Der volle Ladeschirm (Transkribieren → Bereinigen → Sortieren → Zusammenfassen) lässt sich jetzt
wegtippen („Minimieren"), während die Pipeline im Hintergrund weiterläuft — bisher blockierte
`ProcessingScreen` die Navigation vollständig (im Code als `TODO(perf)` vermerkt).
- **Fortschritt lebt jetzt in `activeJobProvider`** ([lib/core/di/active_job_provider.dart](../lib/core/di/active_job_provider.dart),
  `ActiveJob`/`ActiveJobController`) statt im `State` von `ProcessingScreen` — überlebt daher
  `Navigator.pop`. `ProcessingScreen` ist nur noch seine Anzeige (plus ein synchroner Schritt-0-
  Fallback fürs allererste Frame, bevor der Provider seedet).
  `ResultScreen` bekommt denselben Minimieren-Button im Header; Speichern/Speichern & bearbeiten/
  Verwerfen räumen den Job danach ab (`.clear()`).
- **Job-Karte** (`JobCard` in [journal_screen.dart](../lib/features/journal/journal_screen.dart)) ersetzt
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
- **Noch offen:** Geräte-Test steht aus (Build `.45` noch nicht installiert/geprüft).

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
  daneben; nicht schwellbar, Korrektur via Edit-Modus (siehe [Übergabe](phase2/Uebergabe_Phase2.md) §4).
- **Mehrsprachige Pipeline stabilisiert** (Build `.37`, Branch `feature/pipeline-multilingual`):
  Klassifikation läuft **nativ pro Aufnahme-Sprache** (behebt die non-de-Über-Ablehnung; PC-Messung
  IT/ES/FR 0→100 %), Auto-Aufgaben **universell** (LLM-Schritt non-de, de=Regex bis validiert),
  **Sprach-Tests über alle 6 Configs** (286 grün). Details:
  [Mehrsprachigkeit_Plan §✅ Behoben](phase2/Mehrsprachigkeit_Plan.md). **Offen (Phase 3):**
  Feinkalibrierung je Sprache am Gerät (volles Gold-Set/Margen-Sweep, int8-Drift); Deutsch-Aufgaben
  auf LLM vereinheitlichen, sobald LLM ≥ Regex belegt; **Geräte-Test des Fix (IT tagebuch-artig +
  DE-Regression) steht aus**.
- **Diagnose-Logs geben Nutzerinhalt aus** — per `kVerboseLog` gegatet, **Default AUS** (sichere
  Produktions-Haltung). Zum Testen am Gerät explizit einschalten: `--dart-define=DISPONERE_VERBOSE=true`
  (unsere Release-Builds tun das).

## Doku-Update fällig? (siehe CLAUDE.md → „Doku aktuell halten")

- [ ] Aufgabe fertig / Stand geändert → diese Datei
- [ ] Architektur-/Modell-Entscheidung → `CLAUDE.md` (+ ggf. `konzept/Spike-Ergebnisse_Phase0.md`)
- [ ] Phase abgeschlossen → `phase<N+1>/Uebergabe_Phase<N+1>.md`
