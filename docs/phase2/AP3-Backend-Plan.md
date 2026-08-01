# AP-3 — Backend-Plan (Sync-Infrastruktur)

> Der Bauplan für das Phase-2-Backend. **Status: Plan** (vor Provisionierung). Die
> App-seitige Verdrahtung (`db.connect()`) kommt erst in **AP-4** — AP-3 stellt nur
> die Infrastruktur bereit. Vorgelagert: [Implementierung Phase 2](Implementierung_Phase2_MultiDevice-E2EE.md)
> (§3 Architektur, §5 Krypto, §7 AP-3/AP-4, §9 Fallen), [Übergabe Phase 2](Uebergabe_Phase2.md).

**Erstellt:** 2026-07-14 · **Basis:** AP-0/AP-1/AP-2 fertig (E2EE-Decorator gebaut, noch nicht live)

## Entscheidungen (2026-07-14)

| Frage | Wahl | Konsequenz |
|---|---|---|
| Hosting | **Voll self-hosted** | Postgres + Auth + PowerSync auf eigener EU-Infra. Zieht Phase-3-Self-Hosting vor (mehr Betrieb jetzt, volle Datenhoheit). |
| Auth | **E-Mail Magic-Link** | Passwortlos (GoTrue). Account bleibt **optional**, strikt getrennt von der E2EE-Passphrase. |
| Region | **EU** | VPS + alle Container in der EU (z. B. Hetzner/Frankfurt). Metadaten liegen in der EU. |

---

## 1. Ziel & die Zero-Knowledge-Grenze

Zwei gekoppelte Geräte halten dieselben Einträge synchron über einen Server, der
**nur Chiffrat + unkritische Metadaten** sieht. Der Betreiber (= du selbst) *kann*
den Inhalt nicht lesen — der DEK erreicht den Server nie (E2EE aus AP-1/AP-2).

> **Diese Liste ist die Einzelquelle.** Andere Dokumente (Übergabe, STATUS)
> verweisen hierher, statt sie zu wiederholen — sie war schon einmal
> auseinandergelaufen. Wer den `EncryptedJournalRepository`-Decorator ändert,
> zieht sie **hier** nach.

**Was der Server sieht:**
- **Klartext-Metadaten:** `id`, `user_id`, `created_at`, `updated_at`, `status`,
  `language`, `title_confirmed`, `category_id`, `subcategory`, `confidence`,
  `order_index`, `done`, `color_value`, `sort_order` — die Sync-Rules/RLS brauchen sie.
- **Chiffrat:** `recordings.raw_transcript/cleaned_text/title/summary`,
  `statements.text`, `tasks.text/source_text` **und `categories.name` +
  `categories.subcategories`** (aus dem AP-2-Decorator, Präfix `enc:v1:`).
- **`categories.description` bleibt Klartext** — und das ist kein Kompromiss,
  sondern das Ergebnis der S-2-Prüfung: die Beschreibung ist der
  Classifier-Prototyp und trägt **keine Nutzerinformation**. Sie stammt aus dem
  einkompilierten Default-Katalog oder ist bei selbst angelegten Kategorien leer
  (die UI bietet kein Eingabefeld). Derselbe String steht im herunterladbaren
  App-Binary — verschlüsseln schützt nichts. Zugleich vergleicht der
  Prototyp-Refresh sie in SQL (`WHERE … AND description != ?`), was mit Chiffrat
  bräche. Ein Test hält die Voraussetzung wach
  (`test/features/category_description_riegel_test.dart`); fällt er, ist die
  Entscheidung neu zu treffen.
- **Bleibende Grenze:** Struktur-Metadaten sind sichtbar — **wie viele**
  Kategorien und Unterkategorien es gibt, samt Farbe und Reihenfolge. Inhalt ist
  geschützt, Struktur nicht. Das zu verbergen wäre ein Datenmodell-Umbau; siehe
  [Sicherheits-Register](../konzept/Sicherheits-Register.md).
- **Audio wird NICHT gesynct** — `audio_path` ist ein lokaler Pfad, geräte-spezifisch;
  Audiodateien bleiben lokal. Nur Transkript/Cleanup/Summary (verschlüsselt) syncen.

**Kernregel:** Sync-Rules bucketen ausschließlich über `user_id` — nie über Inhalt
(der Server *kann* Inhalt nicht lesen). Auth entscheidet nur „wer zieht welche
Chiffrat-Zeilen", **nicht** „wer darf entschlüsseln" (das ist die Passphrase).

---

## 2. Architektur (self-hosted, EU-VPS, Docker Compose)

```
                    ┌───────────────────────── EU-VPS (Docker Compose, TLS) ─────────────────────────┐
   GERÄT A          │                                                                                 │
 ┌─────────┐        │   ┌──────────┐   Magic-Link/JWT   ┌───────────┐                                  │
 │ App     │  Auth  │   │ GoTrue   │◄──────────────────►│ SMTP      │ (Transaktions-Mail, EU)          │
 │ supabase├───────►│   │ (Auth)   │                    └───────────┘                                  │
 │ _flutter│  Upload│   └────┬─────┘                                                                   │
 │         ├───────►│   ┌────▼─────┐        ┌──────────────────┐        ┌───────────────────────────┐  │
 │ power   │  (CRUD)│   │ PostgREST│───────►│  Postgres        │◄───────│  PowerSync Service         │  │
 │ sync    │◄───────┼───┤ (Data)   │        │  (Chiffrat +     │        │  (Sync-Rules: Bucket/user) │  │
 │ connect │Download│   └──────────┘        │   Metadaten, RLS)│        └───────────┬───────────────┘  │
 └─────────┘        │                       └──────────────────┘                    │ Download-Stream  │
   GERÄT B (identisch)                                                              ─┘                  │
                    └─────────────────────────────────────────────────────────────────────────────────┘
```

- **Postgres** — Datenspeicher (Chiffrat + Metadaten), RLS `user_id = auth.uid()`.
- **GoTrue** (Auth) — Magic-Link-Login, gibt JWTs mit `sub = user_id` aus.
- **PostgREST** — Daten-API, über die der Client **Uploads** (Insert/Update/Delete)
  schreibt; RLS erzwingt „nur eigene Zeilen". Kein eigener Upload-Server nötig.
- **PowerSync Service** — liest Postgres-Änderungen, streamt sie per Sync-Rules an
  die Clients (Download). Validiert GoTrue-JWTs.
- **Reverse-Proxy/TLS** (Caddy/nginx + Let's Encrypt) — HTTPS für alle Endpunkte.

> **Konkreter Weg:** Das sind exakt die Kernkomponenten von **Supabase**. Statt sie
> einzeln zu verdrahten, die **offizielle self-hosted Supabase-Compose** nehmen
> (Postgres + GoTrue + PostgREST + Kong) und **PowerSync self-hosted** (`powersync`-
> Image) daneben an dieselbe Postgres hängen. Vorteil: reife Compose-Files **und**
> die Client-Integration ist **identisch** zum managed Supabase-Pfad — nur die URLs
> zeigen auf die eigene Infra. Leichtere Alternative (weniger Container): Postgres +
> GoTrue + PowerSync + eigener Mini-Upload-Endpoint statt PostgREST.

---

## 3. Provisionierungs-Runbook (du, einmalig)

1. **EU-VPS** (z. B. Hetzner CX/CPX, Frankfurt), Docker + Docker Compose.
2. **SMTP** für Magic-Link-Mails: Transaktions-Anbieter mit EU-Option (Postmark/
   Brevo/eigene Domain-SMTP). GoTrue braucht Host/Port/User/Pass + Absender.
3. **Supabase self-hosted** (offizielle Compose) starten → Postgres, GoTrue (Magic-
   Link an: `MAILER_AUTOCONFIRM=false`, SMTP gesetzt), PostgREST. `.env`-Secrets
   (JWT-Secret, DB-Passwort, `ANON_KEY`/`SERVICE_ROLE_KEY`) sicher erzeugen.
4. **Schema + RLS** einspielen (`server/schema.sql`, §4.1).
5. **PowerSync self-hosted** starten, gegen die Postgres konfigurieren (Connection-
   String, GoTrue-JWKS/JWT-Secret zum Token-Validieren), **Sync-Rules** laden
   (`server/sync_rules.yaml`, §4.2).
6. **TLS**: Reverse-Proxy vor GoTrue/PostgREST/PowerSync, Let's-Encrypt-Zertifikate.
7. **An mich geben:** die öffentlichen URLs (Supabase-URL, `ANON_KEY`, PowerSync-URL).
   Die verdrahte ich in AP-4 als `--dart-define` (kein Secret im Repo).

---

## 4. Artefakte (ich, im Repo — ohne Infra)

### 4.1 Postgres-Schema + RLS (`self-host/postgres/init/`)
Tabellen spiegeln die App ([lib/core/db/schema.dart](../../lib/core/db/schema.dart)) 1:1
(gleiche Spaltennamen). Inhalt-Spalten = `text` (tragen Chiffrat), Metadaten typisiert.
Neu: `user_keys` (gesyncte Wrapper für den Multi-Device-Unlock, AP-5).

```sql
create table categories (
  id text primary key, user_id text not null,
  name text, color_value bigint, description text, sort_order int,
  subcategories text, updated_at text
);
create table recordings (
  id text primary key, user_id text not null,
  created_at text, updated_at text,
  audio_path text,                                        -- lokaler Pfad (Datei nicht gesynct; Spalte nötig für Upsert)
  raw_transcript text, cleaned_text text, summary text,   -- CHIFFRAT
  title text, title_confirmed int,                        -- title=CHIFFRAT, title_confirmed=Metadatum
  status text, language text
);
create table statements (
  id text primary key, recording_id text, user_id text not null,
  text text,                                              -- CHIFFRAT
  category_id text, subcategory text, confidence double precision,
  user_confirmed int, order_index int, created_at text, updated_at text
);
create table tasks (
  id text primary key, user_id text not null,
  text text, source_text text,                            -- CHIFFRAT (beide)
  done int, recording_id text, category_id text, subcategory text,
  created_at text, updated_at text
);
create table user_keys (                                  -- nur Wrapper, ohne Passphrase nutzlos
  user_id text primary key,
  argon2_salt text, wrapped_dek_passphrase text,
  wrapped_dek_recovery text, kdf_params text, updated_at text
);
-- RLS: jeder sieht/schreibt NUR eigene Zeilen.
alter table categories enable row level security;  -- (analog für alle Tabellen)
create policy own on categories using (user_id = auth.uid()) with check (user_id = auth.uid());
-- … je Tabelle; user_keys über user_id = auth.uid().
```

### 4.2 Sync-Rules (`self-host/powersync/sync_rules.yaml`) — Bucket pro `user_id`, nur Metadaten
```yaml
bucket_definitions:
  user_data:
    # Bucket-Parameter aus dem JWT (sub) — NIE aus Inhalt.
    parameters: select request.user_id() as user_id
    data:
      - select * from categories where user_id = bucket.user_id
      - select * from recordings where user_id = bucket.user_id
      - select * from statements where user_id = bucket.user_id
      - select * from tasks      where user_id = bucket.user_id
      - select * from user_keys  where user_id = bucket.user_id
```
> Syntax (`request.user_id()`, Bucket-Parameter) gegen die deployte PowerSync-Version
> prüfen — die Sync-Rules-DSL entwickelt sich.

### 4.3 Weitere Artefakte
- `self-host/docker-compose.yml` — der komplette Portainer-ladbare Stack
  (db + auth + rest + mongo + powersync + optional caddy), alles über `.env`.
- `self-host/README.md` — Schritt-für-Schritt (Portainer-Repository-Methode,
  Secrets erzeugen, verifizieren, URLs weitergeben). `.env.example` als Vorlage.
- App-Config: `--dart-define` `DISPONERE_SUPABASE_URL`, `DISPONERE_SUPABASE_ANON_KEY`,
  `DISPONERE_POWERSYNC_URL` (Defaults leer → Sync bleibt aus, wenn nicht gesetzt).

> **Materialisiert (2026-07-14):** Das komplette Bundle liegt unter
> [`self-host/`](../../self-host/README.md) — Compose, `.env.example`, Init-SQL
> (`postgres/init/`), PowerSync-Config + Sync-Rules, Caddyfile. **Nicht getestet**
> (Multi-Container, nicht lokal fahrbar) → Erst-Deploy ist ein Validierungslauf.

---

## 5. Client-Seite

**Gerüst gebaut (2026-07-14, noch nicht live):**
- `SupabaseConnector extends PowerSyncBackendConnector`
  ([lib/data/sync/supabase_connector.dart](../../lib/data/sync/supabase_connector.dart)):
  `fetchCredentials()` (GoTrue-JWT aus der Supabase-Session) + `uploadData()`
  (CRUD gegen PostgREST, `put`/`patch`/`delete`; nicht-retrybare Postgres-Fehler
  werden bestätigt statt die Queue zu blockieren).
- `SyncConfig` ([lib/core/sync/sync_config.dart](../../lib/core/sync/sync_config.dart)):
  URLs/Key aus `--dart-define` (`DISPONERE_SUPABASE_URL/_ANON_KEY`, `DISPONERE_POWERSYNC_URL`),
  `isConfigured`-Guard — Default **aus** (Test fixiert das). `supabase_flutter` als Dep.

**Fehlt für den Live-Schritt (AP-4/AP-5):**
- **E2EE-VOR-connect-Guard:** `db.connect(SupabaseConnector())` wird NUR aufgerufen, wenn
  `SyncConfig.isConfigured` UND das Repository der `EncryptedJournalRepository` (AP-2) mit
  entsperrtem Cipher ist → ab der ersten Sekunde nur Chiffrat (Implementierung §9). Sketch als
  `TODO(ap4)` in [database.dart](../../lib/core/db/database.dart).
- `Supabase.initialize` in `main` (mit den provisionierten URLs) + **Magic-Link-Login** (AP-5-UX).
- **Decorator-Flip:** `repositoryProvider` wrappt bei entsperrtem Cipher mit `EncryptedJournalRepository`.
- **Account-Anlegen:** beim ersten Login lokale UUID → Account-`user_id` via `migrateLocalUserId` (AP-0).
- **Konfliktauflösung:** Last-Write-Wins pro Zeile über `updated_at` (Start).

---

## 6. Sicherheit (Pflicht-Checks)

- **RLS überall an** — sonst könnte JWT-user A fremde (Chiffrat-)Zeilen
  überschreiben. `user_id = auth.uid()` für select/insert/update/delete.
- **Auth ≠ Entschlüsselung** — JWT gibt nur Chiffrat-Zeilen frei; Inhalt entsperrt
  allein die Passphrase→DEK. Auth-Leak ≠ Daten-Leak.
- **TLS zwingend** auf allen Endpunkten (sonst liegt der JWT/Chiffrat auf der Leitung).
- **Metadaten-Exposure bewusst:** Zeitpunkte, Kategorie-Zuordnung (`category_id`),
  Anzahl Einträge und **Kategorie-Namen** (Klartext) sind für den Server sichtbar.
  Auf eigener Infra weniger kritisch; falls Kategorie-Verteilung schützenswert →
  Kategorien verschlüsseln (kollidiert mit `seedDefaultCategories`-SQL, eigener Umbau).
- **JWT-Secret/DB-Passwörter** nur in der VPS-`.env`, nie ins Repo. App bekommt nur
  die öffentliche `ANON_KEY` + URLs (per `--dart-define`).
- **Zero-Knowledge-Beweis (DoD):** Postgres-Zeilen inspizieren → `raw_transcript`
  etc. beginnen mit `enc:v1:` und sind unlesbar; nur Metadaten sind Klartext.

---

## 7. Reihenfolge, DoD & offene Sub-Entscheidungen

**Reihenfolge:** AP-3 = Infra steht + Artefakte im Repo → **AP-4** verdrahtet
`connect()` + schaltet den E2EE-Decorator live (mit Guard) + Bestands-Migration
Klartext→Chiffrat → **AP-5** Unlock/Recovery-UX → **AP-6** QR → **AP-8** 2-Geräte-Test.

**DoD AP-3:** VPS läuft (Postgres/GoTrue/PostgREST/PowerSync/TLS); Schema+RLS+Sync-
Rules geladen; ein Test-Magic-Link-Login liefert ein gültiges JWT; PowerSync-
Instanz zeigt die Buckets. (Noch **kein** App-Sync — das ist AP-4.)

**Offene Sub-Entscheidungen:**
- Kategorien verschlüsseln? (Kategorie-Namen sonst server-sichtbar.)
- `updated_at` als `timestamptz` statt `text` (server-seitige Ordnung/Konflikte) —
  Start: `text` (App-Parität). Später prüfen.
- SMTP-Anbieter (EU) für Magic-Link.
- Backup-Strategie Postgres (verschlüsselte Dumps) — spätestens vor echten Daten.
```
