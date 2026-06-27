# Test am Gerät — Step-by-Step Guide

> Wie man Disponere auf ein echtes Android-Gerät bringt und eine Aufnahme
> durchtestet. Nötig, weil sich **zwei Stufen nicht am PC testen lassen**:
> das Cleanup-LLM (flutter_gemma/Qwen) läuft nicht im Test-Harness, und die
> echte Transkription (sherpa_onnx/Whisper) braucht das Gerät. Der Classifier
> (e5/ONNX) dagegen wird per `integration_test` auf dem Gerät gemessen.

Stand: 2026-06-29 · Testgerät: **Galaxy Z Fold 2**, Android 13, Geräte-ID
`R3CN910C7ZK`, Package `com.disponere.disponere`.

---

## 0. Wie das Testen insgesamt aufgebaut ist

Wir testen in **vier Ringen**, von schnell zu langsam — immer erst den
inneren Ring grün bekommen, bevor man deployt:

| Ring | Was | Womit | Geschwindigkeit |
|---|---|---|---|
| **1. Unit/Pipeline** | Logik, Fail-per-Stufe, Segmentierung, Summary-Aufbau | `flutter test` (Host) | Sekunden |
| **2. Prompt-Werkbank** | Cleanup-Prompt gegen **echtes Qwen 1.5B** (greedy) | Ollama + `scratchpad/cleanup_probe.py` | Sekunden |
| **3. Classifier real** | e5/ONNX-Klassifikation + Neutral-Marge, Gold-Set | `integration_test` **auf dem Gerät** | Minuten |
| **4. End-to-End** | reden → transkribieren → bereinigen → sortieren, in der App | `flutter run` **auf dem Gerät** | manuell |

Ring 2 (Ollama) ersetzt das langsame Deploy-Loop für die Prompt-Iteration:
`qwen2.5:1.5b` lokal mit `temperature: 0, top_k: 1` = **dasselbe greedy-Verhalten
wie on-device**. Details siehe `scratchpad/cleanup_probe.py`.

### Standard-Durchlauf

Der schnelle innere Loop (Ring 1) läuft über ein Skript — nach **jeder** Änderung:

```powershell
./scripts/check.ps1                 # flutter analyze + flutter test (Sekunden)
./scripts/check.ps1 -Device <id>    # zusätzlich Ring 3 (Classifier real) am Gerät
```

**Welche Änderung → welcher Ring** (immer inklusive Ring 1):

| Geändert | Zusätzlich fahren |
|---|---|
| Pipeline-/Repo-/Modell-Logik, UI | nur Ring 1 (`./scripts/check.ps1`) |
| Cleanup-Prompt (`kCleanupPromptTemplate`) | + Ring 2: `python scratchpad/cleanup_probe.py --samples` |
| Classifier, Embedding-Modell, Kategorien, Marge | + Ring 3: `./scripts/check.ps1 -Device <id>` |
| Feature „fertig" / vor Abnahme | + Ring 4: `flutter run --release -d <id>` (Abschnitt 3) |

Dieser Guide beschreibt **Ring 3 + 4** (das Gerät).

---

## 1. Voraussetzungen (einmalig)

- **USB-Debugging** am Gerät an: Einstellungen → *Über das Telefon* →
  7× auf *Buildnummer* tippen → zurück → *Entwickleroptionen* →
  **USB-Debugging** aktivieren.
- `flutter doctor` ohne rote Android-Fehler.
- `adb` verfügbar. Falls nicht im PATH, liegt es unter
  `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`.

---

## 2. Gerät verbinden & erkennen

1. Gerät per **USB** anstecken, Modus **Dateiübertragung/MTP** (nicht nur Laden).
2. Am Gerät den Dialog **„USB-Debugging zulassen?"** bestätigen
   (Häkchen „Immer von diesem Computer erlauben").
3. Am PC prüfen:

   ```powershell
   adb devices
   ```

   Erwartet: `R3CN910C7ZK   device`. Steht dort `unauthorized`, den Dialog am
   Gerät bestätigen; steht dort nichts, Kabel/Modus prüfen.

   > Hinweis: `flutter devices` listet das Telefon nur, wenn `adb devices` es als
   > `device` zeigt.

---

## 3. App bauen & installieren (Ring 4, End-to-End)

Aus dem Projektordner:

```powershell
flutter run --release -d R3CN910C7ZK
```

- **`--release`** nutzen, nicht Debug: die Modelle (Whisper small ~358 MB,
  Qwen 1.5B ~1.6 GB, e5-base ~266 MB) und die Verarbeitung sind im Debug-Build
  spürbar langsamer; RAM ist auf dem Floor knapp.
- Alternativ nur installieren (ohne Live-Log-Anhang):
  `flutter install -d R3CN910C7ZK`.

### Erststart lädt die Modelle

Beim ersten Start lädt die App die drei Modelle herunter (Bootstrap-Screen mit
Fortschritt). Das dauert je nach Netz einige Minuten und braucht **~2,3 GB**
freien Speicher. Downloads laufen streamend (kein Entpacken im RAM), damit der
Floor nicht OOM geht. Danach liegen sie lokal; Folgestarts sind schnell.

---

## 4. Eine Aufnahme durchtesten

1. In der App **aufnehmen** (Mikro-Berechtigung beim ersten Mal zulassen),
   ein paar Sätze frei sprechen, **stoppen**.
2. Die Pipeline läuft: *transcribing → cleaning → classifying → done*.
3. Ergebnis prüfen — die drei Tabs aus dem Design-Mockup:
   - **Zusammenfassung** — extraktive Stichpunkte (die eingeordneten Kernsätze,
     max. 5, chronologisch). **Keine** LLM-Halluzination mehr.
   - **Bereinigt** — flüssiger deutscher Fließtext, farbig nach Kategorie.
     Prüfen: **alle Fakten erhalten?** keine Füllwörter/Floskeln? kein Englisch?
   - **Roh** — das unveränderte `raw_transcript`.

### Worauf beim aktuellen Stand achten

- **Fakt-Erhalt:** Kein inhaltlicher Punkt darf im „Bereinigt"-Tab fehlen
  (der Prompt ist bewusst auf Erhalt statt Verdichtung getrimmt).
- **Neutrale Sätze** („das ist ein Test") sollen **ohne** Kategorie bleiben.
- **Sprache:** durchgehend Deutsch, auch bei kurzen Eingaben.

---

## 5. Logs mitlesen (Diagnose)

`flutter run` hängt am Log. Die Pipeline gibt pro Segment aus, wohin es
einsortiert wurde (`[Pipeline] seg[i] "…" -> Kategorie (score …, gap …)`) bzw.
warum nicht (`ohne Kategorie`). Gezielt filtern:

```powershell
adb -s R3CN910C7ZK logcat | Select-String "Pipeline|GemmaCleanup|Cleanup"
```

Nützliche Marker:
- `[GemmaCleanup] N Stück(e) → cleaned … chars` — Cleanup lief, Chunking sichtbar.
- `[Cleanup] alte … gelöscht` — Modell-Aufräumen alter Varianten.
- `[Pipeline] cleaned: …` — der finale Fließtext vor der Klassifikation.

---

## 6. Classifier real messen (Ring 3, optional aber empfohlen)

Ohne echte Aufnahme, rein gegen das Gold-Set — misst e5-Genauigkeit +
Neutral-Ablehnung + Margen-Sweep auf dem Gerät:

```powershell
flutter test integration_test/classifier_real_test.dart -d R3CN910C7ZK
```

Erwartet: `accuracy >= 0.75` und `neutralRejectRate >= 0.9`, plus die
Report-Tabelle + MARGEN-SWEEP im Log. Hier fängt man Classifier-Regressionen
**vor** dem App-Test ab (so wurde z.B. e5-large als schlechter entlarvt).

---

## 7. Prompt am PC nachschärfen (Ring 2, wenn Cleanup schwächelt)

Wenn eine Aufnahme zeigt, dass das Cleanup Fakten verliert / Floskeln durchlässt:
**nicht am Gerät iterieren** — am PC:

1. Ollama läuft (Dienst startet mit Windows) und `qwen2.5:1.5b` ist gezogen
   (`ollama pull qwen2.5:1.5b`).
2. Roh-Transkript direkt übergeben (Argument, `--file`, stdin) und `cleaned`
   greedy ansehen:

   ```powershell
   python scratchpad/cleanup_probe.py "<roher text>"
   python scratchpad/cleanup_probe.py --samples   # eingebaute Szenarien
   ```

3. Prompt im Skript (`CLEANUP_PROMPT_TEMPLATE`) tunen, bis es passt, dann den
   Gewinner nach `lib/data/cleanup/gemma_cleanup_service.dart`
   (`kCleanupPromptTemplate`) übertragen und neu deployen. Beide bewusst
   synchron halten (der `# SYNC:`-Hinweis im Skript zeigt darauf).

> Warum greedy (`temperature: 0, top_k: 1`): flutter_gemma nutzt on-device
> `topK: 1` (= greedy), Temperatur ist dann wirkungslos. Der **Prompt** ist der
> einzige Hebel — die Werkbank bildet genau das ab.

---

## 8. Deinstallieren / sauberer Neustart

```powershell
adb -s R3CN910C7ZK uninstall com.disponere.disponere
```

Entfernt App **inkl. heruntergeladener Modelle und lokaler DB** — nützlich, um
den Erststart (Downloads, Bootstrap) frisch zu testen.

---

## Troubleshooting

| Symptom | Ursache / Fix |
|---|---|
| `adb devices` leer | Kabel/MTP-Modus prüfen; anderen USB-Port; Treiber. |
| `unauthorized` | Debugging-Dialog am Gerät bestätigen (ggf. RSA-Key neu: `adb kill-server && adb start-server`). |
| „Einrichtung fehlgeschlagen – out of memory" | Kein `--debug`; Speicher (~2,3 GB) frei? Downloads streamen bereits — nicht in den RAM entpacken. |
| Cleanup crasht nativ (SIGABRT/XNNPACK) | **ekv1280**-Variante muss aktiv sein, nicht ekv4096 (crasht in flutter_gemma 1.1.1). |
| „Bereinigt" auf Englisch | Prompt-Regression — Deutsch-Zwang im Template prüfen, per Ring 2 nachschärfen. |
| `run-as`/Dateizugriff auf Samsung blockiert | Modell-Aufräumen läuft im App-Code (`cleanupOldModels()`), nicht per `adb run-as`. |
| Release-Build bricht mit `package dev.flutter.plugins.integration_test does not exist` | Nach einem `flutter test integration_test/…`-Lauf referenziert der generierte `GeneratedPluginRegistrant.java` das nur test-verfügbare integration_test-Plugin. Fix: `flutter clean && flutter pub get`, dann neu bauen. |
