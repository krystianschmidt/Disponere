# Mehrsprachigkeit — Umbauplan (Phase 2/3)

**Status:** ✅ **v1 umgesetzt 2026-07-11** (Build `2026-07-11.36`) — 6 Sprachen (de/en/es/fr/it/pt),
UI komplett lokalisiert (gen_l10n/ARB, ~215 Keys), Pipeline-Sprachachse durchgezogen
(LanguageConfig), Deutsch byte-identisch, 238 Tests grün. Details/Entscheidungen in
§„Umsetzungsplan" unten; bekannte v1-Grenzen dort dokumentiert (Auto-Aufgaben de-only,
non-de-Klassifikation unkalibriert).
**Auslöser:** Frage „wie wird das, wenn ich eine andere Sprache hinzufügen will?".
**Nutzer-Vorgabe:** Die Sprache soll **in den Einstellungen** konfigurierbar sein (Sprachauswahl) —
**eine** Einstellung steuert App-UI **und** Modelle/Pipeline. Harte Bedingung: **Deutsch darf sich
um kein Bit verschlechtern** (bestehende Struktur/Qualität unangetastet).

---

## Kernaussage

**Kein Modell muss neu trainiert oder getauscht werden.** Alle drei KI-Modelle sind bereits
mehrsprachig:

- **Whisper small** (STT) — mehrsprachig, kann u. a. EN/ES/FR/IT…
- **Qwen 2.5 1.5B** (Cleanup + Summary) — mehrsprachig
- **multilingual-e5-base** (Klassifikation) — explizit mehrsprachig, sogar *cross-lingual*
  (deutsche Prototypen matchen teilweise fremdsprachige Sätze)

Die Modell-Dateien enthalten **nichts Sprachspezifisches** — die Deutsch-Bindung sitzt komplett
in der **Config-/Daten-Schicht** der App. Multi-Language ist also ein **Config-/Daten-Job plus eine
`language`-Achse**, kein KI-Job.

---

## Inventar: wo die Deutsch-Bindung heute sitzt

| # | Stufe | Modell | Deutsch-Bindung in… | Aufwand |
|---|---|---|---|---|
| 1 | STT | Whisper (mehrspr.) | `language: 'de'` hartkodiert — [sherpa_transcription_service.dart:136](../../lib/data/transcription/sherpa_transcription_service.dart#L136) | **klein** |
| 2 | Cleanup | Qwen | deutsches Prompt-Template (`kCleanupPromptTemplate`), „niemals übersetzen" — [gemma_cleanup_service.dart](../../lib/data/cleanup/gemma_cleanup_service.dart) | **mittel** |
| 3 | Zusammenfassung | Qwen | deutsches Prompt-Template (`kSummaryPromptTemplate`) | **mittel** |
| 4 | Klassifikation | e5 | deutsche Prototyp-Sätze in `defaultCategories` ([category.dart:54](../../lib/domain/models/category.dart#L54)) + Neutral-Referenz (`_neutralExamples` in [embedding_classifier.dart](../../lib/data/classifier/embedding_classifier.dart)) | **mittel** |
| 5 | Aufgaben | *kein Modell* | reine deutsche Regex-Marker/Ausschlüsse — [task_extraction.dart](../../lib/core/text/task_extraction.dart) | **groß** |
| 6 | Füllwort-Strip | — | deutsche Wortlisten in `stripFillers` ([gemma_cleanup_service.dart](../../lib/data/cleanup/gemma_cleanup_service.dart)) | **klein** |
| (7) | Satz-Split | — | [text_utils.dart](../../lib/core/text/text_utils.dart) — überwiegend sprach-agnostisch, aber deutsch-getunte Adverb-Listen (Run-on-Split) | **klein** |

Wichtig: Die **Prototyp-Sätze (#4) sind Default in `category.dart`, leben aber in der DB** — sie
werden per `seedDefaultCategories` geseedet und sind pro Nutzer editier-/sync-bar. Die
**Prompts (#2, #3) und die Aufgaben-Regex (#5) sind hart im Dart-Code.**

---

## Ziel-Architektur

### a) Eine `language`-Achse einziehen (fehlt heute komplett)

Das Datenmodell ist sync-fähig (UUID, `updated_at`, `user_id`), hat aber **kein Sprach-Feld**.
Nötig:

1. **Nutzer-Voreinstellung** `preferredLanguage` (z. B. `de`, `en`) — gespeichert wie andere
   Settings, **UI in den Einstellungen** (Sprachauswahl-Dropdown). Das ist der von dir gewünschte
   Steuerpunkt.
2. **`language` pro Aufnahme** (`recordings.language`) — welche Sprache *tatsächlich gesprochen*
   wurde. Default = Nutzer-Voreinstellung; optional Whisper-Auto-Detect (Whisper kann Sprache
   erkennen). Wird gebraucht, damit Cleanup/Classify/Tasks pro Eintrag die richtige Sprach-Config
   ziehen — auch rückwirkend beim erneuten Verarbeiten.
   → Migration: neues Spalten-Feld, Default `de` für Altbestand.

### b) Die 7 Stellen sprach-abhängig machen

| Stufe | Umbau |
|---|---|
| **STT** | `language`-Flag aus dem Aufnahme-Sprachfeld setzen (statt const `'de'`); optional Auto-Detect. |
| **Cleanup/Summary** | Prompt-Templates **pro Sprache** (Map `lang → template`) ODER ein Template mit eingesetzter Zielsprache. Der „niemals übersetzen / antworte auf <Sprache>"-Teil wird parametrisiert. |
| **Klassifikation** | Prototyp-Satz-Sets **pro Sprache** (am besten in der Zielsprache; e5 ist cross-lingual, deutsche Prototypen funktionieren als Fallback teilweise). Neutral-Referenz ebenfalls pro Sprache. Beides Daten → seedbar/editierbar. |
| **Aufgaben** | **Der Knackpunkt.** Entweder komplette Regex-Sätze pro Sprache (viel Handarbeit, pro Sprache neu kalibrieren) **oder** — empfohlen — Umstieg auf einen **LLM-Task-Schritt** (sprach-agnostisch über den Prompt; als Option bereits im Kopf von [task_extraction.dart](../../lib/core/text/task_extraction.dart) vermerkt). Der LLM-Weg löst #5 für *alle* Sprachen auf einen Schlag, kostet aber Laufzeit (+1 LLM-Aufruf) und braucht Guards. |
| **Füllwörter / Satz-Split** | Wortlisten pro Sprache; kleiner Aufwand. |

### c) Sauberer Sitz im Code

Ein zentrales `LanguageConfig` (pro Sprachcode: Whisper-Flag, Cleanup-Prompt, Summary-Prompt,
Prototyp-Set-Referenz, Füllwort-Liste, Task-Strategie). Die Pipeline zieht anhand von
`recording.language` genau eine `LanguageConfig`. So bleibt die Sprach-Logik an **einer** Stelle
statt an 7 verstreut. Die Domain-Interfaces (`TranscriptionService`/`CleanupService`/`Classifier`)
bleiben unangetastet — sie bekommen nur den Sprachcode mit.

---

## Aufwand & Reihenfolge (Vorschlag)

1. **`language`-Achse** (Settings-Auswahl + `recordings.language` + Migration) — Fundament, ohne
   das nichts sprach-abhängig entscheiden kann.
2. **STT + Füllwörter** sprach-abhängig — klein, sofort sichtbar (fremdsprachiges Transkript).
3. **Cleanup/Summary-Prompts** parametrisieren.
4. **Prototyp-Sets** je Sprache (Klassifikation + Neutral).
5. **Aufgaben:** Entscheidung Regex-pro-Sprache **vs.** LLM-Task-Schritt. Bei >1 Zielsprache klar
   LLM-Weg.

Grober Rahmen: 1–4 sind Config-/Daten-Arbeit ohne Modell-Risiko. 5 ist die einzige echte
Design-Entscheidung.

---

## Offene Entscheidungen

- **Sprache pro Aufnahme wählbar oder global?** Empfehlung: global (Settings) als Default, pro
  Aufnahme überschreibbar; optional Whisper-Auto-Detect.
- **Prototypen: übersetzen oder neu schreiben?** e5 cross-lingual erlaubt Start mit deutschen
  Prototypen als Fallback; für Qualität besser muttersprachliche Sätze (am Gold-Set der Zielsprache
  messen — dieselbe `real_suite.py`-Methodik, neues Sprach-Gold-Set).
- **Aufgaben Regex vs. LLM** — die Grundsatzfrage (siehe oben). LLM-Weg macht Mehrsprachigkeit
  „gratis", verschiebt aber Determinismus/Kosten.
- **Gemischte Sprachen in einer Aufnahme** (Code-Switching) — vorerst außen vor; Whisper würde
  die dominante Sprache nehmen.

---

## Bezug zu den harten Regeln

Bleibt vollständig **on-device** (alle Modelle mehrsprachig, kein Cloud-Aufruf) und **verschlüsselt**
— Mehrsprachigkeit ändert an den Architektur-Regeln nichts. Es kommt nur eine Konfigurations-Achse
dazu. Siehe auch [classifier-and-test-harness] (Prototyp-Mechanik) und den
[Pipeline-Kontrakt](../konzept/Pipeline-Kontrakt.md) (die Stufen, die sprach-abhängig werden).

---
---

# Umsetzungsplan (beschlossen 2026-07-10)

Basierend auf vollständiger Code-Inventur (UI: ~350 Strings/16 Dateien, 164 `find.text`-Assertions;
Pipeline: 15 Bindungsstellen, Tabelle unten) + Recherche (Flutter gen_l10n/ARB ist der offizielle
Weg; Runtime-Locale-Wechsel ohne Neustart via `MaterialApp.locale`).

## Entscheidungen

| Frage | Entscheidung | Begründung |
|---|---|---|
| **Sprachen v1** | **de, en, es, fr, it, pt** | Schnittmenge, die alle 3 Modelle sicher tragen: Whisper small (99 Spr.), Qwen 2.5 1.5B (offiziell 29+, inkl. dieser 6), e5-base (~100, cross-lingual). Alles Latin-Schrift → gebündelte Hanken-Grotesk-Font reicht. Weitere Sprachen später = reine Daten-Arbeit. |
| **Ein Setting für UI + Pipeline** | `preferredLanguage` (SecureStorage, `app_language_v1`), gespiegelt am `ThemeSettingsStore`-Muster | Nutzer-Vorgabe; das Muster (Store + Init-Override in `main` + NotifierProvider) existiert 3× im Code. |
| **UI-l10n-Mechanik** | Offizielles **gen_l10n**: `flutter_localizations` + `intl` + `l10n.yaml` + ARB in `lib/l10n/`; **Template = `app_de.arb`** | Deutsch ist die Quellsprache; deutsche ARB-Werte = exakt die heutigen Literale → **die 164 deutschen Test-Assertions bleiben gültig**, Tests pumpen mit `locale: Locale('de')`. |
| **`language` pro Aufnahme** | `recordings.language` (`Column.text`), Mapper-Fallback `?? 'de'` für Altbestand | PowerSync-Schema ist deklarativ, keine Migration nötig (Muster: `subcategories`). |
| **Interfaces** | Optionaler Named-Param `{String language = 'de'}` auf `transcribe/clean/summarize/classify/warmUp/transcribePreviewWindow` | Minimal-invasiv; Default hält alle bestehenden Aufrufer/Fakes semantisch identisch. |
| **Zentrale Sprach-Config** | Neu: `lib/core/lang/language_config.dart` — pro Sprache: Whisper-Flag, Cleanup-/Summary-Prompt, Füllwort-Regexe, Stoppwörter+Wortzeichenklasse (Echo-Guard), Sprach-Marker (Übersetzungs-Guard), Satz-Split-Listen, Task-Strategie, Neutral-Referenz | Plan-§c; die `de`-Config übernimmt **byte-identisch** die heutigen Konstanten. |
| **Übersetzungs-Guard** | `looksGerman` → generisch `looksLikeLanguage(text, cfg)`; für `de` **exakt** die heutige de-vs-en-Heuristik | Deutsch-Verhalten bleibt identisch; andere Sprachen prüfen Ziel-Marker vs. EN-Marker (häufigstes Übersetzungs-Ziel) + CJK-Reject. |
| **Kategorien bei Sprachwechsel** | **Seed-Sprache wird einmalig persistiert** (`categories_seed_lang_v1`); `seedDefaultCategories` seedet + refresht immer in der Seed-Sprache. Sprachwechsel fasst Kategorien **nie** an | Sonst würde der description-Refresh (per `sort_order`) die kalibrierten deutschen e5-Prototypen bestehender Nutzer überschreiben → Klassifikation verändert. e5 ist cross-lingual → fremdsprachige Einträge matchen deutsche Prototypen weiterhin. Neue Nutzer bekommen Namen+Prototypen in ihrer Startsprache. |
| **Finanzen-Sondermarge** | `neutralMarginFor` matcht gegen die Finanz-Namen aller 6 Sprachen (Set) | Heute hartkodiert `'Finanzen'`. |
| **Aufgaben-Extraktion** | v1: **nur Deutsch** (Regex unverändert); `language != 'de'` → keine Auto-Aufgaben, `TODO(phase3)` LLM-Task-Schritt | Die 18 Regexe sind am Gerät handkalibriert — pro Sprache neu kalibrieren ist der teuerste Posten (Plan-§b „Knackpunkt"). Manuelle Aufgaben funktionieren in jeder Sprache. Ehrlich statt kaputt (Design-Fidelity-Regel). |
| **Datum/Zeit** | 5 duplizierte deutsche Monats-/Wochentags-Arrays → `intl DateFormat` mit aktivem Locale (Symbole initialisiert `flutter_localizations` automatisch) | Konsolidierung in `lib/core/l10n/date_format.dart`-Helfer. |
| **Prototypen-Qualität non-de** | Übersetzte native Prototyp-Sätze für neue Seeds; **unkalibriert** (kein Gold-Set je Sprache) — dokumentiert, `TODO(phase3)`: Gold-Sets je Sprache + `real_suite.py`-Methodik | Deutsch bleibt gemessen (63/65); für neue Sprachen gibt es noch keinen Maßstab — native Sätze sind laut e5-Doku der bessere Start als cross-lingual. |

## Was sich für Deutsch NICHT ändert (Sicherheits-Invarianten)

1. `de`-Prompts, -Füllwortlisten, -Stoppwörter, -Zeichenklassen, -Split-Listen, -Neutral-Referenz,
   -Guard-Logik: **byte-identisch** aus den heutigen Konstanten in die `de`-`LanguageConfig` übernommen.
2. Task-Regexe: unverändert, laufen weiter für `de`.
3. Kategorien/Prototypen bestehender Installationen: unberührt (Seed-Sprache persistiert).
4. Alle Default-Parameter = `'de'` → jeder nicht angefasste Aufrufer verhält sich wie heute.
5. Tests: pumpen `locale('de')`, deutsche ARB-Werte = heutige Literale → Assertions unverändert gültig.
6. Gold-Set/Neutral-Suite (`real_suite.py --gold`) muss nach dem Umbau unverändert 63/65 · 29/29 liefern.

## Umsetzungs-Stufen

- **A — l10n-Fundament:** `flutter_localizations`+`intl`+`l10n.yaml`+`generate:true`; `app_de.arb`
  (Template); `LanguageSettings`/`Store`/Provider (Muster `theme_controller.dart`); `main.dart`
  lädt Sprache vor erstem Frame; `MaterialApp` bekommt `locale`/Delegates/`supportedLocales`/
  `onGenerateTitle`; Settings-Zeile „Sprache" → `LanguageScreen` (Muster `AppearanceScreen`).
- **B — String-Extraktion:** ~350 Strings aus 16 Feature-Dateien in ARB-Keys (Interpolation →
  Platzhalter, manuelle Plurale → ICU-Plural, Monats-Arrays → DateFormat); Test-Harnesses (12
  Dateien) bekommen Delegates+`locale('de')`.
- **C — Pipeline-Sprachachse:** Schema+Modell+Repo (`recordings.language`); Interfaces
  `{language='de'}`; `LanguageConfig` (de zuerst, byte-identisch); Whisper-Worker: Sprache in
  Nachricht + Recognizer-Neuaufbau bei Wechsel (auch Live-Vorschau); Cleanup/Summary/Guards/
  Filler/Echo parametrisiert; Classifier Neutral-Referenz je Sprache + Warmup-Signatur um Sprache
  erweitert; `seedDefaultCategories(language)` + Seed-Sprachen-Persistenz; Task-Gate;
  `text_utils` parametrisiert (de-Regexe identisch).
- **D — Übersetzungen:** ARB × 5 (en/es/fr/it/pt) + `LanguageConfig`-Daten × 5 (Prompts nativ,
  Filler, Stoppwörter, Neutral-Sätze, Split-Listen, Kategorie-Namen+Prototypen).
- **E — Verifikation:** `flutter analyze` + alle Tests grün (de unverändert); `real_suite.py --gold`
  63/65 · 29/29; Geräte-Build (`kBuildTag`++): Sprachwechsel in Settings → UI sofort umgestellt,
  Aufnahme auf EN → englisches Roh/Cleaned/Summary, DE-Aufnahme unverändert gut.

## Bekannte Grenzen v1 (dokumentiert, kein Bug)

- Auto-Aufgaben nur Deutsch (`TODO(phase3)` LLM-Weg).
- Klassifikations-Qualität non-de unkalibriert (kein Gold-Set) — Korrektur wie immer Edit-Modus.
  **Am Gerät konkretisiert, siehe § Geräte-Befund 2026-07-11: es ist nicht nur „unkalibriert",
  sondern bei Seed-Sprache ≠ Aufnahme-Sprache eine strukturelle Über-Ablehnung.**
- Kategorie-Namen wechseln die Sprache **nicht** mit (sind Nutzer-Daten; nur Neu-Seeds lokalisiert).
- Kein Whisper-Auto-Detect (Sprache = Einstellung); Code-Switching außen vor (wie im Plan oben).
- **Tests decken nur Deutsch ab** — alle Harnesses defaulten `language='de'`, der Widget-Harness
  (`test/support/l10n_app.dart`) pumpt `Locale('de')`. Die 5 non-de-`LanguageConfig`s (Prompts,
  Regexe, Marker, Neutral-Sätze) haben **keinen** automatisierten Test; sie sind nur über
  `flutter analyze` (kompiliert) + Geräte-Aufnahmen geprüft. Günstiger Phase-3-Gewinn: Host-Tests
  für die reinen Funktionen (`looksLikeLanguage`, `splitSentences`, `stripFillers`) über alle 6
  Configs (kein ONNX/LLM nötig).

## Geräte-Befund 2026-07-11 (Build `.36`, de-geseedeter Bestand)

Aufnahmen in **EN/ES/FR/IT** (vorgelesene Märchen) am Gerät durchgezogen; Logs ausgewertet.

**Was funktioniert (bestätigt):**
- **STT** liefert in allen vier Sprachen sauberes muttersprachliches Roh-Transkript (kleine
  Whisper-Hörfehler wie FR „Il aidait“ statt „Il était“ — Modell-Grenze, kein Pipeline-Bug).
- **Cleanup** (Qwen) gibt in jeder Sprache muttersprachlichen, nah-wörtlichen Text zurück — **keine
  Übersetzung**, Guards greifen. Live-Vorschau committet an Pausen/Kappung wie ausgelegt.

**Der offene Punkt — Klassifikation bei Sprachwechsel:**
Auf einem **deutsch-geseedeten** Bestand landen non-de-Aufnahmen fast durchgängig „ohne Kategorie“
(ES/FR/IT: 0 von 35 Segmenten eingeordnet; EN: einige Segmente fälschlich auf Kategorien). Ursache
ist **nicht nur** das Testmaterial (Märchen sind erzählend/neutral — „ohne Kategorie“ ist für sie
oft richtig), sondern eine **strukturelle Asymmetrie**:

- Die **Kategorie-Prototypen bleiben in der Seed-Sprache** (Deutsch — `warmUp` bettet
  `Category.description` ein), die **Neutral-Referenz + Query wechseln** in die Aufnahme-Sprache
  (`languageConfigFor(language).neutralExamples`).
- In multilingualen Embeddings clustern **gleichsprachige** Sätze enger. Die (gleichsprachige)
  Neutral-Referenz gewinnt daher systematisch gegen die (fremdsprachigen) deutschen Prototypen →
  fast alles fällt unter die Marge → **Über-Ablehnung**. Bei EN (näher an DE im e5-Raum) kippt es
  andersherum: einige Sätze rutschen knapp fälschlich auf Kategorien.
- Damit ist die Plan-Annahme oben („e5 cross-lingual → deutsche Prototypen matchen fremdsprachige
  Sätze weiterhin“) am Gerät **zu optimistisch**, sobald Seed-Sprache ≠ Aufnahme-Sprache. Das ist
  genau der Same-Language-Vorteil, vor dem der Kommentar in [category.dart](../../lib/domain/models/category.dart#L73)
  warnt — er tritt bei Sprachwechsel wieder auf, weil nur die Prototypen in der Seed-Sprache bleiben.

**Sauber testen lässt sich Klassifikation nur mit** (a) tagebuch-artigem Inhalt (nicht Märchen)
**und** (b) entweder Aufnahme in der Seed-Sprache **oder** Kategorien in der Zielsprache neu angelegt.

**Empfohlener Fix (Phase 3 — NICHT jetzt, erst mit Gold-Set je Sprache messen):**
1. **Neutral-Referenz an die PROTOTYP-Sprache binden** statt an die Aufnahme-Sprache: dann sind
   Prototyp und Neutral gleichsprachig, die Query ist zu beiden cross-lingual → kein Neutral-Home-
   Advantage. **Deutsch bleibt exakt identisch** (Seed=de, Aufnahme=de → dieselbe Config). Minimal-
   invasiv, aber unvalidiert → erst am Gold-Set der Zielsprache prüfen (`real_suite.py`-Methodik).
2. Alternativ Prototypen bei Sprachwechsel in die neue Sprache re-seeden — löst die Asymmetrie
   vollständig, fasst aber Nutzer-Daten an (widerspricht der Seed-Persistenz-Entscheidung).
Beides ist `TODO(phase3)` und hängt am fehlenden Gold-Set je Sprache.
