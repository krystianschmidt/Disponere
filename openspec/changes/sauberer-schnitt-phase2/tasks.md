## 1. Sicherheit — Backup-Abfluss schließen

- [x] 1.1 `android:allowBackup="false"` im `<application>`-Element von
      `android/app/src/main/AndroidManifest.xml` setzen, mit Kommentar, warum
      (Schlüssel + Chiffrat + `pending_audio` wandern sonst gemeinsam in die Cloud)
- [x] 1.2 `android/app/src/main/res/xml/backup_rules.xml` (`fullBackupContent`) und
      `data_extraction_rules.xml` (Android 12+) anlegen, die Datenbank,
      `shared_prefs` und `pending_audio` ausschließen; im Manifest referenzieren
      — `data_extraction_rules.xml` schließt zusätzlich `<device-transfer>` aus
      (eigener Abflussweg ohne Cloud)
- [x] 1.3 CI-Schritt in `.github/workflows/ci.yml`, der fehlschlägt, wenn
      `allowBackup="false"` nicht mehr im Manifest steht (Meldung verweist auf
      `geraete-datensicherheit`); prüft zusätzlich beide Regel-Dateien
- [ ] 1.4 ⏸️ **NUR AM GERÄT** — Geräte-Verifikation mit **Neuinstallation** (nicht überinstallieren):
      Backup-Auslösung bzw. `adb backup` liefert keine App-Daten; Ergebnis
      protokollieren

## 2. Sicherheit — Nutzerinhalt aus den Logs

- [x] 2.1 `DISPONERE_VERBOSE=true` aus allen dokumentierten Standard-Build-Befehlen
      entfernen — Fundstelle war `docs/phase2/Uebergabe_Phase2.md` §5 (jetzt
      Standard-Befehl ohne Flag + abgesetzter Diagnose-Hinweis); `CLAUDE.md` und
      `README.md` waren bereits sauber. Zusätzlich die falsche Aussage „Default an
      fürs Testen" in `docs/phase1/Qualitaetspruefung_Phase1.md` korrigiert (der
      Code-Default ist und war `false`). Die `Verlauf_*`-Protokolle bleiben
      unangetastet — sie sind Historie, keine Anleitung.
- [x] 2.2 Build-Badge auf der Startseite zeigt sichtbar an, wenn `kVerboseLog`
      aktiv ist (Diagnose-Build erkennbar, ohne ins APK schauen zu müssen)
- [ ] 2.3 ⏸️ **NUR AM GERÄT** — Verifikation: Standard-Build durchlaufen lassen, `adb logcat`
      enthält kein Transkript, keinen Titel, kein Segment

## 3. Sicherheit — Register der Klartext-Ausnahmen

- [x] 3.1 `docs/konzept/Sicherheits-Register.md` anlegen — je Eintrag: was im
      Klartext liegt, wer es sehen kann, Entscheidung, Fälligkeits-Gate
- [x] 3.2 Einträge aufgenommen: **S-0** Auto-Backup (geschlossen in `.89`),
      **S-1** durable WAV (Dauerausnahme), **S-2** Kategorie-Namen (Gate: vor
      AP-4), **S-3** Debug-Keystore (Gate: vor Store), **S-4** Diagnose-Logging
      (Gate: vor Store), **S-5** `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`
      (Gate: vor Store, kein Datenabfluss)
- [x] 3.3 Datenverlust-Konsequenz aus D1 dokumentiert (§ „Datenverlust" im
      Register: Deinstallation ist endgültig, Markdown-Export bis AP-5 der einzige
      Ausweg, dauerhafte Antwort ist AP-4+AP-5)
- [x] 3.4 Verbose-Warnung aus `docs/STATUS.md` durch Verweis auf das Register
      ersetzt; `CLAUDE.md` verweist ebenfalls (harte Regel „Speichere niemals
      unverschlüsselt" erweitert) und hat eine neue harte Regel zum
      Backup-Ausschluss bekommen
- [x] 3.5 AP-4 in `docs/STATUS.md` als **zweifach blockiert** ausgewiesen
      (fehlende Infra **und** offenes Gate S-2)

## 4. Code-Hygiene

- [x] 4.1 Abdeckungsprüfung: alle 35 Build-Tags gegen `Verlauf_Phase2.md`
      abgeglichen. **Sieben fehlten komplett** (`.67`–`.72` = die gesamte
      Samsung-FGS-Analyse mit drei echten Ursachen, und `.79` = das Entfernen der
      de-Regex-Leiche). Vorher inhaltlich in den Verlauf übernommen — ohne die
      Prüfung wäre das der eigentliche Verlust dieses Changes gewesen.
- [x] 4.2 Historie aus `lib/core/diagnostics.dart` entfernt (34 `// Vorher:`-Zeilen)
      — **43 KB → 5,2 KB**, nur der aktuelle `kBuildTag` bleibt
- [x] 4.3 Veralteten Doku-Kommentar an `kAutoTasks` korrigiert. **Zwei weitere
      Falschaussagen mitgefunden:** `kVerboseLog` behauptete „unsere Release-Builds
      tun das" (seit 2.1 nicht mehr), und der OCR-Platzhalter behauptete
      „Dokument-Scan ist Phase 2"
- [x] 4.4 Gemeinsame Konstante `kSecureStore` in
      [lib/core/secure_store.dart](../../../lib/core/secure_store.dart); alle 6
      Kopien umgestellt, `AndroidOptions(` kommt jetzt genau einmal in `lib/` vor
- [x] 4.5 Alle 16 `TODO(phase2)` gesichtet → **0 verbleiben**. Ergebnis: 15×
      **umetikettiert auf `phase3`** (alle hängen an Arbeit, die die Doku bereits
      als Phase 3 führt: Unterkategorie-Auto-Zuordnung, Classifier-Isolate, OCR,
      UI-Politur), 1× **als Fehler neu etikettiert** (s. 4.6). Nichts gestrichen,
      nichts still stehen gelassen.
- [x] 4.6 **Ein Befund war kein Phasen-Etikett, sondern ein erreichbarer Fehler:**
      `powersync_journal_repository.dart` fasst Unterkategorie-Namen per Komma
      zusammen und splittet app-seitig an `,` — eine Unterkategorie „Haus, Garten"
      zerfällt in zwei falsche Einträge, und der Editor verbietet das Komma nicht.
      Jetzt als `TODO(bug)` mit Reproduktion und beiden Auswegen markiert.
      **Bewusst nicht hier gebaut** (D7): der Fix braucht eine l10n-Fehlermeldung
      oder einen Query-Umbau → eigener Change.

## 5. Doku-Konsistenz

- [x] 5.1 `docs/README.md`: Build-Spanne korrigiert — bewusst auf „alle Builds ab
      `.35`" umformuliert statt auf `.88` hochgezählt, sonst driftet sie beim
      nächsten Build erneut (driftfreie Formulierung schlägt aktuelle Zahl)
- [x] 5.2/5.3 Feldliste **zur Einzelquelle gemacht**: [AP3-Backend-Plan.md § 1](../../../docs/phase2/AP3-Backend-Plan.md)
      besitzt sie (dort war sie bereits vollständig und code-korrekt);
      `Uebergabe_Phase2.md` verweist jetzt darauf, statt eine unvollständige
      Zweitfassung zu führen. Damit ist der Drift nicht nur korrigiert, sondern
      seine Ursache beseitigt.
- [x] 5.4 `docs/STATUS.md`: Geräte-Test-Spanne auf `.76`–`.89` gebracht, inkl.
      Hinweis, dass `.89` eine **Neuinstallation** für die S-0-Verifikation braucht
- [x] 5.5 `CLAUDE.md`-Doku-Liste abgeglichen — `App-Durchlaeufe.md`,
      `Test-Suite.md`, `Tooling-Setup.md` und das neue `Sicherheits-Register.md`
      ergänzt; `docs/README.md` ebenfalls um das Register erweitert
- [x] 5.6 Tabelle „Doku aktuell halten" um vier Auslöser mit je **genau einer**
      Zieldatei erweitert + neuer Abschnitt „Eine Aussage, eine besitzende Datei",
      der die Ursache benennt (doppelte Führung) statt nur die Symptome

## 6. Arbeitskonzept & OpenSpec

- [x] 6.1 `.gitignore` erweitert; per `git check-ignore` verifiziert:
      `settings.local.json` und `scheduled_tasks.lock` werden ignoriert,
      `.claude/commands/`, `.claude/skills/` und `openspec/` **nicht**
- [x] 6.2 `openspec/config.yaml` gefüllt: Projekt-Kontext, harte Architektur-Regeln,
      Verifikations-Gate, Abgrenzung zu `docs/` + Regeln je Artefakt. Inklusive der
      hier gelernten Stolperfalle (`validate --strict` verlangt MUST/SHALL wörtlich,
      deutsches „MUSS" zählt nicht) und der Geräte-Grenzen des Harness
- [x] 6.3 Abschnitt „Arbeitskonzept: `docs/` vs. OpenSpec" in `CLAUDE.md` —
      Zuständigkeits-Tabelle mit Beispielen, ausdrücklicher Hinweis, dass der
      Pipeline-Kontrakt bleibt, wo er ist, und dass die Baseline inkrementell wächst
- [x] 6.4 Abschnitt „Was ‚grün' heißt" in `CLAUDE.md`, deckungsgleich mit
      `ci.yml` (analyze · test · TODO-Sichtung · Build-Tag · Sicherheits-Merkmale)
- [ ] 6.5 ⏸️ **NUTZER-ENTSCHEIDUNG** — `.claude/` und `openspec/` committen. Die
      Ignorier-Regeln stehen, die Dateien sind bereit; der Commit selbst gehört mit
      dem restlichen Schnitt in einen Rutsch und wird nicht ungefragt ausgeführt.

## 7. Abschluss & Verifikation

- [x] 7.0 **NICHT GEPLANT, aber der wichtigste Fund der Verifikation: die
      Test-Latte war gar nicht verlässlich grün.** `recovery_test.dart`
      („REGRESSION Verarbeitungs-Reihenfolge") fiel im **Gesamtlauf** in etwa 40 %
      der Fälle um, isoliert aber nie. Ablauf der Untersuchung — inklusive eines
      eigenen Fehlschlusses:
      1. Erste Vermutung „lastabhängiger Flake, nicht von mir" — belegt durch
         einen Diff-Nachweis, dass alle `lib/`-Änderungen bis auf
         `secure_store` reine Kommentare sind.
      2. Ein Baseline-Lauf auf `HEAD` (separater `git worktree`) war **grün** →
         Vermutung verworfen, die Änderungen schienen doch schuld.
      3. Statt zu raten **gemessen**: je 4–5 Wiederholungen. Baseline **2 von 5
         rot** — derselbe Test. Der erste grüne Baseline-Lauf war schlicht Glück,
         Schlussfolgerung (2) also falsch. Der Flake ist **vorbestehend**.
      4. **Echte Ursache** aus dem Stacktrace: `ActiveJobController._run` ist
         fire-and-forget (`unawaited`) und wartet 400 ms, bevor es `state` liest.
         Ist der Test schneller fertig, entsorgt `addTearDown` den Container —
         der Zugriff auf `state` eines entsorgten `StateNotifier` wirft.
      **Kein Testproblem, sondern ein echter Absturzpfad:** dasselbe passiert
      produktiv, wenn der Container während der 400-ms-Aufwärmphase abgeräumt
      wird. Fix: `if (!mounted) return;` nach jedem `await` in `_run` (2 Zeilen).
      **Verifiziert: 8 von 8 Gesamtläufen grün** (vorher ~40 % rot).
- [x] 7.1 `flutter analyze` — ohne Befund
- [x] 7.2 `flutter test` — 400 grün (+4 Crypto Host-skip), und zwar **stabil**:
      8 aufeinanderfolgende Gesamtläufe ohne Fehlschlag (s. 7.0)
- [x] 7.3 `kBuildTag` auf **`2026-07-28.89`** gesetzt, Release-Build mit
      injiziertem Zeitstempel gebaut (268,6 MB). **Zweimal gebaut:** der erste Build
      validierte Manifest + die neuen XML-Ressourcen durch `aapt`; danach fiel auf,
      dass sein Tag den Flake-Fund (7.0) noch nicht nannte — ein Etikett, das seinen
      Inhalt verschweigt, ist genau der Drift, den dieser Change abschafft, also Tag
      korrigiert und neu gebaut.
      **Zusatz-Verifikation ohne Gerät:** `aapt2 dump xmltree` über das fertige APK
      zeigt im **kompilierten** Manifest `allowBackup=false` sowie
      `fullBackupContent`/`dataExtractionRules` **zu echten Ressourcen aufgelöst**
      (nicht fehlend) — deutlich stärker als eine Quelltext-Prüfung.
- [ ] 7.4 Geräte-Durchlauf: Neuinstallation, eine Aufnahme end-to-end, Logcat ohne
      Nutzerinhalt, Backup-Versuch ohne App-Daten
- [x] 7.5 Gegenprobe Deutsch byte-identisch — **nachgewiesen statt behauptet**: der
      Nicht-Kommentar-Diff über `lib/pipeline/`, `lib/data/classifier|cleanup|transcription/`,
      `lib/core/lang/` und `lib/domain/` enthält **ausschließlich** die
      Secure-Storage-Umstellung (Import + `const _storage = kSecureStore`, in Dart
      dieselbe kanonisierte Konstante wie zuvor). Kein Prompt, kein Prototyp, keine
      Schwelle, keine Segmentierung angefasst. Dazu die Sprach-/Pipeline-Tests grün.
- [ ] 7.6 `docs/STATUS.md` fortschreiben: Stand, Datum, nächster Schritt
- [ ] 7.7 ⏸️ **ERST NACH DER GERÄTE-ABNAHME** — Delta-Specs über `/opsx:sync` in
      `openspec/specs/` überführen, dann archivieren. Bewusst noch nicht getan:
      `projekt-arbeitskonzept` verlangt selbst, dass die Baseline erst von einem
      **abgenommenen** Change gespeist wird — und die Kern-Anforderung
      („Backup-Werkzeug findet keine App-Daten") ist bis 1.4/2.3/7.4 nicht am Gerät
      belegt. `openspec validate --strict` ist grün, der Change ist bereit.
