# Übergabe Phase 2 — Snapshot & Einstieg

> Der Einstiegspunkt für eine frische Session in Phase 2. Was aus Phase 1 trägt, was
> davon schon vorgezogen umgesetzt ist, was offen bleibt, die hart erarbeiteten
> Erkenntnisse und wie man verifiziert. Der **detaillierte Bauplan** (Krypto-Hierarchie,
> Arbeitspakete AP-0…AP-8, Datenmodell-Deltas) steht in
> [Implementierung_Phase2_MultiDevice-E2EE.md](Implementierung_Phase2_MultiDevice-E2EE.md);
> dieses Dokument doppelt ihn nicht, es verortet den Stand.

**Erstellt:** 2026-07-08 · **Aktualisiert:** 2026-07-16 · **Basis-Build:** `2026-07-16.53` · **Tests:** 312 grün (+4 Crypto Host-skip) · `flutter analyze` sauber

---

## 1. Phase 1 — Ergebnis (abgeschlossen & abgenommen)

Die vollständige Kette **reden → transkribieren → bereinigen → sortieren → farbige Timeline**
läuft on-device, verschlüsselt, offline. Am Gerät (Samsung, Android 12+, `R3CN910C7ZK`) über
sechs QC-Runden gehärtet und abgenommen — DoD-Checkliste in
[../phase1/Qualitaetspruefung_Phase1.md](../phase1/Qualitaetspruefung_Phase1.md) §3 (alle ✅).

- **STT:** sherpa_onnx Whisper small, `language: 'de'`. Maßgebliche `raw_transcript` beim Stopp.
  Aufnahme über `startStream(pcm16bits)`, Wellenform aus echten PCM-Samples (`pcmChunkLevel`).
- **Cleanup:** flutter_gemma / Qwen 2.5 1.5B, strikt wörtlich; Zögerlaute (ähm/öhm/hm)
  deterministisch raus; Über-Kondensations-Guard + wörtlicher Fallback.
- **Klassifikation:** multilingual-e5-base, Centroid-Prototypen + Neutral-Referenz; globale Marge
  0,004, **Finanzen-eigene Marge 0,009** gegen Geräte-Drift. Gold **63/65**, Neutral **29/29** (PC).
  **→ in Phase 2 auf NATIV pro Aufnahme-Sprache umgestellt (§3, „Pipeline stabilisiert").**
- **Zusammenfassung:** LLM-Verdichtung mit Guards, immer vorhanden, hängt nicht am Klassifikations-Erfolg.
- **Aufgaben:** deterministische Extraktion (Regex). **→ in Phase 2 durch den Hybrid-LLM-Schritt für ALLE Sprachen ersetzt (§3); die Regex ist nur noch vestigialer Rollback.**

**Akzeptierte Rest-Grenze:** inhaltlich mehrdeutige Reflexionssätze können am Gerät eine knapp
danebenliegende Kategorie bekommen (Geräte-int8-Drift, PC klassifiziert korrekt) — bewiesen nicht
schwellbar, Korrektur ist der Edit-Modus (unten). Siehe §4 „Geräte-Drift".

---

## 2. Was aus Phase 2 schon steht (geräte-unabhängig vorgezogen)

Vieles aus Phase 2, das **kein** Backend/zweites Gerät braucht, ist bereits gebaut — es fehlt der
Sync-/Krypto-/Kopplungs-Teil.

| Bereich | Stand | Bezug |
|---|---|---|
| **Edit-Modus: Text editieren** | ✅ `cleaned_text` editierbar, `updated_at` gesetzt, Roh bleibt | AP-7 |
| **Edit-Modus: Wort-/Passagen-Markierung** | ✅ Span-genaue Kategorie-Markierung (`word_marks.dart`, eine Farbe pro Wort, Pinsel, remap bei Textänderung, runde Ecken) | AP-7 |
| **Edit-Modus: Kategorie-Korrektur** | ✅ Tags im Edit setzen/überschreiben; Zusammenfassung neu generieren (Button im Summary-Tab) | AP-7 |
| **Aufgaben-Tab** | ✅ komplett: nach Kategorie gruppiert, Unterkategorien, Offen/Erledigt, manuell + auto, „Zur Notiz"-Link zum Quell-Eintrag | AP-7 |
| **Kategorien** | ✅ anlegen/editieren inkl. Unterkategorien; Statement-Unterkategorie-Ebene | — |
| **Navigation/UX** | ✅ Android-Zurück aus Tabs → „Aufnehmen"; Wellenform reagiert auf Mikro | — |
| **Datenmodell** | ✅ sync-fähig ab Tag 1 (UUID-PK, `updated_at`, `user_id`='local') | AP-0-Vorarbeit |

**Edit-Modus komplett (AP-7 ✅):** Markdown-Ansicht + Kopieren + **Export/Teilen** als `.md` über das
System-Teilen-Sheet (`share_plus`, Build `.44`). Damit ist der volle Edit-Modus fertig.

**Danach, ohne AP-Bezug (Nutzerwunsch/Geräte-Feedback, Builds `.45`–`.53`):**
- **Ladeprozess minimieren** — Verarbeiten/Ergebnis wegtippbar, Pipeline läuft in `activeJobProvider`
  weiter statt am Screen-State zu hängen; Home/Journal zeigen währenddessen eine Job-Karte.
- **Queue** — eine zweite Aufnahme während eine erste noch verarbeitet wird, überschreibt sie nicht
  mehr (`ActiveJobController` hält `List<ActiveJob>` + Status queued/running/done/error).
- **Journal-Mehrfachauswahl** — Langdruck startet Auswahl-Modus, Sammel-Löschen + Sammel-Teilen (eine `.md`).
- **App-weites Press-Feedback** (`PressableScale`) + diverse Interaktions-Politur; Bugfix: neu
  angelegte Aufgaben waren wegen eines alten `userId: 'local'`-Rests seit AP-0 nie sichtbar.
- Details & Geräte-Befunde je Build: [../STATUS.md](../STATUS.md).

---

## 3. Was offen ist (die eigentliche Phase-2-Arbeit)

Braucht Backend, Krypto oder zweites Gerät — Reihenfolge & Details in der
[Implementierung](Implementierung_Phase2_MultiDevice-E2EE.md) (AP-0…AP-8):

1. **AP-0 Stabile User-Identität** — ✅ **umgesetzt** (2026-07-13, Build `.43`, Branch
   `feature/user-identity`). Echte, geräteübergreifend gedachte User-ID (UUID v4 im Secure Storage,
   in `main()` geladen → `currentUserIdProvider`) ersetzt das harte `'local'` überall
   (Provider/Screens/Pipeline). Bestands-Zeilen (categories/recordings/statements/tasks) werden beim
   Start einmalig migriert (`JournalRepository.migrateLocalUserId`, atomar + idempotent, No-op wenn
   Ziel = `'local'`), VOR dem Seed. `kLegacyLocalUserId` bleibt Migrations-Quelle + Provider-/Test-
   Default. +4 Tests (In-Memory ×3, echter SQL-Pfad ×1, auf Host nicht geskippt = real verifiziert).
   Keine Klassifikations-/Pipeline-Änderung → Deutsch byte-identisch. **Geräte-Test ✅** (Build `.43`
   auf R3CN910C7ZK: `.43` über den Bestand installiert → Eintrag vom 11. Juli, unter `'local'` angelegt,
   bleibt nach dem Start sichtbar, obwohl die Timeline auf die neue UUID filtert = Migration greift real,
   kein Datenverlust). Später bindet AP-3
   (Auth) / AP-6 (QR) / AP-5 (Recovery) dieselbe ID an den Account bzw. reicht sie mit.
2. **AP-1 Crypto-Layer** — ✅ **implementiert** (2026-07-14; Geräte-Verifikation offen). libsodium via
   `sodium_libs` 3.4.6+4. Interfaces `KeyManager`/`ContentCipher` (`domain/services/`, sodium-frei) +
   Modell `EncryptedVault`/`KdfParams` (`domain/models/crypto_vault.dart`, nur Wrapper) + Impl
   `lib/core/crypto/` (Argon2id-KEK, DEK zweifach gewrappt Passphrase+Recovery, secretbox-Inhalt mit
   Nonce pro Blob, Passphrase-Wechsel = nur DEK re-wrap). Host-Unit-Tests überspringen sauber
   (libsodium lädt am Windows-Host nicht — bestätigt); echte Prüfung =
   `integration_test/crypto_real_test.dart` am Gerät. **Geräte-Verifikation ✅** (R3CN910C7ZK/arm64,
   2026-07-14): `.so` lädt, Round-trip/Passphrase-Wechsel/Recovery alle grün; Argon2id MODERATE
   createVault≈701 ms · unlock≈681 ms. 291 Host-Tests grün.
3. **AP-2 E2EE-Sync-Repräsentation** — ✅ **isoliert gebaut** (2026-07-14; noch nicht live).
   `EncryptedJournalRepository` (Decorator um ein `JournalRepository`) verschlüsselt Inhalt beim
   Schreiben, entschlüsselt beim Lesen; Domain-Modelle bleiben Klartext, Persistenz/Server sehen nur
   Chiffrat. **Welche Felder genau verschlüsselt werden und was der Server im Klartext sieht, steht
   an EINER Stelle:** [AP3-Backend-Plan.md § 1](AP3-Backend-Plan.md) („Die Zero-Knowledge-Grenze") —
   hier bewusst nicht wiederholt, weil genau diese Liste schon einmal auseinandergelaufen ist.
   **Kategorien bleiben Klartext** (kollidiert sonst mit `seedDefaultCategories`-SQL; §11-Entscheidung
   offen → Gate **S-2** im [Sicherheits-Register](../konzept/Sicherheits-Register.md), muss VOR AP-4
   fallen). Schema-Präfix `enc:v1:` → tolerantes Lesen von Alt-Klartext (additive Migration). **Nicht
   verdrahtet** (App läuft auf Klartext-Repo); Live-Flip + Bestands-Migration Klartext→Chiffrat mit AP-4.
   8 Host-Tests über In-Memory-Repo + `FakeContentCipher` (299 grün). `TODO(ap4)` im Repo.
4. **AP-3 PowerSync-Backend** — ✅ **geplant + Self-Host-Bundle gebaut** (2026-07-14/15;
   Provisionierung durch den Nutzer offen). Entschieden: **voll self-hosted** (Postgres +
   GoTrue-Magic-Link + PostgREST + PowerSync, EU-VPS, Docker), Sync-Rules nur über `user_id`, RLS
   `user_id = auth.uid()`. Client-Integration = managed-Supabase-Pfad (nur URLs). Bauplan + DDL +
   Sync-Rules + Runbook: [AP3-Backend-Plan.md](AP3-Backend-Plan.md). Portainer-ladbares Bundle
   (Compose + Init-SQL + Sync-Rules + Caddy) liegt fertig unter [`../../self-host/`](../../self-host/README.md).
5. **AP-4 Sync verdrahten** — ✅ **Client-Gerüst vorgebaut** (2026-07-15, ohne Infra): `SupabaseConnector`
   ([lib/data/sync/supabase_connector.dart](../../lib/data/sync/supabase_connector.dart)) + `SyncConfig`
   (dart-define-Guard, Default aus) + `supabase_flutter`. **Noch offen:** `db.connect()`-Verdrahtung
   (`TODO(ap4)` in `database.dart`), E2EE-Decorator live schalten, Bestands-Migration Klartext→Chiffrat,
   `syncProvider`/Status-UI — braucht die provisionierte Infra aus AP-3.
6. **AP-5 Recovery- & Onboarding-UX** — Schlüssel-Backup/Wiederherstellung.
7. **AP-6 QR-Gerätekopplung** — DEK-Transfer.
8. **AP-7-Rest Markdown-Ansicht & Export** — ✅ **erledigt** (2026-07-14, Build `.44`): Export/Teilen
   als `.md` über das System-Teilen-Sheet (`share_plus`), Seam `markdownShareProvider`, host-getestet.
9. **AP-8 Multi-Device-Verifikation** — zwei Geräte, Backend-Zeilen auf Chiffrat prüfen.

**Zusätzlich (nicht in AP-0…8, aber Phase-2-Kandidaten):**
- **Live-Transkript** (Pseudo-Live, chunked Whisper) — ✅ **am Gerät abgenommen** (Build
  `2026-07-10.35`). Whisper dekodiert im STT-Worker-Isolate in ~1,2-s-Intervallen das seit der
  letzten **Sprechpause** aufgenommene PCM (Silence-segmentiert): der `SilenceTracker`
  ([lib/core/audio/silence_tracker.dart](../../lib/core/audio/silence_tracker.dart), RMS-VAD über den
  vorhandenen `pcmChunkLevel`) committet die fertige Phrase an einer Pause → **kein Mid-Word-Schnitt,
  kein Wortverlust**; Kappung ~8 s für Dauerreden; **ein** Decode/Tick; Halluzinations-Guards
  (kurze/stille Puffer nicht dekodieren). Wegwerfbar/nicht persistiert — die maßgebliche
  `raw_transcript` bleibt der Stopp-Lauf. Reused: warmer Recognizer + `pcm16leToFloat32`.
  Latenz-Tuning: `numThreads 2→4` (wirkt auch auf den Stopp-Transkript), Kappung/Schwellen kalibriert.
  **Bewusste Grenze:** nie „sofort" wie Streaming-Tastaturen (Whisper ~0,6× Echtzeit + nicht
  streaming); echtes Wort-für-Wort = **Streaming-Transducer** (sherpa `OnlineRecognizer`) als 2.
  Modell, zurückgestellt (Lizenz/Pro-Sprache). **Verworfene Sackgassen** (nicht neu versuchen):
  LocalAgreement-2 + proportionales Zeit-Trimmen (sherpa/Whisper liefert keine Wort-Zeitstempel →
  Wörter verschwanden) und Slice-Commit (Mid-Word-Schnitte → Whisper zerfällt). **Live-Kategorie-Chips**
  optional/gegatet (`DISPONERE_LIVE_CATEGORIES`, Default AUS; e5 auf Main-Isolate, `TODO(phase2)`).
- **Mehrsprachigkeit v1** — ✅ **umgesetzt** (2026-07-11, Build `2026-07-11.36`; Geräte-Test EN
  end-to-end steht aus). 6 Sprachen de/en/es/fr/it/pt: EINE Settings-Auswahl steuert UI
  (gen_l10n/ARB, ~215 Keys, Wechsel ohne Neustart) und Pipeline (`LanguageConfig` in
  [lib/core/lang/language_config.dart](../../lib/core/lang/language_config.dart): Whisper-Flag inkl.
  Live-Vorschau + Recognizer-Rebuild, Cleanup-/Summary-Prompts nativ, Übersetzungs-/Echo-Guards,
  Füllwörter, e5-Neutral-Referenz, Satz-Split). `recordings.language` (NULL→'de'), Seed-Sprache
  einmalig persistiert (Sprachwechsel fasst Kategorien/Prototypen NIE an — sonst Klassifikations-
  Drift bei Bestand). Deutsch **byte-identisch**. Die v1-Grenzen (Auto-Aufgaben de-only, non-de-
  Klassifikation instabil) wurden 2026-07-12 gehoben — s. 'Pipeline stabilisiert' direkt unten.
  Details/Entscheidungen: [Mehrsprachigkeit_Plan.md](Mehrsprachigkeit_Plan.md).
- **Pipeline mehrsprachig stabilisiert** — ✅ (2026-07-12, Builds `.37`–`.42`, Branch
  `feature/pipeline-multilingual`, gepusht `c01db0a`). Nach dem Geräte-Test der 6 Sprachen behoben:
  - **Klassifikation läuft NATIV pro Aufnahme-Sprache** — native Default-Prototypen aus
    `defaultCategoriesFor` → Query + Prototyp + Neutral gleichsprachig. Behebt die non-de-Über-
    Ablehnung (bei Seed ≠ Aufnahme-Sprache gewann sonst die gleichsprachige Neutral-Referenz gegen
    die fremdsprachigen Prototypen). PC-Messung IT/ES/FR **0 → 100 %**. Deutsch byte-identisch, kein
    Interface-/DB-/Pipeline-Umbau (Sprache per Beschreibungs-Match erkannt).
    Mechanik: `nativeDefaultDescription` / `prototypeTextForLanguage`.
  - **Auto-Aufgaben = HYBRID für ALLE Sprachen** (ersetzt de-only-Regex): deterministischer
    Intent-Marker-Vorfilter (`LanguageConfig.taskMarkers` minus `taskExcludeMarkers`) + LLM-ja/nein
    je Kandidat (`extractTasks`, Ausgabe 1/0). PC de 6/6 · es 3/3 Recall+Precision. Nur Kandidaten
    gehen an den LLM (Latenz). Verworfen: LLM-Listen-Auswahl (instabil/unvollständig), reines
    LLM-Splitting (1.5B erfindet).
  - **Zeichenfehler behoben:** `fixMojibake` deckt jetzt ALLE Latin-Akzente ab (Qwen reicht
    byte-level-BPE-Platzhalter durch: í→ÃŃ, ß→ÃŁ, È→ÃĪ; generiert `scratchpad/genmoji.py`).
  - **UI:** Aufgaben-Tab-Navigation (Re-Tap / Android-Zurück in einer Kategorie → Übersicht statt
    Aufnehmen, `tasksOpenListProvider`); Kontrast-Fix der primären Buttons (`c.text`-Fill → Label
    `c.bg` statt `onAccent`; waren auf hellen Themes „Im Journal speichern"/„Fertig" unsichtbar).
  - **Sprach-Tests über alle 6 Configs** (`language_config_test`, `native_prototype_test`,
    `arb_parity_test`, `tasks_language_test`, `extract_tasks_test`). Aufgeräumt: die überholte
    Listen-Auswahl (`parseTaskIndices`, `taskPrompt`) entfernt.
  - **Verifikations-Harnesses (PC):** `scratchpad/task_hybrid.py` (Aufgaben-Hybrid),
    `scratchpad/_native_classify_probe.py` (native Klassifikation), `scratchpad/es_investigate.py`
    (Prototyp-Trennung je Sprache), `scratchpad/split_classify.py` (Ansatz A).

  **Offen aus der Pipeline — eigene Branches / Phase 3 (NICHT vergessen):**
  1. **Aufzählungs-Split (Ansatz A) — eigener Branch.** Aufzählungen mit gemischten Kategorien
     (Beispiel: einkaufen + Wäsche waschen + Stromrechnung bezahlen) bei der SEGMENTIERUNG feiner
     trennen, damit Klassifikation/Färbung/Aufgaben JEDES Item einzeln behandeln. `TODO(phase3)` in
     `text_utils.splitSentences`. Nur echte ENUMERATIONEN (Komma + Konjunktion, kurze Items) trennen;
     normale Sätze unangetastet; Gold-Set danach neu prüfen. (LLM-Split verworfen: 1.5B erfindet.)
  2. **Kategorie-Feinkalibrierung je Sprache.** non-de-Prototypen sind übersetzt, aber unkalibriert;
     ES war am Gerät wackelig (Prototypen trennen kaum, int8-Drift kippt alles auf Trabajo). Gold-Set
     + Prototyp-Nachschärfung + Margen-Sweep je Sprache. Start: `scratchpad/es_investigate.py`. `TODO(phase3)`.
  3. **Geschwindigkeit.** Lange Einträge 3–4,5 min; größter Hebel ist das **Bereinigen** (nicht STT,
     Geräte-Logs). Nutzer-Idee „Roh-STT via Live-Transkript überspringen" real (~40 %), aber
     Architektur-Umbau + Qualitätsrisiko (Live committet an 8-s-Kappung → Bruchstellen). Eigener Plan + A/B.
- **Transkription in ein Isolate** — Whisper-Decoding blockiert aktuell den Main-Isolate (UI-Ruckler).

---

## 4. Hart erarbeitete Erkenntnisse (nicht neu lernen)

**Geräte-Drift ist der Kern-Fallstrick.** Das PC-Referenzmodell (`scratchpad/e5_classifier.py`)
klassifiziert praktisch alles korrekt; das **Gerät (int8-ONNX-Runtime) rechnet minimal anders** und
kippt Grenzfälle mit hauchdünnen Margen (0,003–0,02). Konsequenzen:
- **Prototypen NICHT „boosten"** (mehr Sätze in eine `description`): macht die Kategorie zum globalen
  Attraktor → am Gerät kippen fremde Grenzfälle rein (Weg-2-Debakel mit „Arbeit", zurückgenommen).
- **Sicherer Hebel = per-Kategorie-Neutral-Marge** (`kFinanzenNeutralMargin` 0,009 als Beispiel).
- **Manche Drifts sind nicht schwellbar** (Marge so hoch wie echte Treffer) → das ist Edit-Modus-Gebiet,
  kein Klassifikator-Bug. Immer erst am **Gold-Set** (`real_suite.py --gold`) messen, nie „nach Gefühl".

**SYNC-Paare — beide Seiten ändern, sonst driftet die Wahrheit:**
- `lib/domain/models/category.dart` ↔ `scratchpad/e5_classifier.py` (Prototypen + Margen)
- Aufgaben (Hybrid) = `gemma_cleanup_service.dart` + `taskMarkers`/`taskExcludeMarkers` je
  `LanguageConfig` ↔ `scratchpad/task_hybrid.py`. (Die alte de-Regex `task_extraction.dart` wurde
  `.78` entfernt — Historie im git.)
- Cleanup-/Summary-Prompts ↔ `scratchpad/cleanup_probe.py`

**Weitere Fallen:**
- **Dart-`\b` ist ASCII-only** — `\bä…` matcht nie; für Umlaut-Tokens eigene Buchstaben-Grenzen
  `(?<![A-Za-zÄÖÜäöüß])…` bauen (sonst bleibt aus „ähm" ein „ä" stehen).
- **`List.filled` ist fix-lang** — für `removeAt`/`add` `growable: true` (Wellenform-Bug).
- **Build-Trust-Anker:** jeder APK-Build mit `--dart-define=DISPONERE_BUILD_TIME=$(Get-Date …)`;
  `kBuildTag` hochzählen und die Nummer melden. Ein alter Zeitstempel am Gerät = alter Build.
- **Qwen/Ollama ist nicht-deterministisch** (Prompt-A/B nie über Einzelläufe bewerten; seed pinnen).

**Mehrsprachige Pipeline (2026-07-12) — nicht neu lernen:**
- **e5 hat eine Same-Language-Bias.** Bei Seed ≠ Aufnahme-Sprache gewinnt die gleichsprachige
  Neutral-Referenz gegen fremdsprachige Prototypen → alles „ohne Kategorie". Fix = ALLES in EINER
  Sprache vergleichen (native Prototypen). Gemessen: DE-Prototyp + native Query = **0 %**; die
  „neutral-align"-Ein-Zeile (DE-Prototyp + DE-Neutral) ebenfalls **0 %**; nativ = **100 %** — also
  NICHT die Ein-Zeilen-Abkürzung nehmen (`scratchpad/_native_classify_probe.py`).
- **e5 NICHT durch einen LLM-Klassifikator ersetzen** — kleine LLMs (auch 7B) schlagen Embeddings bei
  Zero-Shot-Klassifikation nicht (BTZSC-Benchmark); ein 1.5B wäre schlechter + JSON-unzuverlässig.
- **Mojibake aus Qwen = byte-level-BPE-Platzhalter** (nicht nur Latin-1): í→ÃŃ (U+0143), ß→ÃŁ (U+0141),
  È→ÃĪ. `fixMojibake`-Map deckt beide Schemata ab, generiert via `scratchpad/genmoji.py`.
- **Aufgaben mit dem 1.5B:** es kann NICHT zuverlässig aus einer Liste picken ODER eine Aufzählung
  splitten (erfindet/lässt weg — am Gerät + Ollama belegt). Zuverlässig ist der **Hybrid**:
  deterministischer Marker-Vorfilter + binäres ja/nein (1/0) je Kandidat.
- **non-de-Prototypen sind unkalibriert** — ES trennt am Gerät kaum (Scores ~0,86, Ties kippen auf
  Trabajo, int8-Drift entscheidet). Braucht ein Gold-Set je Sprache (wie de 63/65) — Phase 3.

---

## 5. Weiterarbeiten & verifizieren

```powershell
flutter analyze && flutter test                       # aktueller Stand: s. ../STATUS.md
python scratchpad/real_suite.py --gold                # echtes e5, Gold 63/65 · Neutral 29/29
python scratchpad/quality_suite.py                    # Cleanup-Proxy (Ollama qwen2.5:1.5b)
python scratchpad/task_hybrid.py                      # Aufgaben-Hybrid (Marker + LLM-ja/nein)
python scratchpad/_native_classify_probe.py           # native Klassifikation (nativ vs. cross-lingual)
# STANDARD-Build (immer mit Zeitstempel, OHNE Diagnose-Logging):
flutter build apk --release "--dart-define=DISPONERE_BUILD_TIME=$(Get-Date -Format 'yyyy-MM-dd HH:mm')"
# Geräte-Diagnose:
adb logcat -d | grep -E "\[Pipeline\]|\[Classify\]|Disponere\] Build"
```

> **Diagnose-Build (nur bei Bedarf).** `--dart-define=DISPONERE_VERBOSE=true`
> schaltet `vlog` an — damit stehen Roh-Transkripte und Titel im **Klartext** im
> Android-Log. Das ist für Geräte-Diagnose gedacht und **nicht** der Standard;
> ein so gebautes APK weist auf der Startseite sichtbar darauf hin
> („Diagnose-Build · Klartext im Log"). Register:
> [../konzept/Sicherheits-Register.md](../konzept/Sicherheits-Register.md).

Für Phase-2-Krypto/Sync: **Verifikation ist Pflicht** — Backend-Zeilen manuell auf Chiffrat prüfen
(kein Klartext), zwei Geräte end-to-end (Implementierung §10).

---

## 6. Doku-Landkarte

- **Regeln/Phasenplan:** [../../CLAUDE.md](../../CLAUDE.md)
- **Warum:** [../konzept/Konzept_KI-Sprachtagebuch_Plan.md](../konzept/Konzept_KI-Sprachtagebuch_Plan.md) · [../konzept/Pipeline-Kontrakt.md](../konzept/Pipeline-Kontrakt.md) · [../konzept/Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md)
- **Phase-2-Bauplan:** [Implementierung_Phase2_MultiDevice-E2EE.md](Implementierung_Phase2_MultiDevice-E2EE.md) · [Mehrsprachigkeit_Plan.md](Mehrsprachigkeit_Plan.md)
- **Phase-1-Referenz:** [../phase1/Uebergabe_Phase1.md](../phase1/Uebergabe_Phase1.md) · [../phase1/Qualitaetspruefung_Phase1.md](../phase1/Qualitaetspruefung_Phase1.md) · [../phase1/Verlauf_Phase1.md](../phase1/Verlauf_Phase1.md) (volles Arbeitsprotokoll)
- **UI:** [../design/Design-Parity.md](../design/Design-Parity.md) · Mockup [../../Stimme.dc.html](../../Stimme.dc.html)
- **Laufender Stand:** [../STATUS.md](../STATUS.md)
