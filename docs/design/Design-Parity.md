# Design-Parität — Mockup ([Stimme.dc.html](../../Stimme.dc.html)) vs. App

> Screen-für-Screen-Abgleich: Was ist umgesetzt, was weicht ab, was fehlt (mit
> Grund). Wird bei UI-Arbeit fortgeschrieben. Stand: **2026-07-16**.
>
> Legende: ✅ deckt sich · 🟡 teilweise/Abweichung · ⛔ Platzhalter/fehlt (mit Grund).

## Screens im Mockup (JS `showX`)
Home, Tippen, Scannen, Aufnahme, Verarbeitung, Result, Journal, Detail, Kategorien,
Kategorie-bearbeiten, Einstellungen, Hilfe, Backup, Darstellung, Aufgaben, Empty, Onboarding.

---

| Screen | Status | Anmerkung |
|---|---|---|
| **Home** | ✅ | Greeting, Offline-Badge, Mic + Puls, Halte-Fan (Tippen · Scannen), „Auf Kategorie beschränken" **2-stufig** (Kategorie mit Chevron → **Unterkategorie** oder „Ganze Kategorie"; „Nur X › Unter"-Chip), „Zuletzt"-Karte (weicht während eines minimierten Ladeprozesses kurz einer Job-Karte, s. Verarbeitung). Scannen = Platzhalter. |
| **Tippen** | ✅ | Texteingabe → Pipeline **ab Stufe 2** (`runFromText`, ohne STT); Kategorie-Beschränkung wird durchgereicht. *(Bis 2026-07-06 nur Platzhalter — diese Zeile war voreilig auf ✅.)* |
| **Detail: Bearbeiten-Modus** | ✅ | Mockup-treu (2026-07-06): Tag = Pinsel (pulsiert), **Wörter antippen/wischen** markiert wortgenau, Tag-×, „+ Kategorie", Text ohne Pinsel direkt editierbar **mit sichtbaren Kategorie-Farben** (eigener TextEditingController färbt Wort-Spans — Pendant zum contentEditable; Marks überleben Textänderungen per Wort-Remap). Pinsel-Markierung mit **rund gepulstem Hintergrund** (Mockup scMarkPulse, borderRadius). **Eine Färbung pro Wort:** Übermalen ÜBERSCHREIBT die alte Kategorie (bewusst strenger als das Mockup-Datenmodell, das Überlappung erlaubt und nur bei der Anzeige die erste gewinnen lässt — Nutzer-Entscheid 2026-07-06). Draft mit „Fertig"/Verwerfen-Rückfrage; **„Neu generieren"**-Aktion **im Zusammenfassungs-Tab** (Stufe-4-Logik, Ergebnis Teil des Drafts). Kompakter einzeiliger Hinweis unter den Tags; beim freien Text-Tippen klappt das obere Chrome bei offener Tastatur ein (Textfeld volle Höhe). **Abweichungen:** (1) Kategorien ohne markierte Wörter fallen beim „Fertig" weg (Tags existieren im Datenmodell über Statements; Mockup hält leere Tags). (2) **Unterkategorie-Schritt im „+ Kategorie"-Picker umgesetzt** (Mockup Schritt 2): hat die Kategorie Unterkategorien, folgt ein Picker („Ohne Unterkategorie" möglich); die Wahl landet beim „Fertig" auf den Statements. |
| **Scannen** | ⛔ | Nur Fan-Platzhalter (Snackbar). OCR = Phase 2 (Kamera/Texterkennung, `TODO(phase2)`). |
| **Aufnahme** | ✅ | Header (Rec/Pause), Live-Transkript-**Platzhalter** („Hört zu…", Live = Phase 2), „Wird erkannt"-Platzhalter (Phase 2), **Wellenform reagiert auf Mikro-Pegel** (CustomPainter mit `repaint:`-Controller, Stream-getriebene Historie — 2026-07-06 stabilisiert), Cancel/Stop/**Pause funktional**. |
| **Verarbeitung** | ✅ | Spinner + Schritte (Transkribieren/Bereinigen/Sortieren). **Minimieren** (2026-07-15, Designvorschlag „Ladeprozess Minimieren.dc.html"): Kreis-Button schließt den Screen, die Pipeline läuft in `activeJobProvider` weiter — Home/Journal zeigen währenddessen eine Job-Karte (Spinner → „Fertig · Bereit zur Ansicht"). |
| **Result** | ✅ | NEUER EINTRAG, Tags (Badge „HINZUGEFÜGT"; „NEU" = `TODO`), Tabs, Speichern & bearbeiten / Im Journal / Verwerfen + Discard-Dialog. **Minimieren** (2026-07-15) im Header wie Verarbeitung — Job bleibt bis Speichern/Verwerfen offen/tippbar. |
| **Journal** | ✅ | Suche (verdrahtet), Kategorie-Filter (verdrahtet), **Unterkategorie-Filter** (Chip-Zeile bei gewählter Kategorie mit Subs, verdrahtet), Zeitfilter Jahr→Monat, Monatsgruppierung, Karten mit Namen „·" + Bullet-Zusammenfassung, Kein-Treffer-Zustand. **Mehrfachauswahl** (2026-07-16, nicht im Mockup): Langdruck → Auswahl-Modus (Kopfzeile „N ausgewählt" + Alle/X, Auswahl-Kreise), Sammel-Aktionen Teilen (→ eine `.md`) + Löschen (mit Bestätigung); Android-Zurück verlässt erst die Auswahl. |
| **Detail** | 🟡 | Header (← Journal, **Bearbeiten↔Fertig**), Datum, Tags (antippen → Hervorheben), Tabs, **Bearbeiten-Modus** (Kategorie ändern + **Unterkategorie-Schritt**), **Fließtext/Markdown** (Ansicht/Quelltext/Kopieren). *Fehlt ggü. Mockup:* die **Anzeige** der Unterkategorie am Tag („Ober › Unter") — Sub ist gespeichert/filterbar, aber die farbige Tag-Pille zeigt sie noch nicht (`TODO(phase2)`). Löschen als Icon (Mockup: im Edit-Modus). |
| **Kategorien** | ✅ | Liste aus Provider mit Unterkategorien-Zeile; „Kategorie hinzufügen" (dashed) **verdrahtet** → Anlege-Screen. Löschen im Bearbeiten-Screen. |
| **Kategorie bearbeiten / anlegen** | ✅ | **Anlegen ODER Bearbeiten** (Titel „Neue Kategorie" vs „Kategorie bearbeiten"). **Name + Farbe + Unterkategorien** (›-Präfix, Feld, ×, „Unterkategorie hinzufügen") wie Mockup → `saveCategory` (Unterkategorien als JSON persistiert). Neue Kategorie: Prototyp aus Name+Subs (`prototypeTextFor`, leere description). **Löschen** (nur beim Bearbeiten) mit Bestätigung → Statements wandern auf Ersatz. *Offen:* Unterkategorie-Auto-Zuordnung pro Textstelle (`TODO(phase2)`). |
| **Einstellungen** | 🟡 | Gruppierte Struktur wie Mockup (Privacy-Banner, Darstellung/Verarbeitung/Daten&Sicherheit/Hilfe, Info-Zeilen Sprache/KI-Modell/Verschlüsselung/Speicher). Links: Kategorien ✅, Hilfe ✅, Erscheinungsbild ✅ (zeigt aktives Theme, öffnet Darstellung); Backup = Platzhalter. |
| **Hilfe** | ✅ | Echte FAQ (Akkordeon) + „nie endgültig"-Hinweis. |
| **Backup & Export** | ⛔ | Platzhalter. Braucht E2EE + Datei-Export (`.dpn`) + Server-Backup = **Phase 2/3** (`TODO`). |
| **Darstellung** | ✅ | Umgesetzt (2026-07-07, `appearance_screen.dart`): **6 Erscheinungsbilder** (Dunkel/Hell/Papier/Stimmungsfarbe/Ruhe/Tagesverlauf) als Kacheln mit Mini-Vorschau + AUTO-Badge, **6 Akzentfarben** als Swatches (bei Auto-Themes gesperrt, mit Hinweis) — 1:1 zum Mockup `THEMES`/`ACCENTS`. Technik: `ThemeExtension` (`AppPalette`, `context.colors`), 5 Paletten 1:1 aus Mockup `PALETTES`, persistiert (Secure Storage). Einzige Abweichung: **Stimmungsfarbe** = fester Akzent (keine echte Stimmungserkennung, `TODO(phase2)`). |
| **Aufgaben** | ✅ | **Nach Kategorie gruppiert** (Mockup): Übersicht = Karte je Kategorie → Detail (Offen/Erledigt, Zeilen mit Unterkategorie-Chip + **Herkunft „aus Eintrag · \<Datum\>"** bzw. „Selbst hinzugefügt") → Edit-Sheet (Text + **Liste/Kategorie** + **Unterkategorie · optional** + Löschen). Manuell **und** auto-extrahiert (Aufgabe erbt Kategorie/Sub ihres Segments). Aufgaben ohne Kategorie → „Ohne Kategorie". Im Edit-Sheet oben rechts **„Zur Notiz →"** (öffnet den Quell-Eintrag, wenn er noch existiert). |
| **Empty** | 🟡 | Wir zeigen leere Zustände inline pro Tab (Journal/Aufgaben) statt eines eigenen Empty-Screens. Ausreichend. |
| **Onboarding** | ✅ | 5-Schritt-Einführung; Erststart-Erkennung (Secure Storage) + „Einführung ansehen" in den Einstellungen. |

---

## Bewusste Abweichungen (kein Bug)
- **Live-Transkript / „Wird erkannt"**: Platzhalter — braucht Audio+Whisper am Gerät (Phase 2).
- **Kategorie-Korrektur**: in Phase 1 nur Anzeige; das echte Ändern ist der **Bearbeiten-Modus** (Phase 2, umgesetzt).
- **Löschen** im Detail als direktes Icon (nicht erst im Edit-Modus wie Mockup) — pragmatisch für Phase 1/2.
- **Unterkategorien**: im Kategorie-Editor pflegbar + persistiert; die Mockup-Fenster **Journal-Filter, Home-Beschränkung und Detail-Picker Schritt 2 sind umgesetzt** (Sub wird manuell/über die Beschränkung an Statements gesetzt, `JournalEntry.subcategories` filtert). Was noch fehlt: die **automatische** Zuordnung pro Textstelle (2. Classifier-Ebene über Embeddings) + die **Anzeige** „Ober › Unter" an den farbigen Tags — beides `TODO(phase2)`, device-seitig zu tunen.

## Refactor-Notizen (Kandidaten, nicht dringend)
- Segmentierte Tab-Leiste ist 3× ähnlich (`detail`/`result`/`tasks`) — teilbares Widget möglich.
- Farbige Kategorie-Pill taucht mehrfach auf (`detail`/`result`/`home`/`settings`) — ein `CategoryPill` könnte vereinheitlichen.
- Diese Extraktionen sind Kosmetik; erst bei nächster größerer UI-Arbeit sinnvoll (Risiko/Nutzen).
