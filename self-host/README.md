# Disponere — Self-Hosting des Sync-Backends

Dieser Stack betreibt das **Zero-Knowledge-Sync-Backend**: zwei Geräte desselben
Nutzers bleiben synchron, der Server sieht **nur Chiffrat + Metadaten**. Er ist so
gebaut, dass ihn auch Fremde (nach dem Open-Source-Release) für ihren eigenen
Server nutzen können — ein Portainer-Stack, alles über `.env` konfiguriert.

> **Reifegrad:** Erst-Deploy = **Validierungslauf**. Image-Tags/ENV-Keys der
> Upstream-Images (GoTrue, PostgREST, PowerSync) wandern; beim ersten Hochfahren
> die Container-Logs prüfen. Bei Disponere-Entwicklung: die URLs an Claude geben,
> dann ziehen wir Rest-Fehler gemeinsam gerade.

## Was drin ist

| Dienst | Image | Rolle |
|---|---|---|
| `db` | supabase/postgres | Daten (Chiffrat + Metadaten), Auth-Schema, RLS |
| `auth` | supabase/gotrue | E-Mail-**Magic-Link**, gibt JWTs aus |
| `rest` | postgrest/postgrest | Upload-Weg (CRUD mit RLS) |
| `mongo` | mongo | PowerSync-Bucket-Storage (interne Sync-Daten) |
| `powersync` | journeyapps/powersync-service | Download-Stream, Sync-Rules |
| `proxy` | caddy | TLS + Routing (optional) |

**Sicherheitsmodell:** Login (JWT) entscheidet nur, *wer welche Chiffrat-Zeilen
zieht* — er entsperrt **nichts**. Entschlüsselt wird allein clientseitig mit der
Passphrase (E2EE). Server-Kompromittierung ≠ Daten-Kompromittierung.

---

## Voraussetzungen

- **VPS in der EU** (z. B. Hetzner, Frankfurt) mit Docker + Docker Compose.
- **Domain** (z. B. `sync.example.eu`), DNS-A-Record auf die VPS-IP.
- **SMTP-Zugang** für die Magic-Link-Mails (Transaktions-Anbieter mit EU-Option).
- **Portainer** (oder Docker Compose CLI).

## Schritt 1 — Secrets erzeugen

```bash
# JWT-Geheimnis (gemeinsam für GoTrue/PostgREST/PowerSync):
openssl rand -base64 48        # → JWT_SECRET
openssl rand -base64 24        # → POSTGRES_PASSWORD
```

**ANON_KEY** (ein mit `JWT_SECRET` signiertes JWT für die Rolle `anon`; die App
braucht ihn zum Initialisieren des Supabase-Clients). Mit Python erzeugen:

```bash
pip install pyjwt
python -c "import jwt,time; print(jwt.encode({'role':'anon','iss':'supabase','iat':int(time.time()),'exp':int(time.time())+10*365*24*3600}, 'DEIN_JWT_SECRET', algorithm='HS256'))"
```

## Schritt 2 — Stack in Portainer laden

Empfohlen: **Repository-Methode** (damit die `./`-Config-Dateien greifen).

1. Portainer → **Stacks → Add stack → Repository**.
2. Repository-URL des Disponere-Projekts, **Compose path:** `self-host/docker-compose.yml`.
3. Unter **Environment variables** die Werte aus [`.env.example`](.env.example)
   eintragen (`JWT_SECRET`, `POSTGRES_PASSWORD`, `ANON_KEY`, `SYNC_DOMAIN`,
   `PUBLIC_AUTH_URL`, `APP_DEEP_LINK`, `SMTP_*`).
4. **Deploy**.

_Alternativ CLI:_ `cp .env.example .env && $EDITOR .env && docker compose up -d`
(aus dem `self-host/`-Verzeichnis).

## Schritt 3 — Postgres logische Replikation

Das Init-SQL (`postgres/init/`, läuft nur beim **ersten** Start auf leerem Volume)
legt Schema + RLS + die Publication `powersync` an und setzt `wal_level=logical`
(Compose-Command). Prüfen:

```bash
docker compose exec db psql -U postgres -d disponere -c "select pubname from pg_publication;"      # → powersync
docker compose exec db psql -U postgres -d disponere -c "\dt"                                        # → categories, recordings, statements, tasks, user_keys
```

> Wurde das Volume vor korrektem Init angelegt, das SQL erneut einspielen
> (`psql < 01_schema.sql` …) oder das `db-data`-Volume verwerfen und neu deployen.

## Schritt 4 — Verifizieren (DoD AP-3)

1. **TLS/Routing:** `https://<SYNC_DOMAIN>/` liefert „Disponere sync backend".
2. **Magic-Link:** einen Test-Login gegen GoTrue auslösen (die App in AP-4, oder
   `curl -X POST https://<SYNC_DOMAIN>/auth/magiclink -d '{"email":"du@example.eu"}' -H 'Content-Type: application/json' -H "apikey: <ANON_KEY>"`)
   → E-Mail kommt an, Link enthält ein Token.
3. **PowerSync** läuft (`docker compose logs powersync` ohne Fehler; Health-Endpoint
   antwortet). Buckets erscheinen erst, wenn ein Client mit JWT verbindet (AP-4).

Noch **kein** App-Sync — das verdrahtet AP-4 (`db.connect()` + E2EE-Decorator live).

## Schritt 5 — URLs an Disponere/Claude

Für AP-4 brauche ich (kommen als `--dart-define`, **kein** Secret):
- `DISPONERE_SUPABASE_URL` = `https://<SYNC_DOMAIN>` (GoTrue+REST hinter `/auth` `/rest`)
- `DISPONERE_SUPABASE_ANON_KEY` = dein `ANON_KEY`
- `DISPONERE_POWERSYNC_URL` = `https://<SYNC_DOMAIN>/powersync`

---

## Betrieb

- **Backups:** `db-data` regelmäßig sichern (verschlüsselte `pg_dump`). Spätestens
  vor echten Daten. `mongo-data` ist nur Sync-Cache (aus Postgres rekonstruierbar).
- **Updates:** Image-Tags gepinnt — bewusst hochziehen und testen (v. a. PowerSync).
- **Ohne eigenen Proxy:** `proxy`-Service nutzen (Caddy holt Zertifikate). Mit
  vorhandenem Reverse-Proxy: `proxy` weglassen, extern auf `auth:9999`/`rest:3000`/
  `powersync:8080` routen.

## Bekannte Prüfpunkte (Erst-Deploy)

- GoTrue-ENV-Keys (`GOTRUE_*`) je nach Version leicht abweichend.
- PowerSync `client_auth` (HS256/Supabase-Secret vs. JWKS) gegen die Image-Version prüfen.
- PostgREST-Rollen (`authenticator`/`anon`/`authenticated`) bringt `supabase/postgres`
  mit; bei einem reinen `postgres`-Image müssten sie separat angelegt werden.
