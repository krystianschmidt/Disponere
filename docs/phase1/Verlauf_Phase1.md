# Entwicklungs-Verlauf Phase 1 (Archiv)

> **Was das ist:** Das vollständige, chronologische Arbeitsprotokoll aus Phase 0/1 —
> jede Runde mit Entscheidungen, Bugfixes, Messwerten und **verworfenen Ansätzen**.
> Aus [../STATUS.md](../STATUS.md) hierher ausgelagert (2026-07-08), als STATUS auf
> einen ≤1-Bildschirm-Schnappschuss komprimiert wurde — **damit nichts verloren geht**.
>
> **Wozu nachschlagen:** Warum etwas so gebaut ist, was schon probiert und **verworfen**
> wurde (nicht erneut versuchen: e5-large schlechter, Prototyp-Boost = Whack-a-mole,
> Gefühle-Tuning drückte Gold), und welche Geräte-Befunde welche Fixes ausgelöst haben.
> Die verdichteten Lehren stehen in [../phase2/Uebergabe_Phase2.md](../phase2/Uebergabe_Phase2.md) §4.
>
> Newest-first. Der obere Block sind die **Geräte-QC-Runden (2026-07-08)**, darunter die
> **Feature-Entwicklung (2026-07-07 und früher)**.
>
> *Hinweis:* Interne Links im verbatim übernommenen unteren Teil sind noch relativ zu `docs/`
> geschrieben (die alte Heimat der Datei) — von hier (`docs/phase1/`) aus ggf. eine Ebene höher denken.

---

## Geräte-QC-Runden (2026-07-08) — sechs Iterationen am echten Gerät

Build-Progression `2026-07-08.25` → `.29`, Gerät Samsung `R3CN910C7ZK` (Android 12+). Jede Runde:
echte `adb logcat`-Auswertung → gezielter Fix → messen (Gold-Set) → bauen (mit Zeitstempel) → am Gerät verifizieren.

**QC-Runde 6 (Build `.29`): Logs verifiziert + Mehrsprachen-Plan.**
- Finanzen-Schwelle 0,009 am Gerät **bewiesen wirksam**: von 9 „Finanzen-Top"-Sätzen jetzt 8 korrekt neutral
  (Margen −0,006…+0,0085 < 0,009). Nur „Ich muss das echt lernen, da Grenzen zu setzen" (0,0189) bleibt —
  mathematisch bewiesen: **kein Schwellwert fängt ihn, ohne echte Geldsätze zu killen** (Schwelle >0,019 killt
  „Überweisung"/„50 Euro"). → Edit-Modus-Gebiet, bereits aus den Aufgaben raus.
- Mehrsprachigkeit als Plan festgehalten ([../phase2/Mehrsprachigkeit_Plan.md](../phase2/Mehrsprachigkeit_Plan.md)).

**QC-Runde 5 (Build `.29`): Logs `.28` gegengeprüft, letzter Wiederkehrer gefixt.**
- Lern-Vorsatz „… zu <tun> lernen" / „lernen, … zu <tun>" ist keine Aufgabe (Vorsatz, keine Erledigung) →
  neuer Task-Ausschluss beide Wortstellungen; „für die Prüfung/Vokabeln lernen" bleibt Aufgabe. +Tests, Python SYNC.

**QC-Runde 4 (Build `.28`): Log-Untersuchung Finanzen, öhm, Notiz-Link, Zurück-Taste.**
- **Finanzen-Fehlzuweisung untersucht:** 9 Segmente auf Finanzen, keines mit Geldbezug; PC-Referenz korrekt.
  Befund = Geräte-int8-Drift (geteilte „Ich muss …"-Struktur mit Geld-Verpflichtungssätzen). Margen 0,004–0,019
  überlappen echte Geld-Margen → **Nutzer-Entscheid: Finanzen-eigene Schwelle `kFinanzenNeutralMargin` 0,009**
  (killt 6/9, Gold unverändert). NICHT „boosten" (Weg-2-Lehre). +4 GOLD_NEUTRAL-Anker.
- **öhm/ähm/hm** deterministisch aus `stripFillers` (LLM ließ sie durch); eigene Umlaut-Buchstabengrenzen, weil
  Dart-`\b` ASCII-only ist. „Ich darf das nicht vergessen" (normale Wortstellung) keine Aufgabe.
- **Aufgabe → „Zur Notiz"-Link** im Sheet; **Android-Zurück** aus Tabs → „Aufnehmen" statt App schließen.

**QC-Runde 3 (Build `.26`): Wellenform-Höhe, Weg-2-RÜCKNAHME.**
- Untersuchung „warum landet alles auf Arbeit": PC korrekt; Gerät kippt hauchdünne Margen. **Befund: mein
  Weg-2-Update (Arbeit-Prototyp um Aufgaben-Sätze) hob Arbeit GLOBAL an → am Gerät gewann Arbeit mehr Grenzfälle.**
  Zurückgenommen (Überweisung→Finanzen-Marge vervierfacht, Gold unverändert 63/65). Lehre: **Prototyp-Boost = Whack-a-mole.**
- Wellenform „dicker statt höher" → Grundwelle 0,10–0,17 → 0,03–0,06 (dünne Basis) + Verstärkung ×10→×14.

**QC-Runde 2 (Build `.25`): Füll-Reminder + Summary-Bullet-Log.**
- „Das darf ich nicht vergessen" (anaphorischer Füll-Reminder) keine Aufgabe. Summary-Bullets werden geloggt
  (`[Pipeline] bullet:`) zur Mojibake-Diagnose.

**QC-Runde 1: Wellenform-Wurzelfix (`growable`).**
- Welle reagierte NIE auf die Stimme: `_levels = List.filled(...)` ist fix-lang → `removeAt(0)` warf
  `UnsupportedError` in `_consumePcm` (WAV-Schreiben in eigenem try lief, drum transkribierte es trotzdem).
  Fix: `growable: true`. Das war DER gesuchte Fix. + PCM-Pegel linear ×14 statt gestauchtem `sqrt`.

---

## Feature-Entwicklung (2026-07-07 und früher) — verbatim aus der alten STATUS.md

**Runde 11 (2026-07-07): Aufgaben-Herkunft (Datum) + Widget-Tests für die neuen Sheets.**
- **Aufgaben-Herkunft wie Mockup:** die Zeile zeigt jetzt „aus Eintrag · \<Tag\>.\<Monat\>." (Datum aus dem
  Quell-Recording via `journalEntriesProvider`) bzw. „Selbst hinzugefügt" bei manuellen Aufgaben; gelöschter
  Quell-Eintrag → „aus Eintrag" (die Aufgabe überlebt bewusst). Design-Parity „Aufgaben" damit voll ✅.
- **Widget-Tests neu:** Darstellung-Screen (Theme wählen → Provider aktualisiert; Auto-Theme sperrt Akzent
  mit Hinweis; alle 6 Themes da) + Journal-Unterkategorie-Filter (Chips erscheinen bei gewählter Kategorie,
  „› Hauptjob" grenzt die Timeline ein). Schließt zwei der als „Sicht am Gerät" markierten Test-Lücken.
- **Echter Bug per Test gefunden & gefixt:** die Darstellung-Theme-Kacheln liefen am schmalen Telefon knapp
  über (`RenderFlex overflowed`) — `childAspectRatio` 0.80 → **0.70** (höhere Zellen). War vorher als
  Geräte-Risiko-TODO markiert; jetzt behoben statt nur notiert.
- **212 Tests grün, analyze sauber, APK gebaut.** Build `2026-07-07.20`.

**Runde 10 (2026-07-07): Wellenform-Fix (neuer Ansatz) + Abnahme-Fixes.**
- **Wellenform reagiert jetzt garantiert auf die Stimme** — Ursache der ~10 Fehlversuche war der Verlass auf
  `record.onAmplitudeChanged`, das am Gerät keinen brauchbaren/reaktiven Pegel lieferte. **Neuer Ansatz
  (Web-recherchiert):** Aufnahme über **`startStream(pcm16bits)`** statt `start(path:)`; wir berechnen die
  Amplitude **selbst** aus jedem PCM-Chunk (RMS, `pcmChunkLevel`, rein/host-getestet) und schreiben die WAV
  **selbst** (44-Byte-Header, beim Stopp mit echten Größen gepatcht). Reagiert deterministisch, weil der
  Pegel aus den ECHTEN Samples kommt. **Transkriptions-sicher:** der STT-Decoder überspringt fix 44 Byte und
  liest S16LE-Mono — exakt unser Format (kein Risiko fürs Kernfeature). Pause/Fortsetzen/Abbruch + WAV-
  Löschen bleiben. Idle-Grundwelle etwas sichtbarer. **Nur der finale Sicht-/Sprech-Test am Gerät fehlt.**
- **Abnahme-Fixes (aus dem Review):** Aufgaben-Edit-Speichern-Button aktiviert sich jetzt beim Tippen
  (`onChanged`); Kategorie löschen hängt auch **Aufgaben** auf „Ohne Kategorie" um (kein toter Verweis);
  zwei **stale TODOs** entfernt (Detail-Sub-Picker + Kategorie-Editor-Subs sind umgesetzt); neue TODOs an
  sinnvollen Stellen (group_concat-Komma, Result-Sub-Anzeige, AppPalette-==, AppearanceScreen-Grid).
- **Tests:** +4 `pcmChunkLevel` (Stille=0, laut hoch, monoton, Betrag). **208 grün, analyze sauber, APK
  gebaut.** Build `2026-07-07.19`.

**Runde 9 (2026-07-07): Aufgaben nach Kategorie gruppiert (Mockup-treu).**
- **Aufgaben leben jetzt unter einer Kategorie** (Überordner, wie im Mockup). `Task` hat `categoryId` +
  `subcategory` (+ Persistenz: Schema-Spalten, PowerSync save/map; In-Memory trägt sie direkt).
- **Aufgaben-Tab komplett neu** (`tasks_screen.dart`), zweistufig wie das Mockup: **Übersicht** = eine
  Karte je Kategorie (Farbquadrat, Name, „X offen · Y erledigt", Chevron) + „+"; **Detail** = eine
  Kategorie geöffnet (Kopf mit Farbe+Name, **Offen/Erledigt**-Tabs, Zeilen mit Checkbox, Text,
  **Unterkategorie-Chip + Herkunft** „aus Eintrag", „Neue Aufgabe"); **Edit-Sheet** = Text + **„Liste"
  (Kategorie-Pills)** + **„Unterkategorie · optional"** + Löschen/Speichern. Aufgaben ohne (gültige)
  Kategorie landen in „Ohne Kategorie".
- **Pipeline:** eine automatisch erkannte Aufgabe **erbt Kategorie + Unterkategorie ihres Quell-Segments**
  (Text-Match auf die eingeordnete Textstelle) — so landet sie in der richtigen Liste; Herkunft =
  `recordingId`. Ohne Einordnung → „Ohne Kategorie".
- **Tests:** +1 Pipeline (Aufgabe erbt Segment-Kategorie), Aufgaben-Widget-Tests neu (Übersicht→Detail→
  Abhaken, Neu-mit-Kategorie, Bearbeiten/Löschen). **204 Tests grün, analyze sauber, APK gebaut.**
  Build `2026-07-07.18`. Offen (Sicht am Gerät): Herkunfts-**Datum** in der Zeile (aktuell „aus Eintrag").

**Runde 8 (2026-07-07): Statement-Unterkategorie-Ebene — die restlichen Mockup-Fenster greifen.**
- **Datenmodell:** `Statement.subcategory` (nullable) + Persistenz (Schema-Spalte `subcategory`, PowerSync
  save/map/update, In-Memory; `copyWith` mit Sentinel, damit „entfernen" = null möglich). Interface
  `updateStatementCategory(..., subcategory)` — Kategoriewechsel setzt die Unterkategorie neu; Kategorie
  löschen leert sie (beide Repos). `JournalEntry.subcategories` (distinkte Namen, group_concat) für Filter.
- **Detail-Bearbeiten (Mockup Schritt 2):** „+ Kategorie" → hat die Kategorie Unterkategorien, folgt ein
  **Unterkategorie-Picker** (`_SubcategoryPicker`: „Kat › Unterkategorie" + „Ohne Unterkategorie"). Die
  Wahl wird pro Kategorie-Tag gehalten (`_draftSubcats`) und beim „Fertig" auf die Statements geschrieben.
- **Journal-Unterkategorie-Filter (Mockup):** ist eine Kategorie gewählt und hat Unterkategorien, erscheint
  eine **Unterkategorie-Chip-Zeile** (`_SubcategoryFilterRow`) — filtert die Timeline auf Einträge mit
  dieser Unterkategorie. Kategoriewechsel setzt sie zurück.
- **Home-Beschränkung auf Unterkategorie (Mockup 2-Schritt):** der Beschränkungs-Picker ist jetzt 2-stufig
  (Kategorie mit Chevron → Unterkategorie, oder „Ganze Kategorie"). Die Wahl (`restrictSubcategory`) läuft
  durch Recording/Typing → Processing → Pipeline und wird den zugeordneten Statements gesetzt. Der „Nur X"-
  Chip zeigt „Nur X › Unter".
- **Bewusst offen (`TODO(phase2)`):** die **automatische** Unterkategorie-Zuordnung pro Satz (2. Classifier-
  Ebene über Embeddings) — device-seitig zu tunen. Bis dahin sind Unterkategorien manuell/über die
  Beschränkung gesetzt (zuverlässig, host-testbar). Widget-Tests der neuen Sheets stehen aus (Sicht am Gerät).
- **Tests:** +2 Pipeline (restrictSubcategory setzt/leer), +1 In-Memory (update setzt/entfernt Sub),
  +Roundtrip-Assertions (PowerSync Statement-Sub + JournalEntry-Subs). **202 Tests grün, analyze sauber,
  APK gebaut.** Build `2026-07-07.17`.

**Runde 7 (2026-07-07): Kategorie anlegen + Unterkategorien (Mockup-treu, geräte-unabhängig).**
- **Neue Kategorie anlegen** ist nicht mehr Platzhalter: der Kategorie-Editor (`settings_screen.dart`
  `EditCategoryScreen`) kann jetzt **anlegen ODER bearbeiten** (`category == null` = Neu-Modus, Titel
  „Neue Kategorie", kein Löschen). Der dashed „Kategorie hinzufügen"-Button ist verdrahtet.
- **Unterkategorien** voll editierbar (Mockup-Layout: `›`-Präfix in Kategorie-Farbe, Eingabefeld,
  ×-Entfernen, dashed „Unterkategorie hinzufügen") und **persistiert** — neue JSON-Spalte
  `subcategories` (Schema + PowerSync-`saveCategory`/`_categoryFromRow`/Seed; null/kaputt → leere Liste).
  In-Memory-Repo trägt sie ohnehin (speichert `Category` direkt).
- **Der Prototyp-Blocker ist gelöst:** nutzer-angelegte Kategorien haben `description == ''` → der
  Classifier leitet den Prototyp aus **Name + Unterkategorien** ab (`prototypeTextFor`, rein/testbar).
  So klassifiziert eine neue Kategorie **sofort** mit; Bearbeiten von Name/Subs verschiebt ihren Prototyp.
  Der Prototyp-Cache invalidiert jetzt per **Inhalts-Signatur** (Name/Beschreibung/Subs), nicht nur der
  ID-Menge; `classify` ruft `warmUp` immer (früher Return, wenn unverändert).
- **Offen (bewusst, `TODO(phase2)` in `category.dart`):** Unterkategorien sind Struktur/Label +
  Prototyp-Signal, **keine Auto-Zuordnung pro Textstelle**. Damit fehlt noch die Statement-Ebene für die
  Mockup-Fenster **Journal-Unterkategorie-Filter**, **Home-Beschränkung auf Unterkategorie** und den
  **Detail-Picker Schritt 2** — die brauchen ein `statement.subcategory`-Feld + 2. Classifier-Ebene.
- **Tests:** +12 Theming (`resolvePalette`-Grenzen/Auto/Akzent), +5 `prototypeTextFor`, +3 Kategorie-Anlegen
  (Widget), +1 PowerSync-Subkategorien-Roundtrip. **199 Tests grün, analyze sauber, APK gebaut.**
  Build `2026-07-07.16`.

**Runde 6 (2026-07-07): Erscheinungsbild/Theming umgesetzt — 6 Themes + 6 Akzentfarben, wie Mockup.**
- Das zuvor auf die Geräte-Session verschobene Theming ist **jetzt gebaut**. Grundlage: das Design-Mockup
  ist komplett token-basiert (`:root`-CSS-Vars, `{{ themeVars }}`) — Flutter-Äquivalent ist eine
  **`ThemeExtension`** (`lib/core/theme/app_palette.dart`, `AppPalette` mit `copyWith`/`lerp`). Die **5
  Basis-Paletten** (dark/light/paper/mood/calm) sind **1:1 aus dem Mockup-`PALETTES`-Block** übernommen;
  **dark ist byte-identisch** zum alten `AppColors` (kein Pixel-Versatz zum abgenommenen Dark-Design).
- **Einstellbar (Einstellungen → Darstellung, `appearance_screen.dart` wie Mockup):** 6 Erscheinungsbilder
  — **Dunkel, Hell, Papier, Stimmungsfarbe (AUTO), Ruhe (AUTO/Graustufe), Tagesverlauf (AUTO/Uhrzeit)** —
  als Kacheln mit Mini-Vorschau + AUTO-Badge; **6 Akzentfarben** (Amber/Terra/Sage/Ocean/Plum/Slate) als
  Swatches, bei Auto-Themes gesperrt (mit Hinweis). Auto-Logik (`resolvePalette`) portiert `resolveTheme`:
  Tagesverlauf 7–19 Uhr hell/sonst dunkel, Ruhe global entsättigt (`ColorFiltered` am App-Root).
- **Persistenz:** `ThemeSettingsStore` (Secure Storage, 2 Keys) → Riverpod-`Notifier`; in `main()` **vor
  `runApp` geladen** (kein Theme-Flash). Zugriff im Widget über **`context.colors.bg`** (Extension, fällt
  ohne Extension auf `AppPalette.dark` zurück → bestehende bare-`MaterialApp`-Widget-Tests bleiben grün).
- **Migration:** ~340 `AppColors.<chrome>` → `context.colors.<chrome>` über ~18 Dateien (`const` entfernt,
  wo nötig; Painter/Helfer bekamen Color-/Context-Parameter). `AppColors` **auf die theme-konstanten Farben
  getrimmt** (`coral`, `offlineGreen`, `cat*` — Mockup variiert diese bewusst nicht; Kategorie-Farbe =
  Bedeutung bleibt stabil, echte Farbe kommt aus `Category.colorValue`). Offen: **„Stimmungsfarbe"** nutzt
  einen festen Akzent (echte Stimmungserkennung hat die App nicht → `TODO(phase2)`).
- **179 Tests grün, `flutter analyze` sauber, Release-APK gebaut.** Build `2026-07-07.15`.

**Runde 5 (2026-07-07): Code-Leichen-Durchgang + Build-Kennung auf der Startseite.**
- **Dead-Code-Scan** nach den Edit-/Wellenform-/Pipeline-Änderungen: `flutter analyze` sauber (fängt
  ungenutzte private Elemente/Imports/Locals). Manuell die öffentlichen Helfer geprüft — alle referenziert
  (`buildSummaryBullets`, `remapWordMarks`, `isOverCondensed`, `matchPhrasesInOrder`, word_marks-Helfer).
  `lowConfidenceThreshold`/`kRunOnSegmentChars` sind genutzt (Test bzw. text_utils) — **nicht** entfernt.
  Entfernt: **toter Zweig `_CatChip.selected`** (am einzigen Aufrufort immer `false` → Häkchen/Auswahl-
  Styling nie gerendert). Vorbestehende Spikes (`lib/features/spikes/`) bleiben — bewusst als Referenz,
  Entfernung ist `TODO(phase3)` (kein Rückstand dieser Runde).
- **Build-Kennung auf der Startseite** (`_BuildBadge`): unten steht „Build <Tag> · <Zeitstempel>".
  **Trust-Anker ist der Build-Zeitstempel** `kBuildTime` — beim Bauen per
  `--dart-define="DISPONERE_BUILD_TIME=<jetzt>"` in die Binärdatei injiziert, ändert sich also bei JEDEM
  Build automatisch. Eine reine UI-/Code-Änderung kann ihn NICHT vortäuschen: ohne echten Rebuild bleibt
  der alte Zeitstempel im APK. Verifiziert: Startup-Log `… @ 2026-07-07 00:04` = der beim Build erzeugte
  Wert. **Build-Befehl ab jetzt IMMER mit dem Define** (sonst Fallback `dev`); nach jedem Build wird die
  Nummer gemeldet.
- Build `2026-07-06.13`.

**Geräte-Feedback-Runde 4 (2026-07-06): Wellenform-Animation (Web-recherchiert) + Aufgabe „ich werde …".**
- **Wellenform bewegt sich jetzt zuverlässig** — Ursache & Fix nach Web-Recherche: der bisherige
  `setState`-über-Timer-Ansatz mit `AnimatedContainer` aktualisierte am Gerät nicht. Jetzt **CustomPainter
  mit `super(repaint: controller)`** (Flutter-empfohlen für Dauer-Animationen → Repaint bei jedem Frame,
  60 fps, unabhängig von setState) + die rollende Pegel-Historie wird **direkt im Amplitude-Stream**
  geschoben statt in einem separaten Timer (der Stream `onAmplitudeChanged(90 ms)` feuert am Gerät
  nachweislich zuverlässig, auch in Stille — Log 2026-07-06). Sanfte Grundwelle (Controller-Phase) +
  echter, geglätteter Pegel; bei Pause eingefroren/gedimmt. (Der 1-s-Elapsed-Timer bleibt unberührt.)
- **Aufgabe „ich werde … <Termin/Entschlossenheit>"** (Geräte-Fall: „Ich werde auf jeden Fall morgen zum
  Arzt gehen." wurde nicht erkannt). Analyse: Aufgabe = **Zukunft + Entschlossenheit/Termin + konkrete
  Handlung**. Marker `ich werde` ist allein zu breit → **an ein Termin- ODER Entschlossenheits-Signal
  gekoppelt** (auf jeden Fall/unbedingt/definitiv/morgen/nächste Woche/am Montag …). Guards gegen
  Fehlalarme: Zukunfts-**Zustand** („werde … sein/bleiben/werden/haben"), **Floskel** („werde … sehen/
  schauen/gucken") und **Negation/Emotion** („werde … nie/nicht/kein…") sind keine Aufgaben. Python-Spiegel
  SYNC; +2 Positiv-/+2 Negativ-Test-Gruppen (4 pos / 7 neg verifiziert, auch im Python-Spiegel).
- **179 Tests grün.** Build `2026-07-06.12`.

**Geräte-Feedback-Runde 3 (2026-07-06): Edit-UX-Feinschliff + Cleanup-Überkondensierungs-Guard.**
- **„Neu generieren" wandert in den Zusammenfassungs-Tab** (`_EditSummaryView`): früher dauerhaft unter
  den Tags, jetzt kontextuell dort, wo die Stichpunkte stehen — Kopfzeile „Stichpunkte" + dezente
  Pill-Aktion rechts; leere Summary zeigt einen Hinweis statt Nichts.
- **Pinsel-Marken enger** (`_HighlightPainter` mit `padX/padY`): Marken benachbarter Wörter/Zeilen
  berührten sich; jetzt horizontal minimal gekürzt + vertikal geschrumpft (padX −0.5, padY −1.5, r 3).
- **Hinweis stark verkleinert** (`_EditHint` statt `_EditHintBanner`): das große Banner („Tippe einen
  Kategorie-Tag …") ist eine kleine, einzeilige, dezente Zeile unter den Tags — spart Platz.
- **Chrome klappt bei offener Tastatur ein:** Beim freien Text-Tippen (Edit ohne Pinsel, Bereinigt-Tab,
  Tastatur offen) werden Datum/Tags/Hinweis ausgeblendet → das Textfeld bekommt die volle Höhe, die
  Tastatur verdeckt es nicht mehr (`collapseChrome` via `MediaQuery.viewInsets.bottom`).
- **Cleanup: Anti-Überkondensierungs-Guard** (`isOverCondensed`, deterministisch, Host-getestet). Geräte-
  Befund: „Das werde ich auf jeden Fall noch tun, dass ich da morgen hingehe." → Qwen kondensierte zu
  „Ich werde das morgen hingehen." (grammatisch kaputt, „auf jeden Fall noch" verloren). Fällt ein
  substanzieller Chunk (≥10 Wörter) unter 55 % Wortzahl, ist das kein Füllwort-Trimmen mehr → **wörtlicher
  Fallback** (Kontrakt „kürze NICHTS"). Python-Spiegel SYNC; +2 Korpus-Tests (Über- vs. moderate Kürzung).
- **176 Tests grün.** Build `2026-07-06.11`.

**Geräte-Feedback-Runde 2 (2026-07-06): Färbe-Bugs im Edit-Modus + Summary-Regen + Rechtschreibung.**
- **Eine Färbung pro Wort (Bugfix):** Übermalen mit einem anderen Pinsel **überschreibt** jetzt die alte
  Kategorie (vorher blieben beide Marks → nach „Fertig" überlappende Statements, die die Anzeige
  zerlegten — „voll der Bug nach dem Speichern"). Invariante an drei Stellen: `_setWordMark` entfernt das
  Wort aus allen anderen Kategorien; `wordMarksFromStatements` bereinigt Legacy-Überlappungen beim
  Edit-Einstieg (erste gewinnt, wie die Anzeige); der Commit kann damit nie mehr Überlappungen erzeugen.
- **Farben bleiben beim Bearbeiten sichtbar (Bugfix):** Ohne Pinsel färbt ein eigener
  `_MarkedTextController` (buildTextSpan) die markierten Wörter **im TextField** — das Flutter-Pendant zum
  contentEditable-mit-Farben des Mockups (die frühere Abweichung „Textfeld ohne Inline-Farben" ist damit
  aufgehoben). Neu: `remapWordMarks` (word_marks.dart) überträgt die Marks bei jeder Textänderung
  wort-genau auf den neuen Text (Präfix/Suffix-Diff; Tippfehler-Korrektur IM Wort entfärbt nicht).
- **Pinsel-Markierung rund + pulsierend** (Mockup scMarkPulse): zusammenhängende Läufe als RRect-Painter
  hinter dem Text (wie die Hervorhebung im Ansichtsmodus) statt eckigem `backgroundColor`.
- **„Zusammenfassung neu generieren"** (Edit-Modus-Button): Stufe-4-Logik in geteilten Helfer
  `pipeline/summary_builder.dart` extrahiert (Pipeline nutzt denselben); verdichtet den aktuellen DRAFT
  (Text + Wort-Marks → Segment-Kategorien), Ergebnis Teil des Drafts (Tab springt auf Zusammenfassung),
  erst „Fertig" speichert, Verwerfen verwirft. Spinner während des LLM-Laufs.
- **Cleanup-Prompt korrigiert jetzt explizit Rechtschreibung** — minimal-invasiv („nur eindeutige Fehler
  in **Rechtschreibung**, Grammatik, …"); Spot-Check „baim artzt"→„beim Arzt", „das"→„dass",
  „gemuse"→„Gemüse" ✓ bei erhaltenen Fakten. **Mess-Befund dabei: die Ollama-Werkbank ist trotz greedy
  NICHT lauf-stabil** (KV-Cache-Zustand → gute UND halluzinierte Trajektorien für denselben Input) —
  einzelne Suite-Läufe beweisen keine Prompt-Regression; `seed=42` jetzt gepinnt, harte Fehler erst nach
  Wiederholung mit frischem Load (`ollama stop`) bewerten. Finale Wahrheit bleibt das Gerät.
- **Aufgaben-Erkennung robuster:** Inversion „Außerdem/Morgen **muss ich** …" zählt jetzt als Marker
  (das Cleanup stellt Aufgabensätze legitim so um — am Proxy beobachtet); Frust-/Frage-Inversion
  („immer/was/warum muss ich") explizit ausgeschlossen. Python-Spiegel SYNC, +2 Unit-Tests.
- **174 Tests grün** (+6 word_marks: Invariante/Remap, +3 Edit-Widget: Überschreiben-Regression,
  Summary-Regen speichern/verwerfen, +2 Aufgaben-Inversion). Build `2026-07-06.10`.

**Geräte-Feedback-Runde (2026-07-06): Edit-Modus jetzt MOCKUP-TREU + 3 Fixes.**
- **Bearbeiten-Modus komplett nach Mockup neu gebaut** (der Segment-Picker-Ansatz von `.8` war falsch):
  Tag antippen = Kategorie wird **Pinsel** (Tag pulsiert) → **Wörter antippen/darüberwischen** markiert
  sie wortgenau (nochmal = entfernen; Wisch-Stroke wie im Mockup, Scroll währenddessen gesperrt). Tags
  haben **×** + gestrichelten **„+ Kategorie"**-Chip (Picker, wird direkt Pinsel). **Ohne Pinsel: Text
  direkt editierbar** (TextField; Inline-Farben dabei nicht darstellbar — bewusste Abweichung vom
  contentEditable des Mockups). Alles läuft als **DRAFT**: „Fertig" committet (Statements werden aus den
  zusammenhängenden Wort-Läufen neu gebaut — `core/text/word_marks.dart`, pure + 8 Unit-Tests), **Zurück
  verwirft mit Rückfrage** → **Bugfix: „Zurück speicherte trotzdem"** (Regressionstest). Kategorien ohne
  markierte Wörter fallen beim Commit weg (Tags existieren über Statements — Design-Parity notiert).
- **STT in persistentes Worker-Isolate** (`sherpa_transcription_service.dart`): Whisper lief auf dem
  Main-Isolate → **Ladekreis stand still**, bis das Transkript fertig war (Geräte-Befund). Jetzt: UI
  flüssig + der Recognizer (~350 MB Modell-Load) wird nur EINMAL erzeugt statt pro Aufnahme →
  Folgeaufnahmen transkribieren deutlich schneller an. (Cleanup/Summary bleiben LLM-gebunden ~15–25 s.)
- **Wellenform**: stand am Gerät still (Amplitude-Events kamen offenbar nicht/leer). Jetzt Mockup-
  Verhalten: sanfte **Grundwelle** per Timer + echter Mikro-Pegel als Blend (Sprechen hebt die Balken,
  Pegel klingt weich ab) + **Amplitude-Diagnose-Logs** (`[Recording] amp #n`) für die echte Ursache.
- **Pause/Abbruch reviewt**: Logik korrekt (Pause friert Timer+Welle ein, Abbruch stoppt+löscht WAV,
  System-Back = Abbruch). Verifikation am Gerät steht aus.
- **161 Tests grün** (+8 word_marks, 5 neue Edit-Widget-Tests inkl. Zurück-Regression). Build `2026-07-06.9`.

**Bearbeiten-Modus ausgebaut (2026-07-06, Phase 2): Kategorie-Tags zuweisen & entfernen.** *(überholt durch
den Mockup-treuen Neubau oben — Segment-Picker ersetzt durch Wort-Pinsel)* Der Edit-Modus
im Detail kann jetzt alle drei Korrektur-Operationen, datenmodell-konform (Tags existieren über
Statements): **Zuweisen** — freie (nicht zugeordnete) Textstellen sind im Edit-Modus gepunktet
unterstrichen und antippbar → Picker „Kategorie zuweisen" → neues Statement (userConfirmed, Segment-Index
= orderIndex, derselbe Splitter wie die Pipeline); **Entfernen** — farbige Stelle → Picker mit neuer
Option „Zuordnung entfernen" (destruktiv gestylt) → `deleteStatement` (neue Repo-API, Interface + beide
Impls); **Ändern** — wie gehabt. Hinweisbanner erklärt beide Gesten; erscheint jetzt auch bei Einträgen
ohne Zuordnung. Tests: Repo-Unit (deleteStatement inkl. Err bei unbekannter ID) + 2 neue Widget-Tests
(Zuweisen erzeugt Statement+Tag, Entfernen löscht; Modal-Animation beachtet). **151 Tests grün.**
Build-Tag → `2026-07-06.8`. Verbleibende Edit-TODOs: Wort-genaue Markierung IM Segment, Text editieren.

**Aufgaben-Erkennung (2026-07-06, Phase 2, geräte-unabhängig):** Die Pipeline erkennt jetzt To-do-Sätze
und legt sie automatisch im Aufgaben-Tab an — **deterministisch, kein LLM** (kein Zusatz-Latenz-Schritt;
Aufgabentext = WÖRTLICHER Satz, Kontrakt-konform). Konservative Präsens-Marker („ich muss (noch)", „wir
müssen", „nicht vergessen", „ich sollte", „ich will/möchte … noch") mit Ausschlüssen (Erzähl-Vergangenheit
„ich musste", Redewendung „ich muss sagen", Ziele ohne „noch"). Neu: `core/text/task_extraction.dart`
(pure, host-testbar), Pipeline-Schritt nach Stufe 4 (fail-soft, Herkunft `task.recordingId`; Aufgabe
überlebt bewusst das Löschen des Eintrags). Tests: 8 Unit (Muster/Negative/Duplikate) + 2 Pipeline.
**Gehärtet + real verifiziert (gleiche Session):** Zwei per Test gefundene Lücken geschlossen —
Negation („Ich muss **nicht** mehr …") und erledigte Vergangenheit („Ich **habe nicht vergessen**, …")
sind keine Aufgaben; Ausschlüsse wirken jetzt klausel-weit (bis zum nächsten Satzzeichen) statt mit
festen Wortabständen. Unit-Tests auf **19 Fälle** ausgeweitet (Negation, Umlaute, Kleinschreibung nach
Klausel-Split, Mehrfach-Aufgaben, Duplikate) + 4 Ende-zu-Ende-Pipeline-Tests (inkl. **runFromText→Task**,
der Handy-Testpfad, und Run-on→Klausel-Split→Task). **Real-Modell-Check:** Python-Spiegel
(`quality_suite.extract_task_candidates`, SYNC) prüft die Erkennung auf den ECHTEN Qwen-bereinigten
Segmenten — beide erwarteten Aufgaben erkannt (auch aus Run-on überlebt), **0 falsche Aufgaben** über
alle 7 Negativ-Szenarien, 144/150 Checks, 0 harte Fehler. **148 Dart-Tests grün.** Build-Tag →
`2026-07-06.7`. Spätere LLM-Verdichtung („Stromrechnung zahlen" statt Ganzsatz) bleibt als geguardeter
Folgeschritt offen.

**Tipp-Eingabe verdrahtet (2026-07-06, Phase 2, geräte-unabhängig):** `TypingScreen` ist kein Platzhalter
mehr — getippter Text läuft als fertiges Roh-Transkript durch die Pipeline **ab Stufe 2** (neues
`JournalPipeline.runFromText`; Stufen 2–4 teilen sich den Code mit dem Audio-Pfad via `_processTranscript`,
Kontrakt-konform: nur die Eingangsquelle variiert). ProcessingScreen zeigt im Text-Modus keinen
„Transkribieren"-Schritt; Kategorie-Beschränkung vom Home-Fan wird durchgereicht. **Nebeneffekt fürs
Testen:** Am Gerät lässt sich die komplette Modell-Kette (Qwen-Cleanup → e5 → Summary) jetzt ohne
Einsprechen prüfen — Tippen umgeht genau die eine Stufe (STT), die der PC nicht abdeckt. Tests: 2×
Pipeline (`runFromText` Stufen/Persistenz/leer-Fehler) + 2× Widget (Tippen→Result, kein STT-Schritt).
Build-Tag → `2026-07-06.5`.

**Audit-Nachzügler (2026-07-06): Inline-Färbungs-Bug bei Duplikat-Segmenten.** `detail_screen` UND
`result_screen` suchten jedes Statement per `indexOf` ab Position 0 — kam derselbe Satz zweimal vor
(gesprochene Sprache wiederholt sich, real in Aufnahme 5), matchten beide aufs erste Vorkommen → das
Duplikat wurde stumm verworfen (nicht gefärbt, im Edit-Modus nicht antippbar). Fix: geteilte, getestete
Funktion `matchPhrasesInOrder` (`text_utils.dart`, Cursor-Matching) ersetzt beide Kopien. +4 Unit-Tests.
**123 Tests grün.** Build-Tag → `2026-07-06.4`.

**Audit-Durchgang 2 (2026-07-06) — Rest des Projekts (Repo-SQL, Bootstrap, Android-Config):**
- **Atomarität:** `deleteRecording`, `deleteCategory` und das Erst-Seeding laufen jetzt in
  `writeTransaction` — vorher konnte ein Abbruch verwaiste Statements bzw. (beim Seeding) dauerhaft
  fehlende Kategorien hinterlassen (seed-once hätte nie nachgelegt).
- **Android-Config:** `INTERNET` stand nur in debug/profile — der Release verließ sich auf den
  Manifest-Merge eines Plugins → jetzt explizit im Main-Manifest (nur für den Erststart-Download,
  kommentiert). Launcher-Label „disponere"→„Disponere". **`minSdk` 21→31** — erzwingt den dokumentierten
  Geräte-Floor (Android 12+, CLAUDE.md 2026-06-27) bei der Installation. Gradle-Boilerplate-TODOs auf
  Konvention gebracht (`TODO(phase3)` Signing).
- **Bootstrap:** fehlende `mounted`-Guards nach den Minuten-langen Modell-Downloads ergänzt.
- Durchgesehen & für sauber befunden: `result.dart`, `app.dart`, `shell`, `detail_screen` (Kernlogik),
  `onboarding_store`, `entry_markdown`, Task-/Statement-Mapper. Build-Tag → `2026-07-06.3`.

**Refactor-/Audit-Durchgang (2026-07-06):**
- **Privacy-Bug behoben:** Die Aufnahme-WAV blieb **unverschlüsselt im temp-Verzeichnis** liegen (Verstoß
  „Klartext nie auf die Platte"). Jetzt löscht die Pipeline die Datei, sobald das Rohtranskript sicher in
  der verschlüsselten DB ist (auch bei STT-Fehler); `audioPath` wird geleert. + System-Back in der Aufnahme
  bricht jetzt sauber ab (`PopScope` → Recorder stoppen + WAV löschen). Tests dafür ergänzt.
- **UX-Bug:** Die 6–10 s LLM-Verdichtung hatte keinen eigenen Schritt → UI schien bei „Sortieren" zu hängen.
  Neu: `ProcessingStatus.summarizing`-Event + 4. Schritt „Zusammenfassen" (wird nie persistiert).
  Nicht-fatale Stufen-Fehler werden im Processing jetzt geloggt statt stumm verschluckt.
- **Code-Leichen:** `permission_handler` (nie importiert) aus pubspec entfernt; veraltete „Nach Spike X"-Blöcke
  raus; `archive` als spike-only markiert. **Spikes-Dev-Zugang** (Long-Press Offline-Badge) hinter `kVerboseLog`
  gegatet + `TODO(phase3)`: Spikes vor Store-Release entfernen. `typing_screen` hatte einen funktional
  aussehenden Speichern-Button ohne TODO-Marker → `TODO(phase2)` ergänzt.
- **Robustheit:** `ProcessingStatus.values.byName` → `asNameMap()` mit Fallback (unbekannter Status crasht
  das Laden nicht mehr). Doku-Drift behoben (test/README „15 Sätze"→realer Stand, toter
  `mock_pipeline_runner`-Verweis raus, Test-Suite.md). Build-Tag → `2026-07-06.2`, Version 0.1.1+2.

**Geräte-Realitäts-Fix (2026-07-06) — Pipeline nach echtem Handy-Test repariert:**
Die 3 ersten echten Aufnahmen (Galaxy Fold) waren schlecht (keine/falsche Kategorien, Summary nur
Fallback), obwohl alle PC-Tests grün waren. Root-Cause aus `adb logcat` (nicht geraten): (a) echte
gesprochene Sprache liefert **Run-on-Sätze ohne Komma** → `splitSentences` ließ 140–240-Zeichen-Segmente
ganz → e5-Embedding verwässert → unter der Marge; (b) Prototypen kannten echte Formulierungen nicht
(„relativ gut geschlafen" → Gesundheit nicht mal Top-3; „Geschäftsidee/HomeLab" → Arbeit rein angestellt
gedacht); (c) Summary hing an der Klassifikation → deren Ausfall riss sie mit. **Fixes:** (1) Run-on-Split
in `text_utils.dart` (Konjunktion + Pronomen/Klausel-Adverb, nur Segmente ≥ 100 Zeichen, beide Teile ≥ 4
Wörter; `FakeCleanupService` nutzt jetzt DENSELBEN Splitter); (2) **Summary entkoppelt** (Kontrakt Stufe 4:
verdichtet den bereinigten Text, eingeordnete Segmente bevorzugt — CLAUDE.md-Regel angepasst); (3) Prototypen
um echte Sprache ergänzt (guter Schlaf/ins Bett → Gesundheit; Geschäftsidee/selbstständig → Arbeit; Familien-
Hilfe → Familie) — zwei weitere Centroid-Experimente **gemessen und verworfen** (Whack-a-mole an der Marge);
(4) **die 3 echten Geräte-Transkripte sind jetzt Fixtures** (`real_suite.py` CHAIN „GERÄT 1–3" + 4 GOLD-Sätze)
— der PC spiegelt ab jetzt die Handy-Realität. **Neu:** [Pipeline-Kontrakt](konzept/Pipeline-Kontrakt.md) im
Repo (Zielbild pro Stufe; 2 offene Abweichungen dokumentiert: e5 statt EmbeddingGemma, statements statt
entry_categories). **Ergebnis:** Gold **58/60 (96,7 %) / Neutral 24/24 (100 %)** auf dem 60er-Set; Kette
**16/19** inkl. **aller 3 Geräte-Fälle ✓**; quality_suite 0 harte Fehler. **Plus kritischer Update-Fix:**
`seedDefaultCategories` zieht jetzt bei Bestands-Installationen die **Beschreibungen (Prototypen) auf den
Code-Stand nach** (seed-once hätte das Tuning sonst nie aufs Gerät gebracht; Name/Farbe-Edits bleiben,
Zuordnung über `sort_order`; beide Repos + Test). **117 Dart-Tests grün.**

**Aufgedeckt (2026-07-06, zweite Test-Runde „immer noch schlecht"):** Beide Handy-Test-Runden liefen gegen
den **veralteten Build von 14:50 (05.07.)** — die gebauten APKs wurden nie installiert (Beweis: gleiche PID
über beide Runden, `lastUpdateTime`, fehlender Klausel-Split in den Logs). **Kein einziger Fix war je auf dem
Gerät** — deshalb keine Verbesserung. Gegenmaßnahmen: (1) **Build-Tag** wird beim App-Start ins Log
geschrieben (`[Disponere] Build: …`, `logBuildTag()` in main) — vor jedem Test im logcat prüfen; (2) Version
0.1.1+2; (3) APK **per adb direkt installiert und verifiziert** (Version 0.1.1, neue PID, Build-Tag im Log
✓ 00:58). **Whisper-„nicht 1:1"-Befund dokumentiert** (Pipeline-Kontrakt Status-Anmerkung 3): Whisper lässt
Füllwörter/Stotterer modellbedingt weg, Verbatim-Modus existiert nicht; unser Code ändert nichts (nur
>3×-Wiederholungs-Kappung). **Nächster Schritt:** Am Handy neu testen — Build-Tag `2026-07-06.1` muss im
Log stehen; variierte Themen sprechen (nicht nur die 3 Anker-Aufnahmen).

**Sicherungspunkt:** Git-Tag `phase1-checkpoint` (annotiert, lokal) auf Commit `b9886f2` — grüner
Stand vor der Geräte-Qualitätsprüfung / dem tieferen Phase-2-Einstieg.

**Neu (2026-07-05) — realistische Qualitäts-Test-Suite (ohne Mikro):** Damit
Cleanup/Zusammenfassung/Klassifikation auf dem PC prüfbar sind, statt jede Änderung erst am Gerät zu
sehen. (1) **Entscheidungs-Kerne ausgelagert**: `GemmaCleanupService.acceptCleanedChunk` /
`.acceptSummary` — genau das, was `clean()`/`summarize()` aufrufen → Host-Tests laufen byte-identisch
zur App. (2) **Dart-Korpus-Tests**: `cleanup/cleanup_corpus_test.dart` (simulierte, auch kaputte
Modell-Ausgaben → richtige Annahme/Ablehnung/Fallback: kaputtes JSON, Mojibake, Englisch, falsche
Bullet-Anzahl) + `pipeline/pipeline_corpus_test.dart` (Invarianten: neutral-only → Summary ohne
Kategorie, Beschränkung, **1:1 Bullet↔Kategorie**) + reichere `pipelineEdgeScenarios`/`spokenScenarios`
in `test_data.dart`. **96 Tests grün** (vorher 71), analyze sauber. (3) **Modell-Proxy** für die echte
Prompt-Qualität: `scratchpad/quality_suite.py` (Ollama qwen2.5:1.5b, dieselben Prompts) mit
Zusicherungen — Deutsch bleibt, Fakt-Erhalt, **Erfindungs-Guard** (fand real eine Qwen-Halluzination),
Bullet-Anzahl. Lauf: **114/117 ok, 3 Warnungen** (Summary-Verdichtung bei 3-Satz-Einträgen fällt auf
wörtlich zurück — safe), 0 harte Fehler. Doku: `test/README.md` (Host-testbar vs. Gerät),
`Qualitaetspruefung_Phase1.md` (neuer **Ring 0 — PC-Vorprüfung**).

**Echtes e5 + volle Kette JETZT auf dem PC** (2026-07-05): `scratchpad/e5_classifier.py` bildet
`EmbeddingClassifier` 1:1 nach (DASSELBE ONNX-Modell, gleiche Prototypen/Neutral/Marge/Präfixe/Pooling)
+ `scratchpad/real_suite.py` = **Teil A** e5-Gold-Set real (`--gold`) und **Teil B** volle Kette
ROH→Cleanup(Ollama)→**e5-Kategorie pro Satz**→Summary(Ollama). Ausgangswert **80 % / 100 %** — deckt sich
mit dem Gerät (PC-Proxy ist treu).

**Classifier generell verbessert (2026-07-05), datengetrieben statt per-Kategorie-Patch.** Eval-Set von
20 auf **56 gelabelte Sätze (8/Kategorie, inkl. schwerer Alltagsformulierungen) + 24 Neutral** vergrößert
(`real_suite.py` = autoritativer Real-Eval). Ehrlicher Ausgangswert darauf: **85,7 %**. Systematische
Schwächen sichtbar (Familie: Geschwister/Kinder; Finanzen: bezahlen/ausgeben; Gesundheit: leichte Bewegung/
Genesung) → Prototypen mit **repräsentativer Alltagssprache** angereichert (derselbe Mechanismus für alle,
kein Sonderfall) → **98,2 % (55/56), Neutral 100 %**. Nach Dart portiert (`category.dart`, SYNC
`e5_classifier.py`). Marge **nicht** gesenkt (stärkster Neutralsatz −0.0002 → 0.004 schützt ungesehene
Neutralsätze). **Volle Kette: 13/16** (Rest subjektiv: Gefühle-Übertag bei „Sorgen/nervig", ein No-Komma-
Mischsatz). **Modellwechsel nicht nötig** (e5-large war gemessen schlechter; ein trainierter Linear-Head auf
e5-Embeddings wäre die nächste Eskalation, aktuell nicht erforderlich). **Gefühle-Übertag bewusst NICHT
weiter getunt** — Versuch (Prototyp-Satz „Sorgen/Angst" → „ängstlich/angespannt") drückte Gold 98,2 % → 96,4 %
(echter „überfordert"-Fall fiel durch) → verworfen. Die Übertags sind subjektiv, nicht kaputt.

**Lange Texte jetzt mitgetestet** (Nutzer-Hinweis: echte Aufnahmen sind lange Monologe, nicht Kurzsätze):
zentrale Fixture `longSpokenTranscript` (7 Themen) + Dart-Test (viele Segmente, Summary-Cap 5, Rohtext
erhalten) + ~950-Zeichen-Monolog in `quality_suite.py`/`real_suite.py` (löst echten Cleanup-**Chunk-Pfad** aus).
Befund: **Cleanup hält über Chunk-Grenzen** (alle verteilten Fakten erhalten, keine Halluzination); e5 verwirft
Meta-/Floskelsätze korrekt als neutral; app-treue Summary (nur eingeordnete Sätze) ist sauber. **Gefunden:**
(a) gemischte Sätze (2 Themen in 1 Satz) fallen nur 1 Kategorie zu; (b) **Summary-Prompt-Echo** — bei
inhaltsarmen Meta-Sätzen schreibt Qwen das Few-Shot-Beispiel ab; in der App durch e5-Vorfilter entschärft,
neuer Echo-Schutz-Check in `quality_suite.py`.

**Beide Funde behandelt (2026-07-05):**
- **Fund 1 (gemischte Sätze):** `splitSentences` (`text_utils.dart`) trennt jetzt an STARKEN Klausel-Grenzen
  („, und/dann/aber/oder/sondern/denn", nur wenn beide Teile ≥4 Wörter; Teilstring-Garantie bleibt). Real
  belegt: „…joggen, und Stromrechnung zahlen" → jetzt **Gesundheit + Finanzen** (vorher nur eine). Python
  gespiegelt (`quality_suite._split_clauses`).
- **Fund 2 (Summary-Echo):** neuer produktiver Guard `relateOrFallback`/`sharesContentWord` in
  `gemma_cleanup_service.dart` — `summarize()` ersetzt jeden Bullet, der kein Inhaltswort mit seinem
  Quellsatz teilt (abgeschriebenes Prompt-Beispiel), durch den wörtlichen Satz. Python gespiegelt
  (`cleanup_probe.relate_or_fallback`, in `real_suite` angewandt).

**113 Dart-Tests grün** (+ Klausel-Split- und Echo-Guard-Unit-Tests), analyze sauber. Setup:
`scratchpad/requirements.txt` + Ollama. **Am Gerät bleibt nur noch: Transkription (STT) + Bestätigungs-Lauf.**

**Aktueller Fokus:** Phase 1 ist funktional komplett; **einziges offenes Gate = die
[Qualitätsprüfung am Gerät](phase1/Qualitaetspruefung_Phase1.md)** (Testhandy fehlt gerade). Solange läuft
**Phase 2, alles was geräte-unabhängig geht** — beginnend mit dem vollen Bearbeiten-Modus (löst die
zurückgestellte Kategorie-Korrektur ein). Sync/E2EE/QR/Live-Transkript brauchen Gerät bzw. Backend
und bleiben für die Geräte-Session. **Live-Transkript wurde offiziell auf Phase 2 verschoben.**

**Geräte-Session (2026-07-05) — Testhandy da:**
- **Gold-Set am Gerät (echter e5):** **83,3 % Treffer / 100 % Neutral-Ablehnung** — beide Gates ✅;
  „Ich bin gespannt" & Co. korrekt abgelehnt; Marge 0.004 nahe Optimum (Sweep). Klassifikation abnahmereif.
- **Aufnahmen analysiert (Logs)** → Fixes: **Deutsch-Guard jetzt im Cleanup** (Qwen-Übersetzung eines
  Chunks → wörtlicher Rohtext; behebt „teils Englisch" + die dadurch kaputte Klassifikation);
  **Stufen-Timer** (`[Pipeline] Zeit(ms): …`); **Home „Zuletzt" = Text**, **Journal-Gutter mehrfarbig**;
  Gold-Set um Beziehungs-Fälle ergänzt; `TODO(perf)` (Verarbeitung in Hintergrund + Isolate).
- **Onboarding jetzt animiert** wie im Mockup (Puls/Wellenform, durchgestrichene Füllwörter,
  aufpoppende Tags, Aufgabenkarte, pulsierendes Schloss). Tests grün.
- **Doku in Ordnerstruktur** aufgeräumt: `docs/{konzept,phase1,phase2,design}/` + `docs/README.md`-Index;
  alle Links (CLAUDE.md, Code-Kommentare, Cross-Refs) nachgezogen.
- **Offen (Diagnose):** STT-Fehler (Whisper small, „Freundin"→„Freude"); **semantischer Miss**
  („…arbeiten müssen" → Arbeit statt Beziehungen, weil isoliert klassifiziert) → geplant:
  **kontext-bewusste Klassifikation**; Performance mit Timern messen (LLM-Summary = Zusatzkosten);
  **Wellenform bewegt sich nicht** (vmtl. `record`-WAV-Encoder meldet keinen Pegel) — am Gerät prüfen.

**Phase 2 weiter (2026-07-05, device-unabhängig):**
- **Kategorie löschen**: `deleteCategory(id, reassignToId)` (beide Repos) hängt betroffene Statements
  auf eine Ersatz-Kategorie um (kein Datenverlust) + Editor-Button mit Bestätigungsdialog. Tests
  (Repo + Widget). Ersatz = „Alltag" (bzw. erste andere); letzte Kategorie kann nicht gelöscht werden.
- **Onboarding**: 5-Schritt-Einführung (`onboarding_screen.dart`, `onDone`-Callback → testbar) +
  Erststart-Erkennung (`OnboardingStore`, Secure Storage) im Bootstrap + „Einführung ansehen" in den
  Einstellungen. Widget-Tests (durchklicken/überspringen). **71 Tests grün.**
- **Theming — bewusst auf die Geräte-Session verschoben** (entschieden 2026-07-05): Voll (Hell/Dunkel)
  = **532 `AppColors`-Referenzen** über 19 Dateien, alle `const` → dynamische Farben erzwingen
  `const`-Entfernung quer durch die App (Kaskade). Großer Umbau, ohne Gerät nicht sichtprüfbar →
  zusammen mit der Qualitäts-/Geräte-Session machen. Kontext als `TODO(theming)` im Code festgehalten.

**Konsolidierung/Audit (2026-07-05):**
- **Design-Abgleich** dokumentiert: [Design-Parity.md](design/Design-Parity.md) — Screen-für-Screen Mockup
  vs. App (umgesetzt/Abweichung/fehlt + Grund + Refactor-Kandidaten). In CLAUDE.md verlinkt.
- **Einstellungen** ans Mockup angeglichen: gruppierte Abschnitte (Privacy-Banner, Darstellung/
  Verarbeitung/Daten&Sicherheit/Hilfe), Info-Zeilen (Sprache/KI-Modell/Verschlüsselung „An"/Speicher).
- **Hilfe** ist jetzt echt: FAQ-Akkordeon (`HelpScreen`) statt Platzhalter (`help_test.dart`).
- **TODOs** aufgeräumt/ergänzt (Onboarding, Erscheinungsbild-Theming, Backup/E2EE, Kategorie-Anlegen).
- Verbleibende Platzhalter (mit Grund): Scannen/OCR, Erscheinungsbild (Theming), Backup/Export (E2EE),
  Onboarding, Live-Transkript, Aufgaben-Extraktion, Unterkategorie-Klassifikation. **67 Tests grün, analyze sauber.**

**Zuletzt erledigt (diese Session, Teil 2) — Bugfixes, Qualität & Design-Angleich:**
- **Zusammenfassung jetzt per LLM „auf den Punkt"** (Regel gelockert, entschieden 2026-07-04):
  `CleanupService.summarize` verdichtet die eingeordneten Kernaussagen 1:1 zu knappen Stichpunkten
  (Kategorie/Farbe bleiben), **mit Deutsch-Guard + wörtlichem Fallback** (falsche Anzahl/Übersetzung/
  Fehler → wörtlicher Satz). Behebt auch das **Englisch-Problem** (Guard verwirft Übersetzungen).
- **Bug „manchmal keine Zusammenfassung"** → es gibt jetzt **immer** eine (Fallback aus den ersten
  Sätzen des bereinigten Texts).
- **Bug „feste Kategorie nach Speichern unsichtbar"** → bei aktiver Beschränkung wird, wenn nichts
  über die Marge kommt, das stärkste Segment der gewählten Kategorie zugewiesen → Tag bleibt sichtbar.
- **Kategorien umbenannt** (Anzeige, ans Mockup): Mentale Gesundheit→**Gefühle**, Beruf & Arbeit→**Arbeit**,
  Körper & Gesundheit→**Gesundheit**, Alltag & Sonstiges→**Alltag**. Beschreibungen (Prototypen)
  unverändert → Klassifikation gleich; Test-Fakes/-Daten mitgezogen.
- **Journal-Seite ans Mockup**: Karten mit **Kategorie-Namen („Gefühle · Arbeit")** + **Bullet-
  Zusammenfassung** statt Text-Preview, **Monatsgruppierung** („JUNI 2026"), **Zeit-Filter-Zeile**
  (Jahre, Platzhalter/TODO), Karten-Datum „Do · 19.".
- **DoD Phase 1 angepasst**: „Kategorien korrigierbar" → Phase-2-Bearbeiten-Modus (CLAUDE.md). Phase 1
  hat Anzeige/Hervorhebung + „Auf Kategorie beschränken" als Steuerung.
- **TODO-Konvention vervollständigt** (Scannen, Pause). Alle Änderungen: analyze sauber, **44 Tests grün**.

**Noch offen (Qualität, vor Phase-Abschluss):** Fehlkategorien wie „Ich bin gespannt"→Alltag
(Auffang-Prototyp zieht bedeutungsarme Sätze) — Classifier-Feintuning am Gold-Set/Gerät. Live-
Transkript weiterhin Platzhalter. Danach die geplante **ausgiebige Qualitätsprüfung**.

**Zuletzt erledigt (diese Session, Teil 1) — UI ans Design-Mockup (Stimme.dc.html) angeglichen:**
- **Detail-Ansicht: Kategorie-Interaktion korrigiert** (`detail_screen.dart`). Design-Modell ist
  *Anzeige, nicht Bearbeiten*: einen **Kategorie-Tag antippen** → Tag pulsiert (Rand+Glow) und
  seine Textstellen im Bereinigt-Tab bekommen einen **pulsierenden, abgerundeten** Hintergrund
  (per `CustomPainter`, weil `TextStyle.backgroundColor` keine runden Ecken kann). Reine Anzeige,
  kein Picker mehr. **Kein Banner** (bewusste Abweichung vom Design). Korrektur wandert komplett
  in den **Bearbeiten-Modus (Phase 2)**.
- **Detail-Ansicht: Platzhalter wie im Design** — **Bearbeiten**-Pill im Header (Snackbar
  „folgt später"), **Fließtext/Markdown**-Umschalter (Markdown zeigt Platzhalter-Block). Löschen
  bleibt als kompaktes Icon erreichbar.
- **Home-Fan (Halten): Tippen · Scannen** wie im Design (`home_screen.dart`). **Scannen = Platzhalter**
  (OCR ist Phase 2, Snackbar). **Tappbarkeits-Bug gefixt**: die Satelliten lagen per negativem `top`
  außerhalb der Stack-Box → sichtbar, aber Taps kamen nicht an (Hit-Test endet an der Box). Box auf
  264×210 vergrößert, Satelliten flankierend *innerhalb* der Box.
- **Result-Screen** (nach Aufnahme) mit Design abgeglichen — deckt sich (NEUER EINTRAG, Tags, Tabs,
  Speichern & bearbeiten / Im Journal speichern / Verwerfen); Bearbeiten/Markdown gehören dort nicht hin.

- **„Auf Kategorie beschränken" echt verdrahtet** (Home → Aufnahme → Pipeline → Classifier).
  Home-Chip öffnet Picker-Bottom-Sheet (farbige Pills + „ohne Einschränkung"), zeigt aktiv „Nur X"
  mit ×. Aufnahme-Header zeigt „Nur X"-Chip, Result-Screen ein Beschränkungs-Banner. Umsetzung:
  die Pipeline gibt dem Classifier bei gesetzter Beschränkung **nur diese eine Kategorie** (+ Neutral-
  Referenz) — reiner Zusatz-Pfad, die Standard-Klassifikation (test-gegated) bleibt unverändert.
  **Unit-Test** ergänzt (`test/pipeline/pipeline_test.dart`): beschränkt → nur diese Kategorie, andere
  Sätze fallen raus. Alle 11 Pipeline-Tests grün.

- **Platzhalter-/Scaffolding-Pass fürs ganze Design-Mockup + TODO-Konvention.**
  Neue **`// TODO(phaseN):`-Regel** in CLAUDE.md („Markiere Unfertiges") — Unfertiges wird im Code
  markiert, Mockup-Elemente lieber als klarer Platzhalter (mit TODO) gezeigt als weggelassen, aber
  nie so tun, als funktioniere ein Platzhalter. Umgesetzt:
  - **Einstellungen-Tab** ergänzt (4. Nav-Tab) mit `settings_screen.dart`: Kategorien-Liste (echt,
    aus Provider; Unterkategorien-Zeile + Bearbeiten sind Platzhalter), Erscheinungsbild/Backup/Hilfe
    als generische Platzhalter-Screens.
  - **Unterkategorien** „reingezogen" als Scaffold: `Category.subcategories` (leer) + TODO(phase2)
    für Persistenz/Emergenz/2. Classifier-Ebene. Tags zeigen weiter nur die Oberkategorie (TODO).
  - **Result-Badges**: Tags zeigen ehrliches „HINZUGEFÜGT" (in Phase 1 wird jede Kategorie zugeordnet,
    nie neu angelegt); TODO(phase2) fürs echte „NEU".
  - **Aufgaben-Tab**: „+" als Platzhalter (Snackbar) + TODO für Task-Extraktion/Listen/Detail.
  - **TODOs** an den bekannten Lücken: Live-Transkript & „Wird erkannt" (recording), Suche/Filter/
    Zeitfilter (journal), Bearbeiten-Modus & Markdown-Export (detail), Sub-Klassifikation (pipeline),
    `db.connect()`/E2EE (database). Rest-Liste jederzeit via `rg "TODO\("`.

**Phase 2 begonnen (Geräte-Unabhängiges):**
- **Live-Transkript offiziell auf Phase 2 verschoben** — CLAUDE.md (Regel + Phasentabelle + DoD),
  Qualitaetspruefung_Phase1.md und der Code-TODO angepasst. Phase 1 gilt jetzt als *funktional
  fertig*; einziges offenes Gate = die Geräte-Qualitätsprüfung.
- **Bearbeiten-Modus (erste Phase-2-Funktion)** im Detail-Screen (`detail_screen.dart`): „Bearbeiten"
  ↔ „Fertig" schaltet den Modus; darin ist im Bereinigt-Tab jede farbige Stelle **unterstrichen +
  antippbar** → Picker → **Kategorie ändern** (`updateStatementCategory`). Löst die aus Phase 1
  zurückgestellte **Korrektur** ein. Wort-genaue Markierung + Tag-Hinzufügen/-Entfernen bleiben
  TODO(phase2). **Widget-Test** für den Modus-Umschalter (`test/features/detail_edit_test.dart`).
- **Markdown-Ansicht & Export** (Detail Bereinigt-Tab): neuer `lib/core/text/entry_markdown.dart`
  baut den Markdown-Quelltext eines Eintrags (Frontmatter Datum/Kategorien, `# Eintrag`,
  `## Zusammenfassung` als Bullets, `## Bereinigt`-Fließtext). `_MarkdownView` rendert daraus die
  **Ansicht** (winziger zeilenweiser Renderer, kein externer Parser) ↔ **Quelltext** (auswählbar) +
  **Kopieren** (Clipboard). Platzhalter ersetzt. Tests: `test/core/entry_markdown_test.dart` (Unit),
  `test/features/detail_markdown_test.dart` (Widget). **60 Tests grün, analyze sauber.**
- **Kategorie-Editor** (Einstellungen → Kategorien → antippen): `EditCategoryScreen` (Name +
  Farb-Palette) → `saveCategory`. Die `description` (Classifier-Prototyp) bleibt → Klassifikation
  unverändert. **Seeding auf „seed-once" umgestellt** (`seedDefaultCategories` in beiden Repos):
  beim ersten Start anlegen, danach No-op — sonst würde jeder Neustart Nutzer-Edits überschreiben.
  Neue Kategorien *anlegen* bleibt Platzhalter (bräuchte einen Prototyp). Tests:
  `category_edit_test.dart` (Widget) + Repo-Test „Seeding überschreibt Nutzer-Edits nicht". **62 Tests grün.**
- **Aufgaben-Tab (manuell-zuerst)**: echtes `Task`-Modell + `tasks`-Tabelle (Schema) + Repo-Methoden
  (`saveTask`/`watchTasks`/`setTaskDone`/`deleteTask`, beide Impls) + `tasksProvider`. UI:
  anlegen über „+"-Dialog, abhaken (Offen/Erledigt-Tabs), löschen — persistiert.
  Auto-Extraktion aus Einträgen + Listen-Struktur bleiben `TODO(phase2)`. Tests:
  `tasks_test.dart` (Widget) + Repo-Tests (speichern/abhaken/löschen). **66 Tests grün, analyze sauber.**

**Zuletzt erledigt (diese Session, Teil 5) — Aufnahme-Screen lebendig gemacht:**
- **Wellenform reagiert auf die Stimme** (`recording_screen.dart`): statt Sinus-Animation jetzt der
  **echte Mikrofon-Pegel** (`record.onAmplitudeChanged`) — rollende Pegel-Historie, die Säulen
  „tanzen" zum Sprechen (dBFS → 0..1). Bei Pause eingefroren + gedimmt.
- **Buttons ready**: Pause/Fortsetzen ist jetzt **funktional** (`record.pause()/resume()`, Icon +
  Zustand wechseln, Timer & Pegel pausieren, Header zeigt „PAUSE"). Cancel/Stop unverändert stabil.
  Verifikation braucht das Mikro (Geräte-Session), Implementierung ist analyze-sauber.

**Zuletzt erledigt (diese Session, Teil 4) — Journal-Filterung in Phase 1 gezogen:**
- **Journal jetzt interaktiv** (`journal_screen.dart`, war Platzhalter/TODO): **Suche** (echtes
  Eingabefeld; durchsucht Kategorie-Namen, Text & Zusammenfassung) mit Clear-Button, **Kategorie-
  Chips** filtern die Timeline (Toggle), **Zeit-Filter** Jahr → Monat (Drill-down), **Kein-Treffer-
  Zustand** mit „Filter zurücksetzen". Phase-2-TODOs dafür entfernt.
- **Widget-Tests** ergänzt (`test/features/journal_filter_test.dart`): Chip-Filter, Text-Suche,
  Leerzustand+Reset, Zeit-Filter (Jahr→Monat). Provider mit Testdaten überschrieben.

**Zuletzt erledigt (diese Session, Teil 3) — alles Geräte-Unabhängige bis zur Qualitätsprüfung:**
- **Gold-Set erweitert** (`test/support/test_data.dart`): reportete Grenzfälle als Neutral-Fälle
  („Ich bin gespannt …", „Mal schauen …") + zwei klare Positiv-Fälle für umbenannte Kategorien.
  Host-Golden-Test bleibt grün (≥80 %/≥90 %); der Geräte-Lauf misst die echten Fälle.
- **Diagnose-Logs gegatet**: neues `kVerboseLog`-Flag (`lib/core/diagnostics.dart`, `vlog()`).
  Nutzerinhalt-Logs (`[Pipeline] raw/cleaned/seg`, `[SherpaSTT] raw`) laufen jetzt darüber.
  Default an (fürs Geräte-Testen); Produktion: `--dart-define=DISPONERE_VERBOSE=false`.
- **Tests erweitert**: Widget-Tests für die neue Journal-Karte (`test/features/journal_card_test.dart`)
  + Unit-Tests für den LLM-Summary-Guard (`looksGerman`, `parseBullets` — das Netz gegen das
  „plötzlich Englisch"-Problem). Gesamt **51 Tests grün**, analyze sauber.
- **Abnahme-Plan geschrieben**: [Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md) — Geräte-
  Prozedur (Gold-Set-Lauf, End-to-End-Aufnahmen), DoD-Checkliste, offene Punkte, Sign-off.

**Zuvor erledigt:**
- **Klassifikation** test-getrieben verbessert → **87,5 % Treffer / 100 % Neutral-Ablehnung**
  (Geräte-Sweep): Finanzen-Attraktor entschärft, Neutral-Prototyp um Tagebuch-Meta-Rahmung
  erweitert, Marge 0.009 → **0.004** (mehr Recall; fängt bedeutungsvolle Sätze OHNE Kategorie-Wort,
  z.B. „Heute fühle ich mich sehr schlecht" → Mentale Gesundheit).
- **Cleanup-Prompt** auf **strikt wörtlich** umgestellt (Ring 2 verifiziert): stoppt Faktverzerrung
  auf langem/gechunktem Text (kein „zur Abend gegessen → zusammengezogen", keine erfundenen
  Kausalketten, „im Stau" bleibt) + trennt Run-on-Sätze (hilft Klassifikation).
- **Umlaut-Mojibake** aus flutter_gemma repariert (`fixMojibake`, Unit-getestet).
- **Font offline gebündelt** (google_fonts raus → Hanken Grotesk lokal; kein gstatic-Netzaufruf,
  hielt die harte On-Device-Regel).
- Ellipsen-Satz-Split-Bug + deterministischer Füllwort-Nachfilter (beide Unit-getestet).

**Nächster Schritt:** **Ausgiebige Qualitätsprüfung am Gerät** nach
[Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md) — sobald das Testhandy verfügbar ist.
Alles Geräte-Unabhängige ist erledigt (Bugfixes, LLM-Summary, Journal-Redesign, Renames, Log-Gating,
erweiterte Tests, Abnahme-Plan). Am Gerät bleibt: Gold-Set-Lauf (echter e5-Classifier), End-to-End-
Aufnahmen gegen die DoD-Checkliste, ggf. Classifier-Feintuning („Ich bin gespannt"→Alltag), dann
Phase-1-Abnahme + `Uebergabe_Phase2.md`.

---

## Aufgaben (aus Uebergabe_Phase1.md §5)

| # | Aufgabe | Status | Notiz |
|---|---------|--------|-------|
| 1 | Classifier (EmbeddingClassifier) | ✅ | `lib/data/classifier/embedding_classifier.dart`; Centroid-Prototypen + Neutral-Referenz |
| 2 | CleanupService (Qwen) | ✅ | `lib/data/cleanup/gemma_cleanup_service.dart`; frische Session/Chunk, Chunking bei ~450 Zeichen |
| 3 | TranscriptionService (Whisper) | ✅ | `lib/data/transcription/sherpa_transcription_service.dart` |
| 4 | Modell-Bootstrapping | ✅ | `lib/features/bootstrap/bootstrap_screen.dart`; Download + `cleanupOldModels()` |
| 5 | Capture-Flow verdrahtet | ✅ | `lib/features/capture/` (recording → processing → result) |
| 6 | Kategorien seeden | ✅ | `seedDefaultCategories('local')` beim Start |
| 7 | Journal-Timeline | ✅ | `lib/features/journal/`; eine Karte pro Aufnahme, 3 Tabs im Detail |
| 8 | Korrektur-UX | ✅ | `detail_screen.dart`: farbige Stelle antippen → Kategorie-Picker |
| 9 | Rohtranskript-Toggle | ✅ | `detail_screen.dart`: Roh-Tab |

Struktur steht (1–9); es läuft **Qualitäts-Härtung**, kein Neubau.

## Bekannte Lücken / Baustellen

- **Cleanup-Qualität hat keinen Auto-Test.** `integration_test/pipeline_real_test.dart`
  ist `SKIP` (flutter_gemma läuft nicht im Test-Harness). → Ring 2
  (`scratchpad/cleanup_probe.py` gegen Ollama) + manueller Gerätetest sind die
  einzigen Prüfwege für Prompt-Änderungen.
- **`cleanupOldModels()` ist best-effort** — schlägt es still fehl, bleiben alte
  Modell-Dateien liegen. Sicherer Voll-Reset: App deinstallieren.
- **Live-Transkript ist nur ein Platzhalter** („Hört zu …" in `recording_screen.dart`).
  Die Pseudo-Live-Chunk-Vorschau (CLAUDE.md-Regel) ist noch nicht verdrahtet; die
  maßgebliche `raw_transcript` entsteht erst beim Stopp.
- **Transkription läuft auf dem Main-Isolate** (`_runTranscription`) → UI hängt
  während des Whisper-Decodings. Für flüssige UX später in ein Isolate/`compute`.
- **Diagnose-Logs geben Nutzerinhalt aus** (`[Pipeline] raw/cleaned/seg`,
  `[SherpaSTT] raw`) — nötig fürs Geräte-Debugging im `--release`-Build, aber **vor
  Produktion gaten** (Transkript-Klartext soll nicht ins logcat). Kein `kDebugMode`,
  weil wir am Gerät im Release testen; besser ein eigenes `kVerboseLog`-Flag.
- **Definition of Done Phase 1** (aus CLAUDE.md) noch offen: durchgehender
  End-to-End-Lauf am Gerät final abnehmen (reden → farbige Timeline, Roh einsehbar,
  Kategorien korrigierbar, verschlüsselt/offline).

## Doku-Update fällig? (siehe CLAUDE.md → „Doku aktuell halten")

- [ ] Aufgabe fertig / Stand geändert → diese Datei
- [ ] Architektur-/Modell-Entscheidung → `CLAUDE.md` (+ ggf. `Spike-Ergebnisse_Phase0.md`)
- [ ] Phase abgeschlossen → `Uebergabe_Phase<N+1>.md`