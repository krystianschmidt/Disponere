# Implementierung Phase 2 — Multi-Device + E2EE (+ voller Edit-Modus)

> **Für die Session, die Phase 2 startet:** Lies zuerst [CLAUDE.md](../../CLAUDE.md)
> (auto-geladen), dann [STATUS.md](../STATUS.md) für den lebenden Stand, dann dieses
> Dokument. Es beschreibt *was* Phase 2 baut, *in welcher Reihenfolge* und *welche
> Fallen den Stack betreffen*. Voraussetzung: **Phase 1 ist per Definition of Done
> abgenommen** (durchgehender On-Device-Loop, verschlüsselt, offline).
>
> **Status dieses Dokuments:** Plan (vor Implementierungsbeginn Phase 2). Modell- und
> Versionsangaben stammen aus dem aktuellen Tech-Stack in CLAUDE.md; das On-Device-/
> Local-First-Ökosystem bewegt sich schnell — PowerSync-, libsodium- und
> sodium_libs-Versionen vor Start erneut prüfen.
>
> Dies ist der **„eigene Leitfaden"**, den [Implementierung_Phase0-1_Lokaler-MVP.md](../phase1/Implementierung_Phase0-1_Lokaler-MVP.md)
> (Teil 4 & Teil 11) für Sync/E2EE angekündigt hat. Das Phase-0-1-Fundament ist
> **sync-fähig** angelegt (UUID-PK, `updated_at`/`user_id` überall, klare
> Verschlüsselungsgrenze, `JournalRepository`-Abstraktion) — Phase 2 ist damit **Anbau,
> kein Umbau**.

---

## 1. Was Phase 2 erreichen soll

Phase 1 liefert einen vollständigen Loop **auf einem Gerät**. Phase 2 macht daraus ein
**Mehrgeräte-Produkt, ohne die Datenschutz-Architektur aufzuweichen**: dieselben Einträge
auf Handy und Zweitgerät, synchron gehalten über einen Server, der **ausschließlich
Chiffrat** sieht (Zero-Knowledge). Dazu kommt der **volle Edit-Modus**, der in Phase 1
bewusst herausgehalten wurde.

Phase 2 zerfällt in zwei weitgehend unabhängige Stränge:

1. **Sync + E2EE** (der schwere, sicherheitskritische Teil): PowerSync-Anbindung,
   app-seitige Inhalts-Verschlüsselung vor dem Sync, Schlüssel-Architektur,
   Recovery-UX, Gerätekopplung per QR.
2. **Voller Edit-Modus** (Feature-Ausbau, lokal testbar, ohne Sync lauffähig):
   Text editieren, Wort-genaue Kategorie-Markierung, Markdown-Ansicht/-Export,
   Aufgaben-Tab.

Strang 2 kann parallel oder sogar **vor** Strang 1 gebaut und lokal abgenommen werden —
er berührt die Sync-Grenze nur über das Datenmodell (siehe §8).

### Definition of Done Phase 2

- Zwei gekoppelte Geräte zeigen **dieselben** Einträge; eine Aufnahme auf Gerät A
  erscheint nach Sync auf Gerät B, eine Kategorie-Korrektur auf B propagiert zu A.
- Der Sync-Server sieht **niemals Klartext** — verifizierbar, indem man die Postgres-/
  Backend-Zeilen inspiziert und dort nur Base64-Chiffrat + nicht-sensible Metadaten
  (IDs, Zeitstempel) findet.
- **Passphrase/Recovery-Key-Flow** steht: neuer Nutzer legt Passphrase an, bekommt einen
  Recovery-Key; Passphrase-Verlust ohne Recovery-Key = dokumentierter Totalverlust
  (kein serverseitiges Reset — das ist das Feature, nicht der Bug).
- **Gerätekopplung per QR** funktioniert: Zweitgerät scannt, erhält den Datenschlüssel
  verschlüsselt, kann fortan mitlesen/mitschreiben.
- **Edit-Modus** vollständig: bereinigten Text editieren, Wörter/Passagen per Hand einer
  Kategorie zuordnen, Markdown-Ansicht + Export, Aufgaben-Tab befüllt.
- Rohtranskript bleibt unangetastet und einsehbar; Edits ändern nie das Original.
- `flutter analyze` sauber; End-to-End auf **zwei** Android-12+-Geräten gefahren.

---

## 2. Ausgangslage — was aus Phase 1 trägt

Diese Bausteine sind schon sync-vorbereitet und werden **nicht neu gebaut**:

| Baustein | Datei | Phase-2-Relevanz |
|---|---|---|
| PowerSync-DB mit SQLCipher | [lib/core/db/database.dart](../../lib/core/db/database.dart) | `db.connect()` fehlt bewusst — genau hier setzt Sync an |
| Schema (categories/recordings/statements) | [lib/core/db/schema.dart](../../lib/core/db/schema.dart) | UUID-PK, `updated_at`, `user_id` überall — Sync-fähig by design |
| Zufälliger 32-Byte-DB-Schlüssel im Secure Storage | [database.dart:32](../../lib/core/db/database.dart#L32) | Bleibt der **at-rest**-Schlüssel; E2EE ist eine **zweite, getrennte** Schlüsselebene (siehe §5) |
| Repository-Interface | [lib/domain/services/journal_repository.dart](../../lib/domain/services/journal_repository.dart) | Wird um Edit-/Task-Methoden erweitert |
| Riverpod-DI | [lib/core/di/providers.dart](../../lib/core/di/providers.dart) | Bekommt `syncProvider`, `keyManagerProvider`, `cryptoProvider` |
| `user_id`-Default `'local'` | überall | Wird beim ersten Login durch die echte, stabile User-ID ersetzt |

**Wichtig:** In Phase 1 ist `user_id` überall hart `'local'` (siehe
[providers.dart:51](../../lib/core/di/providers.dart#L51)). Multi-Device braucht eine
**stabile, geräteübergreifende** User-ID. Die Migration `'local'` → echte User-ID ist
ein eigener, früh zu erledigender Schritt (§7, AP-0).

---

## 3. Architektur-Überblick — die drei neuen Grenzen

```
                    GERÄT A                                    GERÄT B
 ┌─────────────────────────────────────┐        ┌─────────────────────────────────┐
 │  Pipeline (unverändert, on-device)   │        │  (identisch)                    │
 │        │  Klartext                   │        │                                 │
 │        ▼                             │        │                                 │
 │  SQLCipher-DB  ←── DB-Key (lokal,    │        │  SQLCipher-DB ← eigener DB-Key  │
 │   (Klartext-Spalten intern)  random) │        │                                 │
 │        │                             │        │        ▲                        │
 │        │  Sync-Grenze:               │        │        │                        │
 │        ▼  VERSCHLÜSSELN vor Upload   │        │        │  ENTSCHLÜSSELN          │
 │  E2EE-Layer  ←── Data Encryption Key │        │  E2EE-Layer ← DEK (via QR       │
 │   (libsodium secretbox)   (DEK)      │        │              gekoppelt)         │
 │        │  Chiffrat                   │        │        ▲                        │
 └────────┼─────────────────────────────┘        └────────┼────────────────────────┘
          │                                                │
          └───────────────►  PowerSync-Service  ◄──────────┘
                             (Postgres-Backend)
                    sieht NUR: id, user_id, updated_at,
                    ciphertext-Blob. Niemals Klartext.
```

**Drei getrennte Schlüssel — nicht verwechseln (Details §5):**

1. **DB-Key** (at-rest, SQLCipher): pro Gerät, zufällig, bleibt im Secure Storage.
   Schützt die lokale Platte. **Wird nicht synchronisiert.** (Existiert schon aus Phase 1.)
2. **DEK — Data Encryption Key** (E2EE-Inhalt): pro Nutzer, **geräteübergreifend gleich**,
   verschlüsselt die sensiblen Spalten *vor* dem Sync. Muss auf gekoppelte Geräte
   übertragen werden.
3. **KEK — Key Encryption Key** (aus Passphrase via Argon2id): verschlüsselt (wrappt) den
   DEK für Storage/Recovery. Verlässt das Gerät nie; wird bei jedem Entsperren neu aus der
   Passphrase abgeleitet.

**Die zentrale Design-Entscheidung:** PowerSync-Sync-Rules laufen serverseitig — der
Server kann also **nur über Klartext-Metadaten filtern** (welche Zeilen gehören welchem
`user_id`). Deshalb bleiben `id`, `user_id`, `updated_at`, `created_at` **im Klartext**,
und **alle inhaltstragenden Spalten werden zu einem verschlüsselten Blob**. Sync-Bucket-
Definition operiert ausschließlich über die Klartext-Metadaten.

---

## 4. Harte Regeln für Phase 2 (zusätzlich zu CLAUDE.md)

- **Der Server ist ein blinder Briefkasten.** Er sieht `id`, `user_id`, `updated_at`,
  `created_at` und einen opaken `ciphertext`-Blob. Jede Spalte mit Nutzerinhalt
  (`raw_transcript`, `cleaned_text`, `summary`, `text`, `name`, `description`) wird
  **vor** dem Sync verschlüsselt. Kein Klartext-Inhalt darf je in eine synchronisierte
  Spalte.
- **Verschlüsseln vor dem Schreiben in die Sync-Sicht, nicht danach.** Die
  Verschlüsselung passiert an der Repository-/Sync-Grenze, nicht in der Pipeline. Die
  Pipeline arbeitet weiter mit Klartext-Modellen; sie weiß nichts von E2EE.
- **Rohtranskript bleibt unantastbar — auch bei Edits.** `recordings.raw_transcript` ist
  read-only für den Nutzer. Der Edit-Modus verändert nur `cleaned_text`/Statements/Tasks.
- **Kein serverseitiges Passwort-Reset.** Zero-Knowledge heißt: Der Betreiber *kann* nicht
  helfen. Recovery läuft ausschließlich über den beim Setup ausgegebenen Recovery-Key oder
  ein bereits gekoppeltes Gerät. Das muss im Onboarding schmerzhaft klar kommuniziert
  werden.
- **DEK verlässt das Gerät nur wrapped.** Bei QR-Kopplung wird der DEK mit einem
  ephemeren, aus dem QR-Secret abgeleiteten Schlüssel verschlüsselt übertragen — nie roh,
  nie über den Sync-Server.
- **Migrations müssen sync-kompatibel sein.** Kein Schema-Bruch, der auf einem noch nicht
  aktualisierten Zweitgerät die DB zerlegt. Additive Spalten, tolerantes Lesen.
- **Edit erhält Provenienz.** Ein vom Nutzer editierter/umkategorisierter Statement ist als
  `user_confirmed` markiert und wird von einer erneuten Pipeline-Verarbeitung nie
  überschrieben.

---

## 5. Schlüssel-Architektur (das Herz von Strang 1)

### 5.1 Die Schlüssel-Hierarchie

```
Passphrase (nur im Kopf des Nutzers)
    │  Argon2id (Salt pro Nutzer, serverseitig gespeichert — Salt ist nicht geheim)
    ▼
KEK — Key Encryption Key (256 bit, nur flüchtig im RAM)
    │  wrappt / entwrappt (libsodium secretbox / crypto_secretbox)
    ▼
DEK — Data Encryption Key (256 bit, zufällig bei Erst-Setup erzeugt)
    │  verschlüsselt jeden Inhalts-Blob (secretbox, Nonce pro Zeile)
    ▼
Inhalt (cleaned_text, summary, statements …)
```

**Warum die Indirektion (KEK wrappt DEK statt Inhalt direkt mit passphrase-Key)?**
Passphrase-Wechsel = nur den DEK neu wrappen, **nicht** die ganze DB neu verschlüsseln.
Und: Der **gleiche DEK** kann über mehrere „Wrapper" verfügbar gemacht werden —
passphrase-gewrappt **und** recovery-key-gewrappt **und** device-pairing-gewrappt. Drei
Türen zum selben Datenschlüssel.

### 5.2 Wo liegt was

| Artefakt | Speicherort | Geheim? |
|---|---|---|
| DB-Key (SQLCipher) | Secure Storage, pro Gerät | ja, gerätelokal |
| DEK (entwrapped, zur Laufzeit) | nur RAM, nach Entsperren | ja |
| DEK gewrappt mit KEK (`wrapped_dek_passphrase`) | Secure Storage + optional gesyncte Key-Zeile | Wrapper ist ohne Passphrase nutzlos |
| DEK gewrappt mit Recovery-Key | Secure Storage / Nutzer notiert Recovery-Key offline | Wrapper nutzlos ohne Recovery-Key |
| Argon2id-Salt | Key-Zeile (darf gesynct/serverseitig liegen) | nein (Salt ist öffentlich) |
| Recovery-Key (Klartext) | **nur beim Nutzer** (einmalig angezeigt, notiert) | ja — verlässt die App als Anzeige |

### 5.3 libsodium-Primitive (via `sodium_libs`)

- **KDF Passphrase → KEK:** `crypto_pwhash` (Argon2id), Parameter `MODERATE` als Start,
  auf dem Geräte-Floor (2021+/6–8 GB) messen und ggf. justieren. Interaktiv, darf ~1 s
  dauern.
- **Wrappen des DEK:** `crypto_secretbox_easy` (XSalsa20-Poly1305) mit KEK, frischer Nonce.
- **Inhalts-Verschlüsselung:** `crypto_secretbox_easy` mit DEK, **Nonce pro Zeile/Feld**
  (nie wiederverwenden — bei `updated_at`-Änderung neue Nonce).
- **Recovery-Key-Erzeugung:** 256 bit `randombytes`, für den Nutzer als Wortliste
  (BIP39-Stil) oder Base32-Gruppen darstellen.
- **QR-Pairing-Secret:** ephemer, siehe §6.

> **Warnung:** libsodium (`sodium_libs`) lädt native Binaries pro Plattform. Das ist die
> nächste „native `.so`"-Falle nach `libonnxruntime.so` — auf allen Ziel-ABIs (arm64-v8a
> zwingend) früh verifizieren, dass die Lib lädt. Siehe §9.

---

## 6. Gerätekopplung per QR (DEK-Transfer)

Ziel: Gerät B soll den DEK bekommen, **ohne** dass er je über den Server läuft und
**ohne** die Passphrase auf B eintippen zu müssen (bequemer, sicherer Zweitkanal).

**Ablauf (SPAKE2-/PAKE-artig, minimal):**

1. Gerät A (schon entsperrt, hat DEK im RAM) zeigt einen QR-Code mit einem **ephemeren
   öffentlichen Schlüssel** + kurzer Sitzungs-ID an. Optional zusätzlich eine kurze
   numerische Bestätigungs-PIN gegen MITM.
2. Gerät B scannt, erzeugt sein eigenes ephemeres Schlüsselpaar, leitet per
   `crypto_kx` (X25519 key exchange) ein gemeinsames Sitzungsgeheimnis ab.
3. A verschlüsselt den DEK mit dem Sitzungsschlüssel (`secretbox`) und übergibt ihn —
   entweder über einen zweiten QR-Code (A→B), oder über einen kurzlebigen, ebenfalls nur
   Chiffrat tragenden Pairing-Kanal des Sync-Backends (Postbox-Zeile, die nach Abholung
   gelöscht wird).
4. B entschlüsselt, wrappt den DEK lokal mit **seiner eigenen** Passphrase (B setzt eine
   eigene oder nutzt dieselbe — der DEK ist identisch, die Wrapper sind gerätelokal),
   legt DB-Key + gewrappten DEK an, ruft dann `db.connect()` auf und zieht den Bestand.

**Design-Regel:** Der DEK darf den Pairing-Kanal nur `secretbox`-verschlüsselt mit dem
frisch ausgehandelten Sitzungsschlüssel passieren. Der Server sieht auch hier nur Chiffrat.

**Fallback ohne Zweitgerät:** Recovery-Key eingeben → entwrappt den recovery-gewrappten
DEK → identischer Endzustand wie nach Kopplung.

---

## 7. Arbeitspakete & Reihenfolge

Empfohlene Reihenfolge: erst das Fundament (User-ID, Crypto-Layer isoliert testbar), dann
Backend, dann Sync verdrahten, dann UX. Strang 2 (Edit-Modus) kann jederzeit parallel
laufen.

### AP-0 — Stabile User-Identität (Voraussetzung für alles)
- `'local'` durch eine echte, geräteübergreifend stabile User-ID ersetzen. Diese ID
  hängt am Account (AP-3/Auth) bzw. wird beim Erst-Setup erzeugt und über QR/Recovery
  mitgereicht.
- Migrationspfad für bestehende Phase-1-Daten (`user_id = 'local'` → echte ID).
- `journalEntriesProvider`/`categoriesListProvider` von der Hart-`'local'`-Kopplung lösen.

### AP-1 — Crypto-Layer (isoliert, ohne Sync)
- Neues `lib/core/crypto/`: `KeyManager` (KEK/DEK/Recovery, Argon2id, wrap/unwrap),
  `ContentCipher` (encrypt/decrypt Feld ↔ Blob), reine Dart-Unit-Tests gegen Vektoren.
- **Ring-1-testbar ohne Gerät-Sync:** Round-trip encrypt→decrypt, Passphrase-Wechsel
  (nur DEK re-wrappen), Recovery-Key entsperrt denselben DEK.
- Abstraktes Interface in `domain/services/` (Regel „Interfaces abstrakt").

### AP-2 — E2EE-Sync-Repräsentation & Repository-Grenze
- **Schema-Entscheidung (siehe §8):** entweder (a) Inhaltsspalten durch eine einzige
  `ciphertext`-Spalte + Klartext-Metadaten ersetzen, oder (b) jede sensible Spalte einzeln
  als Blob. Empfehlung: **eine `payload`-Blob-Spalte pro Tabelle** + Klartext-Metadaten.
- Repository-Implementierung verschlüsselt beim Schreiben, entschlüsselt beim Lesen — die
  Domain-Modelle bleiben Klartext. Die Verschlüsselung ist für Features unsichtbar.
- Lokale Klartext-Sicht: PowerSync synct den Blob; eine lokale (nicht gesyncte) View/
  Spiegel-Tabelle hält Klartext für Queries/Suche — oder es wird beim Lesen entschlüsselt.
  **Entscheiden, ob Suche über Klartext-Spiegel oder nur In-Memory läuft.**

### AP-3 — PowerSync-Backend
- PowerSync-Service aufsetzen (gehostet für Phase 2; self-hosted ist Phase 3). Postgres-
  Backend, Sync-Rules **nur über Metadaten** (`user_id`-Bucket).
- Auth/Account-Minimum: Der Sync braucht eine authentifizierte `user_id` (JWT). Leichtes
  Auth (E-Mail-Magic-Link o. Ä.) — bewusst schlank, voller Account-Tier ist Phase 3.
- **Wichtig:** Auth authentifiziert nur *Wer darf welche verschlüsselten Zeilen ziehen* —
  es gibt **keinen** Zugriff auf Inhalte. Auth-Kompromittierung ≠ Daten-Kompromittierung.

### AP-4 — Sync verdrahten
- `db.connect(connector)` einschalten (in Phase 1 bewusst weg). `PowerSyncBackendConnector`
  mit Upload der lokalen Blobs, Download über Bucket.
- `syncProvider` in DI; Sync-Status-UI (verbunden/lädt/offline).
- **Konfliktlösung:** `updated_at`-Last-Write-Wins pro Zeile als Start (PowerSync-Default-
  nah). Feinere Merge-Strategie (z. B. Statement-Ebene) nur falls nötig dokumentieren.
- **Bestands-Migration Klartext→Chiffrat.** Neben den Inhaltsfeldern auch
  `EncryptedJournalRepository.migrateCategoriesToCiphertext()` aufrufen — gebaut
  und getestet im Change `kategorien-verschluesseln` (`.90`), **bewusst noch nicht
  aufgerufen**, weil ohne freigeschalteten DEK nichts zu verschlüsseln ist. Sie ist
  idempotent (Präfix-Prüfung) und arbeitet zeilenweise; ein Abbruch hinterlässt
  einen gemischten Bestand, den das tolerante Lesen trägt.
- **⚠️ Offene Reihenfolge-Frage (hier entscheiden, nicht überraschen lassen):**
  Das Seeding der Default-Kategorien läuft im **Bootstrap**. Steht zu diesem
  Zeitpunkt schon ein entsperrter DEK bereit? Wenn nein, gibt es zwei Wege —
  (a) Seeding hinter das Entsperren legen, oder (b) vor dem Entsperren mit dem
  Klartext-Repo seeden und direkt nach dem Unlock migrieren. Ohne bewusste
  Entscheidung entstehen beim Erststart Klartext-Kategorien, die niemand mehr
  anfasst. Siehe `openspec/changes/kategorien-verschluesseln/design.md`.

### AP-5 — Recovery- & Onboarding-UX
- Erst-Setup: Passphrase anlegen → DEK erzeugen → beide Wrapper (passphrase + recovery) →
  Recovery-Key **einmalig** anzeigen, Bestätigung „notiert".
- Entsperr-Screen bei App-Start (Passphrase → KEK → DEK in RAM).
- Klartext-Warnung: „Ohne Passphrase **und** Recovery-Key sind die Daten unwiederbringlich.
  Niemand kann sie wiederherstellen — das ist Absicht."

### AP-6 — QR-Gerätekopplung
- Wie §6. `mobile_scanner` o. Ä. für QR, `qr_flutter` fürs Anzeigen. PAKE via `crypto_kx`.
- Kopplungs-Screen auf beiden Seiten, PIN-Bestätigung gegen MITM.

### AP-7 — Voller Edit-Modus (Strang 2, lokal)
- **Text editieren:** `cleaned_text` editierbar machen; Edit setzt `updated_at`, Roh bleibt.
- **Wort-/Passagen-genaue Kategorie-Markierung:** über die Phase-1-„farbige Stelle antippen
  → Kategorie ändern"-Korrektur hinaus — Nutzer markiert selbst Spannen und weist Kategorien
  zu. Braucht ein Span-Modell (Offset-basiert) statt nur Statement-Ebene.
- **Markdown-Ansicht & Export:** Eintrag → Markdown (Überschrift, Stichpunkte, farbige/
  getaggte Passagen, Roh optional). Export als Datei / Teilen-Sheet.
- **Aufgaben-Tab:** Statements/Passagen, die als Aufgabe markiert sind, in den (schon im
  UI-Gerüst existierenden) Tasks-Tab heben. Erledigt-Status, `updated_at`.

### AP-8 — Verifikation Multi-Device
- Zwei Android-12+-Geräte, End-to-End (§ Definition of Done). Backend-Zeilen manuell auf
  Chiffrat prüfen.

---

## 8. Datenmodell-Änderungen

Additiv und sync-tolerant. Kern-Idee: **Metadaten Klartext, Inhalt als Blob.**

> **Anschluss an [Implementierung_Phase0-1 Teil 3](../phase1/Implementierung_Phase0-1_Lokaler-MVP.md):**
> Dort ist die Verschlüsselungsgrenze schon vordeklariert („Inhalts-Felder sind die
> sensiblen Daten … in Phase 2 kommt **Feld-Verschlüsselung vor dem Sync**"). Der
> Leitfaden dachte an **feldweise** Verschlüsselung; hier wird ein **zeilenweiser
> `payload`-Blob** empfohlen (ein `secretbox` pro Zeile statt pro Feld) — einfacher, ein
> Nonce-Handling pro Zeile, und die Domain-Modelle (`Recording`/`Statement`/`Category`)
> serialisieren ohnehin als Ganzes. Feldweise Blobs bleiben die Alternative, wenn
> feinere Offline-Merges nötig werden (§11).

**Vorschlag pro Tabelle** (Beispiel `recordings`):

| Spalte | Phase 1 | Phase 2 |
|---|---|---|
| `id`, `user_id`, `created_at`, `updated_at`, `status` | Klartext | **bleibt Klartext** (Sync-Rules/Bucketing brauchen sie) |
| `raw_transcript`, `cleaned_text`, `summary`, `audio_path` | Klartext-Spalten | wandern in **`payload` (Blob)** = `secretbox(DEK, {…})` |
| `payload` | — | **neu**: verschlüsseltes JSON aller Inhaltsfelder |
| `nonce` | — | **neu**: pro-Zeilen-Nonce (oder in `payload` gepackt) |

Analog `statements` (`text`, `category_id`? — Kategorie-Zuordnung könnte Metadatum bleiben,
wenn Kategorie-Existenz nicht als sensibel gilt; **Entscheidung treffen**: Ist die
Kategorie-Verteilung selbst schützenswert? Wenn ja → in Blob) und `categories`
(`name`, `description` → Blob; `color_value`, `sort_order` können Klartext bleiben).

**Neue Tabelle `user_keys`** (gesynct, aber selbst nur Wrapper — ohne Passphrase nutzlos):

| Spalte | Zweck |
|---|---|
| `user_id`, `updated_at` | Metadaten |
| `argon2_salt` | Salt (nicht geheim) |
| `wrapped_dek_passphrase` | DEK, gewrappt mit KEK |
| `wrapped_dek_recovery` | DEK, gewrappt mit Recovery-Key |
| `kdf_params` | Argon2-Parameter (opslimit/memlimit) — für spätere Härtung/Migration |

**Neue Tabelle/Felder für Tasks & Spans (Strang 2):**
- Aufgaben: entweder Flag `is_task`/`task_done` auf `statements` **oder** eigene
  `tasks`-Tabelle (`recording_id`, `text`, `done`, `updated_at`). Entscheiden nach UX.
- Span-Markierung: `statement_spans` (`recording_id`, `start_offset`, `end_offset`,
  `category_id`, `user_confirmed`) — falls Wort-genaue Markierung Statement-Grenzen sprengt.

**Migrationsregel:** Additiv einführen, Lesen tolerant (alte Zeilen ohne `payload` weiter
als Klartext lesen, beim nächsten Schreiben migrieren) — sonst zerlegt es ein
Zweitgerät mit altem Schema.

---

## 9. Kritische Stolperfallen (sparen Stunden)

- **PowerSync + E2EE = Sync-Rules nur über Metadaten.** Wer versucht, serverseitig über
  Inhalt zu filtern/bucketen, hat das Modell nicht verstanden — der Server *kann* Inhalt
  nicht lesen. Bucketing ausschließlich über `user_id`/Klartext-Metadaten.
- **Nonce-Wiederverwendung = Totalschaden.** `secretbox` mit derselben (DEK, Nonce) zweimal
  bricht die Vertraulichkeit. Bei **jeder** Neuverschlüsselung frische Nonce; nie eine
  Zeilennonce „recyceln".
- **`sodium_libs` ist die nächste native-`.so`-Falle.** Wie `libonnxruntime.so`
  (siehe [Uebergabe_Phase1.md §6](../phase1/Uebergabe_Phase1.md)): auf allen Ziel-ABIs prüfen, dass
  die Lib lädt, insbesondere arm64-v8a. Argon2id auf dem Geräte-Floor **messen** — zu harte
  Parameter machen das Entsperren quälend langsam, zu weiche schwächen den KEK.
- **DB-Key ≠ DEK.** Der SQLCipher-Key aus Phase 1 bleibt gerätelokal und wird **nicht**
  synchronisiert. Wer den DB-Key mit dem E2EE-DEK verwechselt, baut entweder ein Leck oder
  ein Gerät, das den Bestand nicht entschlüsseln kann.
- **Kein `db.connect()` vor stehendem Crypto-Layer.** Erst muss garantiert sein, dass nur
  Chiffrat in die gesyncten Spalten geht — sonst landet in der ersten Sekunde Klartext auf
  dem Server (und ist dort ggf. gecacht/indexiert, auch nach Löschen). Reihenfolge in §7
  einhalten.
- **Suche/Queries über verschlüsselte Spalten gehen nicht am Server.** Volltextsuche muss
  lokal über entschlüsselten Klartext laufen (lokaler Spiegel oder In-Memory). Vorher
  entscheiden, sonst baut man sich in eine Ecke.
- **Recovery-Key-UX ist sicherheitskritisch, nicht kosmetisch.** Einmal-Anzeige,
  Bestätigung, klare Verlustwarnung. Kein „später erinnern"-Schlupfloch, das Nutzer mit
  unverschlüsselt-nutzlosen Wrappern zurücklässt.
- **Edit darf die Pipeline-Provenienz nicht überschreiben.** `user_confirmed` schützt
  manuelle Korrekturen; eine erneute Klassifikation darf sie nicht platt machen.

---

## 10. Verifizieren (Pflicht vor „fertig")

1. `flutter analyze` sauber; Crypto-Unit-Tests grün (Round-trip, Passphrase-Wechsel,
   Recovery-Entsperrung).
2. **Zwei Android-12+-Geräte:** Aufnahme auf A → erscheint auf B; Korrektur auf B → auf A.
3. **Zero-Knowledge-Beweis:** Backend-Zeilen inspizieren → nur Chiffrat + Klartext-
   Metadaten, kein lesbarer Inhalt. (Das ist der DoD-Kernbeweis von Phase 2.)
4. **Recovery-Pfad:** App neu installieren, nur mit Recovery-Key entsperren → Daten wieder
   da. Ohne Passphrase **und** ohne Recovery-Key → bewusst kein Zugang.
5. **Kopplung:** Zweitgerät per QR koppeln → zieht Bestand, kann schreiben.
6. Edit-Modus: Text editieren, Passage umkategorisieren, Markdown exportieren, Task
   abhaken — alles persistiert, Roh unverändert, Sync propagiert.

---

## 11. Offene Entscheidungen (vor/während Phase 2 klären)

- **Blob-Granularität:** eine `payload`-Blob-Spalte pro Zeile (einfacher) vs. Feld-genaue
  Blobs (feinere Konflikt-Merges). Empfehlung: zeilenweiser Blob starten.
- **Ist die Kategorie-Zuordnung selbst schützenswert?** Wenn ja → `category_id` in den Blob
  (dann kann der Server nicht mal die Themen-Verteilung sehen). Kostet lokale Query-Bequem-
  lichkeit.
- **Auth-Minimum für Phase 2** vs. voller Account-Tier (Phase 3). Wie schlank darf's sein,
  ohne Phase 3 zu verbauen?
  → **Entschieden 2026-07-13: local-first, Account OPTIONAL.** Die App ist ohne Account voll
  on-device nutzbar; ein Account wird erst bei **AP-3 (Sync)** angelegt — er autorisiert nur den
  Download der eigenen Chiffrat-Zeilen, entsperrt keinen Inhalt (Sicherheits-Anker ist die
  Passphrase → DEK, AP-1/AP-5). Die in AP-0 erzeugte lokale User-ID wird beim Account-Anlegen auf
  die Account-ID umgeschrieben — **derselbe Mechanismus** `migrateLocalUserId`. Kein Login-Wall beim
  Erststart. Account-Pflicht-ab-Start bewusst verworfen (Login schützt nichts vor Sync + widerspricht
  dem on-device-Versprechen).
- **Konfliktauflösung:** Last-Write-Wins pro Zeile ausreichend, oder braucht es Statement-
  Ebene-Merge (zwei Geräte editieren denselben Eintrag offline)?
- **Audio-Sync:** `audio_path` verweist auf lokale Dateien — werden Audios überhaupt
  gesynct (groß!) oder bleiben sie gerätelokal? (Wahrscheinlich: nicht syncen, nur
  Transkript/Cleanup.)
- **Gehostetes vs. self-hosted Backend** für Phase 2 (self-host ist eigentlich Phase 3 —
  aber die Sync-Rules sollten portabel bleiben).
  → **Entschieden 2026-07-14: voll self-hosted ab Phase 2** (Postgres + GoTrue-Magic-Link +
  PostgREST + PowerSync, EU-VPS, Docker). Zieht Phase-3-Self-Hosting bewusst vor (mehr Betrieb,
  volle Datenhoheit). Client-Integration identisch zum managed-Supabase-Pfad (nur URLs). Details:
  [AP3-Backend-Plan.md](AP3-Backend-Plan.md).
- **KDF-Parameter-Migration:** Wie zieht man Argon2-Parameter nach (stärkere Hardware
  künftig), ohne alte Geräte auszusperren? → `kdf_params` in `user_keys` vorgesehen.

---

## 12. Doku-Landkarte

- [CLAUDE.md](../../CLAUDE.md) — Tech-Stack, harte Regeln, Phasenplan (auto-geladen)
- [docs/Implementierung_Phase0-1_Lokaler-MVP.md](../phase1/Implementierung_Phase0-1_Lokaler-MVP.md) — das Fundament, auf das Phase 2 aufsetzt (Datenmodell Teil 3, DB/SQLCipher Teil 4, `JournalRepository` Teil 2, DoD Teil 11)
- [docs/STATUS.md](../STATUS.md) — lebender Arbeitsstand
- [docs/Uebergabe_Phase1.md](../phase1/Uebergabe_Phase1.md) — Phase-1-Snapshot, native-`.so`-Fallen (§6 direkt relevant für `sodium_libs`)
- [docs/Konzept_KI-Sprachtagebuch_Plan.md](../konzept/Konzept_KI-Sprachtagebuch_Plan.md) — §5 Datenschutzkonzept, §10 E2EE-Ansatz/Risiken
- [docs/Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md) — warum der Stack so ist

> **Bei Phase-2-Start:** neuen `docs/Uebergabe_Phase2.md`-Snapshot anlegen (analog
> Uebergabe_Phase1.md), sobald die ersten Arbeitspakete stehen — und `STATUS.md` auf
> Phase 2 umstellen. (CLAUDE.md → „Doku aktuell halten": Phase abgeschlossen → neue
> Übergabe.)
