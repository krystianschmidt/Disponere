# Übergabe Phase 2 — Snapshot & Einstieg

> Der Einstiegspunkt für eine frische Session in Phase 2. Was aus Phase 1 trägt, was
> davon schon vorgezogen umgesetzt ist, was offen bleibt, die hart erarbeiteten
> Erkenntnisse und wie man verifiziert. Der **detaillierte Bauplan** (Krypto-Hierarchie,
> Arbeitspakete AP-0…AP-8, Datenmodell-Deltas) steht in
> [Implementierung_Phase2_MultiDevice-E2EE.md](Implementierung_Phase2_MultiDevice-E2EE.md);
> dieses Dokument doppelt ihn nicht, es verortet den Stand.

**Erstellt:** 2026-07-08 · **Basis-Build:** `2026-07-08.29` · **Tests:** 226 grün · `flutter analyze` sauber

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
- **Zusammenfassung:** LLM-Verdichtung mit Guards, immer vorhanden, hängt nicht am Klassifikations-Erfolg.
- **Aufgaben:** deterministische Extraktion (Regex-Marker/Ausschlüsse), erben Kategorie des Quell-Segments.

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

**Edit-Modus offen (AP-7-Rest):** **Markdown-Ansicht & Export** (Eintrag → Markdown, Teilen/Datei).

---

## 3. Was offen ist (die eigentliche Phase-2-Arbeit)

Braucht Backend, Krypto oder zweites Gerät — Reihenfolge & Details in der
[Implementierung](Implementierung_Phase2_MultiDevice-E2EE.md) (AP-0…AP-8):

1. **AP-0 Stabile User-Identität** — echte `user_id` statt `local` (Voraussetzung für alles).
2. **AP-1 Crypto-Layer** — libsodium/Argon2id, Schlüssel-Hierarchie DB-Key/DEK/KEK (isoliert, ohne Sync).
3. **AP-2 E2EE-Sync-Repräsentation** — Chiffrat-Zeilen an der Repository-Grenze; Klartext verlässt das Gerät nie.
4. **AP-3 PowerSync-Backend** — self-hosted, dockerisiert.
5. **AP-4 Sync verdrahten** — `db.connect()`, `syncProvider`, Status-UI.
6. **AP-5 Recovery- & Onboarding-UX** — Schlüssel-Backup/Wiederherstellung.
7. **AP-6 QR-Gerätekopplung** — DEK-Transfer.
8. **AP-7-Rest Markdown-Ansicht & Export.**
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
  Drift bei Bestand). Deutsch **byte-identisch**. v1-Grenzen: Auto-Aufgaben de-only, non-de
  unkalibriert. Details/Entscheidungen: [Mehrsprachigkeit_Plan.md](Mehrsprachigkeit_Plan.md).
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
- `lib/core/text/task_extraction.dart` ↔ `scratchpad/quality_suite.py` (Task-Marker/Ausschlüsse)
- Cleanup-/Summary-Prompts ↔ `scratchpad/cleanup_probe.py`

**Weitere Fallen:**
- **Dart-`\b` ist ASCII-only** — `\bä…` matcht nie; für Umlaut-Tokens eigene Buchstaben-Grenzen
  `(?<![A-Za-zÄÖÜäöüß])…` bauen (sonst bleibt aus „ähm" ein „ä" stehen).
- **`List.filled` ist fix-lang** — für `removeAt`/`add` `growable: true` (Wellenform-Bug).
- **Build-Trust-Anker:** jeder APK-Build mit `--dart-define=DISPONERE_BUILD_TIME=$(Get-Date …)`;
  `kBuildTag` hochzählen und die Nummer melden. Ein alter Zeitstempel am Gerät = alter Build.
- **Qwen/Ollama ist nicht-deterministisch** (Prompt-A/B nie über Einzelläufe bewerten; seed pinnen).

---

## 5. Weiterarbeiten & verifizieren

```powershell
flutter analyze && flutter test                       # 226 grün, deterministisch
python scratchpad/real_suite.py --gold                # echtes e5, Gold 63/65 · Neutral 29/29
python scratchpad/quality_suite.py                    # Cleanup-Proxy (Ollama qwen2.5:1.5b)
# Build (immer mit Zeitstempel):
flutter build apk --release "--dart-define=DISPONERE_BUILD_TIME=$(Get-Date -Format 'yyyy-MM-dd HH:mm')" "--dart-define=DISPONERE_VERBOSE=true"
# Geräte-Diagnose:
adb logcat -d | grep -E "\[Pipeline\]|\[Classify\]|Disponere\] Build"
```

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
