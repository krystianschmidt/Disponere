# Sicherheits-Register

> **Die alleinige Quelle für bewusste Abweichungen vom Kernversprechen.** Andere
> Dokumente verweisen hierher, statt die Warnungen zu wiederholen.
>
> Das Kernversprechen lautet: *Verarbeitung und Speicher bleiben vollständig
> on-device; Daten verlassen das Gerät ausschließlich als Chiffrat.* Jede Stelle,
> an der das heute nicht gilt, steht hier — mit Risiko, Entscheidung und einem
> **Gate**, ab dem sie nicht mehr gelten darf.
>
> **Regel: Eine Ausnahme ohne Gate ist unzulässig.** Wer eine neue Abweichung
> einführt, trägt sie hier ein. Wer ein Gate erreicht (AP-4, Store-Release),
> arbeitet die zugehörigen Einträge ab, bevor er weitergeht.

**Angelegt:** 2026-07-28 (Change `sauberer-schnitt-phase2`) · **Stand:** Build `.92`

---

## Übersicht

| # | Abweichung | Wer könnte es sehen | Gate |
|---|---|---|---|
| [S-1](#s-1) | Durable Klartext-WAV bis zur Transkription | Angreifer mit Dateisystem-Zugriff | **Dauerausnahme** (minimiert) |
| [S-3](#s-3) | Release-Builds mit Debug-Keystore signiert | jeder, der ein Update unterschieben will | **vor Store-Release** |
| [S-4](#s-4) | Diagnose-Logging schreibt Klartext ins logcat | wer Logs abgreifen kann | **vor Store-Release** |
| [S-5](#s-5) | `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | — (Store-Richtlinie, kein Datenabfluss) | **vor Store-Release** |
| [S-6](#s-6) | Struktur-Metadaten der Kategorien (Anzahl/Farbe/Reihenfolge) | Server-Betreiber, Datenbank-Backup | akzeptiert, kein Gate |
| [S-7](#s-7) | Temporäre Klartext-Markdown-Datei beim bewussten Teilen | lokale Dateisystem-Angreifer; gewählte Ziel-App | akzeptiert, minimiert |

**Geschlossen:** [S-0](#s-0) — Android Auto-Backup (Build `.89`) ·
[S-2](#s-2) — Kategorie-Namen im Klartext (Build `.90`).

---

## S-0 — Android Auto-Backup ✅ GESCHLOSSEN {#s-0}

**Was war:** `android:allowBackup` war nicht gesetzt und stand damit auf dem
Android-Default `true`. Auto-Backup sichert `shared_prefs` **und** die
App-Verzeichnisse — hier also die SQLCipher-Datenbank (Chiffrat), den
Schlüsselspeicher (`EncryptedSharedPreferences`, **enthält den DB-Schlüssel**) und
die Klartext-WAVs unter `pending_audio`.

**Warum das schwer wog:** Schlüssel und Schloss wären gemeinsam in einem
Google-Konto gelandet. Die gesamte At-rest-Verschlüsselung aus AP-1/AP-2 adressiert
einen Angreifer, der die Datei sieht — dieser Pfad hätte ihm den Schlüssel dazu
gegeben. Und das ohne jeden Sync, im normalen Build.

**Behoben** in Build `.89`: `allowBackup="false"` plus `backup_rules.xml`
(`fullBackupContent`, Android ≤ 11) und `data_extraction_rules.xml` (Android 12+,
schließt zusätzlich `<device-transfer>` aus — ein eigener Abflussweg ohne Cloud).
Ein CI-Schritt verhindert das stille Zurückfallen.

**Bleibende Konsequenz:** siehe [Datenverlust](#datenverlust) unten.

---

## S-1 — Durable Klartext-WAV bis zur Transkription {#s-1}

**Was im Klartext liegt:** Die Aufnahme-WAV unter
`application-support/pending_audio`, von der Aufnahme bis zu dem Moment, in dem das
Rohtranskript in der verschlüsselten Datenbank steht.

**Wer es sehen könnte:** Wer Dateisystem-Zugriff auf das entsperrte Gerät hat
(Root, Forensik, Malware mit entsprechenden Rechten). Nicht: Cloud-Backup (seit
S-0 geschlossen), nicht: der Sync (Audio wird nie gesynct).

**Warum es so ist:** Die Crash-Recovery darf keine Notiz verlieren. Ein Absturz
zwischen Aufnahme und Transkription würde ohne durable Datei die Aufnahme
vernichten. Ein temp-Verzeichnis überlebt den Neustart nicht.

**Entscheidung:** Bewusste **Dauerausnahme**, so kurz wie möglich gehalten. Vom
Anlegen bis zum Rohtranskript besitzt genau eine Schicht die Datei:
`RecordingScreen` → nach finalisiertem Transfer `ProcessingScreen` → erst nach
durablem Anchor-`Ok` der Active Job. Cancel, System-Zurück, Sprachwechsel,
ungeplanter Dispose und Verlassen eines Anchor-Retry löschen eine noch nicht
übergebene WAV; hängende Stream-Cancels dürfen die Löschung nicht blockieren.
Ein Route-Abbau während des Anchor-Writes löscht nicht vor dessen Ergebnis:
`Ok` übergibt an den Job, `Err` räumt auf. Nach einem STT-Fehler bleiben der
durable Anker und die WAV für einen echten Retry erhalten. Nach erfolgreicher
Transkription oder explizitem Job-Abbruch wird sie gelöscht; verwaiste WAVs
räumt der `RecoveryService` beim Start weg.

**Gate:** keins. Wird nur neu bewertet, falls die Recovery-Architektur sich ändert.

---

## S-2 — Kategorie-Namen im Klartext ✅ GESCHLOSSEN {#s-2}

**Was war:** `categories.name`, `.description` und die Unterkategorien wurden vom
`EncryptedJournalRepository` bewusst durchgereicht. Notiz-Inhalte waren Chiffrat,
die Überschrift darüber nicht — „Therapie", „Scheidung", „Krebsvorsorge" sind bei
einem Tagebuch oft aussagekräftiger als der Text darunter.

**Warum die alte Begründung nicht trug:** Sie lautete „kollidiert mit dem
`seedDefaultCategories`-SQL". Das stimmte, betraf aber das **falsche Feld**. Die
Prüfung im Change `kategorien-verschluesseln` ergab:

| Feld | Herkunft | Nutzerdaten? | In SQL verglichen? |
|---|---|---|---|
| `name` | Default **oder** Nutzer-Eingabe | **ja — das Leck** | nein |
| `subcategories` | Nutzer-Eingabe | **ja** | nein |
| `description` | Compile-Konstante, sonst `''` | **nein** | **ja** |

`description` ist der Classifier-Prototyp: einkompilierte Konstante oder leer (die
UI bietet kein Eingabefeld). Sie zu verschlüsseln hätte nichts geschützt —
derselbe String steht im herunterladbaren App-Binary — und genau sie trägt den
SQL-Vergleich. `name` und `subcategories` dagegen werden in **keinem** `WHERE`
verglichen.

**Behoben** in Build `.90`: `name` + `subcategories` werden verschlüsselt,
`description` bleibt begründet Klartext. Die Kollision ist damit **verschwunden,
nicht umgangen**. Das Seeding bekommt seinen Katalog übergeben, damit die Namen
die E2EE-Grenze passieren, statt unterhalb davon zu entstehen. Zufälliges Nonce
(kein deterministisches Chiffrat) — es vergleicht niemand auf Namen, und
Determinismus verriete Gleichheit ohne Gegenwert.

**Die Entscheidung hat eine Voraussetzung, die wach gehalten wird:** Sie gilt nur,
solange Nutzer keine Beschreibung schreiben können. Das sichert ein **Test**
(`test/features/category_description_riegel_test.dart`), kein Kommentar —
entsteht je so ein Pfad, fällt er um und die Sache ist neu zu bewerten.

**Wirksam mit AP-4.** Der Decorator ist noch nicht verdrahtet; die
Bestands-Migration (`migrateCategoriesToCiphertext`, idempotent) läuft dort
gemeinsam mit der Inhalts-Migration.

---

## S-6 — Struktur-Metadaten der Kategorien bleiben sichtbar {#s-6}

**Was im Klartext liegt:** **Wie viele** Kategorien und Unterkategorien ein Nutzer
hat, ihre Farben und ihre Reihenfolge (`color_value`, `sort_order`, die Anzahl der
Einträge in `subcategories`). Der *Inhalt* ist seit S-2 geschützt, die *Struktur*
nicht.

**Wer es sehen könnte:** Server-Betreiber, Datenbank-Backup.

**Was sich daraus ableiten lässt:** Wenig, aber nicht nichts — etwa „dieser Nutzer
hat sich 14 eigene Bereiche angelegt" oder „hier kam gerade ein neuer dazu".

**Warum es so ist:** Diese Felder sind Anzeige-Metadaten; sie zu verbergen hieße,
das Datenmodell umzubauen (Padding, Sammel-Blob statt Spalten). Der Aufwand steht
in keinem Verhältnis zum Erkenntnisgewinn eines Angreifers.

**Entscheidung:** Akzeptiert. Bewusst als eigener Eintrag geführt, damit die
Grenze nicht mit S-2 als „erledigt" verschwindet.

**Gate:** keins. Neu bewerten, falls die Kategorien je feingranular werden
(z. B. frei benannte Themen in großer Zahl).

---

## S-7 — Temporärer Klartext-Markdown beim Teilen {#s-7}

**Was im Klartext liegt:** Während eines bewusst gestarteten Exports liegt der
Markdown-Inhalt kurz als `.md` unter dem app-eigenen Temp-Unterordner
`disponere_markdown_exports`. Die Ziel-App kann nach der Nutzerfreigabe eine
eigene Kopie behalten; das ist Zweck des Exports.

**Minimierung:** Interne Dateinamen sind zufällige UUIDs; der gewünschte
Anzeigename ist ausschließlich `share_plus`-Metadatum und kann keinen Pfad
wählen. Ein `finally` löscht die Datei nach Erfolg, Abbruch und Exception. Ein
best-effort Bootstrap-Sweep entfernt nach Prozessabbruch ausschließlich diesen
dedizierten Unterordner. Share-Fehler bleiben im aufrufenden Screen sichtbar.

**Entscheidung:** Akzeptierte, nutzerinitiierte Ausnahme. Ohne Klartextübergabe
kann eine bewusst gewählte Ziel-App den Eintrag nicht exportieren.

**Gate:** keins. Bei einem Wechsel der Share-API oder einer dauerhaften
Exportablage muss der Lifecycle neu bewertet werden.

---

## S-3 — Release-Builds mit Debug-Keystore signiert {#s-3}

**Was gilt:** `android/app/build.gradle.kts` nutzt im `release`-Block
`signingConfigs.getByName("debug")`.

**Wer es ausnutzen könnte:** Der Debug-Keystore ist auf jeder Entwicklermaschine
identisch und öffentlich bekannt. Jeder kann ein APK bauen, das für Android als
legitimes Update dieser App durchgeht.

**Warum es so ist:** Flutter-Template-Default; ermöglicht `flutter run --release`
ohne eigene Signierung. Für Sideload-Tests unkritisch.

**Entscheidung:** Für die Testphase akzeptiert.

**Gate: vor Store-Release.** Eigene Release-Signing-Config mit geschütztem
Keystore. `TODO(phase3)` liegt an der Stelle im Gradle-Skript.

---

## S-4 — Diagnose-Logging schreibt Klartext ins logcat {#s-4}

**Was im Klartext liegt:** Mit `--dart-define=DISPONERE_VERBOSE=true` schreibt
`vlog` Roh-Transkripte, Titel und Segmente ins Android-Log.

**Wer es sehen könnte:** Wer per `adb` am Gerät hängt; Bug-Report-Sammler;
Crash-Reporting-Werkzeuge, die Logpuffer mitnehmen.

**Warum es so ist:** Eine On-Device-Pipeline ohne Server-Telemetrie hat kein
anderes Diagnose-Werkzeug. Die Foreground-Service-Analyse (`.67`–`.72`) wäre ohne
`vlog` nicht möglich gewesen.

**Entscheidung:** Das Flag bleibt, aber der **Default ist aus** und der
dokumentierte Standard-Build setzt es nicht. Ein Diagnose-Build weist auf der
Startseite sichtbar darauf hin („Diagnose-Build · Klartext im Log"), damit man
einem APK ansieht, was es tut.

**Gate: vor Store-Release.** Store-Builds werden ohne das Flag gebaut; die Prüfung
gehört auf die Release-Checkliste.

---

## S-5 — `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` {#s-5}

**Was gilt:** Die Permission steht im Manifest und wird zur Laufzeit angefragt.

**Warum es so ist:** Aggressive OEMs (belegt: Samsung, `.71`/`.72`) beenden den
Foreground-Service trotz gültiger Konfiguration; ohne die Akku-Ausnahme pausiert
die Verarbeitung im Hintergrund.

**Kein Datenabfluss** — hier geht es um eine Store-Richtlinie: Google Play
beschränkt die Permission und verlangt eine Begründung.

**Entscheidung:** Für Sideload/Test behalten.

**Gate: vor Store-Release.** Bewerten, ob die Begründung Play-tauglich ist oder ob
der Fallback (Crash-Recovery holt die Notiz beim nächsten Start auf) reicht.

---

## Datenverlust: die Kehrseite von S-0 {#datenverlust}

Mit geschlossenem Backup, ohne aktiven Sync und ohne Recovery-UX gilt:

```
Deinstallation · Geräteverlust · Werksreset
        │
        ▼
   Daten sind endgültig weg.  Kein Cloud-Backup, keine zweite Kopie.
```

Das ist **kein neuer Zustand** — ein wiederhergestellter Schlüssel ohne passende
Datenbank (oder umgekehrt) hätte auch vorher nichts genützt. S-0 macht es nur
ehrlich.

**Bis AP-5 ist der Markdown-Export der einzige Ausweg** (Eintrag → System-Teilen).
Die app-eigene Klartextdatei existiert dabei nur während des Share-Aufrufs und
wird gemäß [S-7](#s-7) bereinigt; eine vom Nutzer gewählte Ziel-App darf eine
eigene Kopie behalten. Das ist eine bewusste Zwischenlösung, keine
Backup-Strategie.

**Die dauerhafte Antwort ist AP-4 + AP-5**: Sync als zweite Kopie,
Recovery-Passphrase als Schlüssel-Backup. Solange beides nicht steht, muss die
Onboarding-/Einstellungs-UX diesen Zustand benennen, statt ihn zu verschweigen —
`TODO(ap5)`.

---

## Verwandte Dokumente

- [Konzept_KI-Sprachtagebuch_Plan.md](Konzept_KI-Sprachtagebuch_Plan.md) — Datenschutzkonzept (das *Warum*)
- [../phase2/Implementierung_Phase2_MultiDevice-E2EE.md](../phase2/Implementierung_Phase2_MultiDevice-E2EE.md) — §5 Krypto, §11 offene Entscheidung zu S-2
- [../phase2/AP3-Backend-Plan.md](../phase2/AP3-Backend-Plan.md) — §1 Zero-Knowledge-Grenze: was der Server sieht
- [../../CLAUDE.md](../../CLAUDE.md) — harte Architektur-Regeln
