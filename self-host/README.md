# Disponere — Self-Hosting des Sync-Backends

Dieser Stack betreibt das **Zero-Knowledge-Sync-Backend**: zwei Geräte desselben
Nutzers bleiben synchron, der Server sieht **nur Chiffrat + Metadaten**. Alles läuft
auf deiner eigenen Infrastruktur, konfiguriert über eine `.env` — als Portainer-Stack
oder per Docker-Compose-CLI.

**Zeitbedarf:** ca. 45–60 Minuten (plus DNS-Wartezeit).

> **Reifegrad — ehrlich:** Dieser Stack wurde als Scaffold nach den offiziellen
> Image-Docs gebaut und **noch nie deployt**. Rechne beim ersten Anlauf mit 1–2
> Nachjustierungen (Image-Tags, einzelne `GOTRUE_*`- oder PowerSync-Keys). Der
> Abschnitt [Troubleshooting](#troubleshooting) deckt die wahrscheinlichen Stellen ab.

## Was drin ist

| Dienst | Image | Rolle |
|---|---|---|
| `db` | supabase/postgres | Daten (Chiffrat + Metadaten), Auth-Schema, RLS |
| `auth` | supabase/gotrue | E-Mail-**Magic-Link**, gibt JWTs aus |
| `rest` | postgrest/postgrest | Upload-Weg (CRUD mit RLS) |
| `mongo` | mongo | PowerSync-Bucket-Storage (interne Sync-Daten) |
| `powersync` | journeyapps/powersync-service | Download-Stream, Sync-Rules |
| `proxy` | caddy | TLS + Routing (optional, s. Schritt 2) |

**Sicherheitsmodell:** Der Login (JWT) entscheidet nur, *wer welche Chiffrat-Zeilen
zieht* — er entsperrt **nichts**. Entschlüsselt wird ausschließlich clientseitig mit
der Passphrase (E2EE). Server-Kompromittierung ≠ Daten-Kompromittierung.

---

## Voraussetzungen

- **VPS in der EU** (z. B. Hetzner CX22, Frankfurt) — mind. 4 GB RAM (Postgres +
  Mongo + PowerSync), Docker + Docker Compose installiert.
- **Domain**, z. B. `sync.example.eu`.
- **SMTP-Zugang** für die Magic-Link-Mails (Transaktions-Anbieter mit EU-Option,
  z. B. Postmark/Brevo — oder der SMTP deines Mail-Hosters).
- **Portainer** (optional, aber der bequemste Weg).

---

## Schritt 0 — DNS & Ports

1. **A-Record** setzen: `sync.example.eu` → IP deines VPS.
2. Prüfen (muss die VPS-IP zeigen):
   ```bash
   dig +short sync.example.eu
   ```
3. **Ports 80 und 443** in der Firewall öffnen (Caddy braucht 80 für die
   Let's-Encrypt-Prüfung, 443 für TLS):
   ```bash
   sudo ufw allow 80,443/tcp     # falls ufw aktiv ist
   ```

> Erst weitermachen, wenn `dig` die richtige IP liefert — sonst schlägt die
> Zertifikatsausstellung fehl.

---

## Schritt 1 — Secrets erzeugen

Führe das **einmal** aus und bewahre die Ausgabe sicher auf (Passwortmanager):

```bash
# Zwei Zufallsgeheimnisse
JWT_SECRET=$(openssl rand -base64 48 | tr -d '\n')
POSTGRES_PASSWORD=$(openssl rand -base64 24 | tr -d '\n')

# ANON_KEY = ein mit DEMSELBEN JWT_SECRET signiertes JWT der Rolle "anon".
# Die App braucht ihn; der Stack selbst liest ihn nicht.
pip install --quiet pyjwt
ANON_KEY=$(python -c "
import jwt, time
print(jwt.encode(
    {'role': 'anon', 'iss': 'supabase',
     'iat': int(time.time()),
     'exp': int(time.time()) + 10*365*24*3600},
    '''$JWT_SECRET''', algorithm='HS256'))")

echo "JWT_SECRET=$JWT_SECRET"
echo "POSTGRES_PASSWORD=$POSTGRES_PASSWORD"
echo "ANON_KEY=$ANON_KEY"
```

> **Wichtig:** Der `ANON_KEY` MUSS mit genau diesem `JWT_SECRET` signiert sein.
> Änderst du das Secret später, musst du den `ANON_KEY` neu erzeugen.

---

## Schritt 2 — Stack deployen

### Variante A: Portainer (empfohlen)

Nutze die **Repository-Methode** — nur so werden die mitgelieferten Config-/SQL-Dateien
(`postgres/init/`, `powersync/`, `caddy/`) mit eingebunden. Ein reines Copy-Paste der
Compose-Datei funktioniert **nicht**.

1. Portainer → **Stacks → Add stack → Repository**
2. Felder:
   - **Repository URL:** `https://github.com/krystianschmidt/Disponere.git`
   - **Repository reference:** `refs/heads/main`
   - **Compose path:** `self-host/docker-compose.yml`
3. **Environment variables** — alle Keys aus [`.env.example`](.env.example) anlegen:

   | Key | Wert |
   |---|---|
   | `SYNC_DOMAIN` | `sync.example.eu` |
   | `PUBLIC_AUTH_URL` | `https://sync.example.eu/auth/v1` |
   | `POSTGRES_PASSWORD` | aus Schritt 1 |
   | `POSTGRES_DB` | `disponere` |
   | `JWT_SECRET` | aus Schritt 1 |
   | `JWT_EXPIRY` | `3600` |
   | `SMTP_HOST` / `SMTP_PORT` / `SMTP_USER` / `SMTP_PASS` / `SMTP_SENDER` | von deinem Mail-Anbieter |
   | `APP_DEEP_LINK` | `disponere://auth-callback` |
   | `ANON_KEY` | aus Schritt 1 (nur zur Aufbewahrung) |

4. **Deploy the stack**

### Variante B: Docker-Compose-CLI

```bash
git clone https://github.com/krystianschmidt/Disponere.git
cd Disponere/self-host
cp .env.example .env
$EDITOR .env          # Werte aus Schritt 1 eintragen
docker compose up -d
```

### Schon ein Reverse-Proxy vorhanden?

Betreibst du bereits Traefik / Nginx Proxy Manager / Cloudflare Tunnel, lösche den
`proxy`-Service aus der Compose und bilde dort **dieselben Pfade** ab (inklusive
Präfix-Strip!):

| Öffentlicher Pfad | Ziel | Strip |
|---|---|---|
| `/auth/v1/*` | `auth:9999` | ja |
| `/rest/v1/*` | `rest:3000` | ja |
| `/powersync/*` | `powersync:8080` | ja |

> Die `/auth/v1`- und `/rest/v1`-Präfixe sind **nicht optional** — der Flutter-Client
> baut Supabase-konforme URLs. Ohne Strip landen die Requests im 404.

---

## Schritt 3 — Laufen alle Container?

```bash
docker compose ps          # bzw. in Portainer: Stack → Containers
```

Erwartet: `db`, `auth`, `rest`, `mongo`, `powersync`, `proxy` — alle `running`
(`db` zusätzlich `healthy`). Hängt einer im Restart-Loop → [Troubleshooting](#troubleshooting).

---

## Schritt 4 — Postgres prüfen

Das Init-SQL unter `postgres/init/` läuft **nur beim allerersten Start** auf einem
leeren Volume und legt Schema + RLS + die Publication `powersync` an.

```bash
# 1) Tabellen da? → categories, recordings, statements, tasks, user_keys
docker compose exec db psql -U postgres -d disponere -c "\dt"

# 2) Publication für PowerSync da? → powersync
docker compose exec db psql -U postgres -d disponere -c "select pubname from pg_publication;"

# 3) Logische Replikation aktiv? → logical
docker compose exec db psql -U postgres -d disponere -c "show wal_level;"

# 4) RLS aktiv? → alle 5 Zeilen mit rowsecurity = t
docker compose exec db psql -U postgres -d disponere -c \
  "select relname, relrowsecurity from pg_class where relname in ('categories','recordings','statements','tasks','user_keys');"
```

> **Init lief nicht?** (z. B. Volume war schon da) → Volume verwerfen und neu
> deployen: `docker compose down -v && docker compose up -d`.
> ⚠️ `-v` löscht die Daten — nur solange noch keine echten Notizen drin sind.

---

## Schritt 5 — Routing & Magic-Link testen

```bash
# 1) TLS + Basis-Routing → "Disponere sync backend"
curl https://sync.example.eu/

# 2) GoTrue erreichbar? → JSON mit Version/Settings
curl https://sync.example.eu/auth/v1/settings

# 3) PostgREST erreichbar? → 401/JSON (nicht 404) ist korrekt: ohne JWT kein Zugriff
curl -i https://sync.example.eu/rest/v1/recordings

# 4) Magic-Link auslösen → HTTP 200, danach kommt die Mail
curl -X POST https://sync.example.eu/auth/v1/magiclink \
  -H 'Content-Type: application/json' \
  -d '{"email":"du@example.eu"}'
```

**Bestanden, wenn:** (1) den Text liefert, (2) JSON liefert, (3) **nicht** 404 ist,
(4) 200 liefert **und die Mail ankommt** (Link enthält ein Token).

PowerSync abschließend:
```bash
docker compose logs --tail=50 powersync    # keine Fehler; wartet auf Clients
```
Buckets entstehen erst, wenn sich ein Client mit JWT verbindet — das ist AP-4.

---

## Schritt 6 — Werte an die App übergeben

Damit ist dein Teil fertig. Für den App-seitigen Live-Schritt (AP-4) werden diese
drei Werte als `--dart-define` einkompiliert (**kein Geheimnis**):

| dart-define | Wert |
|---|---|
| `DISPONERE_SUPABASE_URL` | `https://sync.example.eu` *(ohne Pfad!)* |
| `DISPONERE_SUPABASE_ANON_KEY` | dein `ANON_KEY` aus Schritt 1 |
| `DISPONERE_POWERSYNC_URL` | `https://sync.example.eu/powersync` |

> `DISPONERE_SUPABASE_URL` ist die **nackte Domain** — der Client hängt `/auth/v1`
> bzw. `/rest/v1` selbst an.

---

## Troubleshooting

Immer zuerst: `docker compose logs --tail=100 <dienst>`

| Symptom | Ursache / Fix |
|---|---|
| Caddy bekommt kein Zertifikat | DNS zeigt nicht auf den VPS, oder Port 80/443 zu (Schritt 0). |
| `auth` startet nicht / Restart-Loop | Meist ein `GOTRUE_*`-Key, den die Image-Version anders erwartet, oder DB nicht erreichbar. `docker compose logs auth`. |
| Magic-Link-Mail kommt nicht | SMTP-Zugangsdaten/Port (587 STARTTLS), Absender beim Anbieter verifiziert? `docker compose logs auth`. |
| `/auth/v1/...` liefert 404 | Präfix-Strip fehlt im Proxy (s. Schritt 2, Reverse-Proxy-Tabelle). |
| `/rest/v1/...` liefert 404 statt 401 | Dito — PostgREST wird nicht erreicht. |
| PostgREST: „role does not exist" | Rollen (`authenticator`/`anon`/`authenticated`) fehlen — kommen mit `supabase/postgres`; bei reinem `postgres`-Image separat anlegen. |
| `powersync` meldet Auth-Fehler | `client_auth` in `powersync/config.yaml` gegen die Image-Version prüfen (HS256-Secret vs. JWKS). |
| `powersync` findet keine Replikation | Publication `powersync` fehlt oder `wal_level ≠ logical` (Schritt 4). |
| Upload schlägt fehl: „column ... does not exist" | Postgres-Schema ist älter als die App. `postgres/init/01_schema.sql` spiegelt `lib/core/db/schema.dart` — Spalte nachziehen (`alter table ... add column ...`). |

---

## Betrieb

- **Backups:** `db-data` regelmäßig sichern (`pg_dump`, verschlüsselt ablegen) —
  spätestens bevor echte Notizen drin sind. `mongo-data` ist nur Sync-Cache und aus
  Postgres rekonstruierbar.
- **Updates:** Image-Tags sind bewusst gepinnt. Vor dem Hochziehen (v. a. PowerSync)
  Changelog lesen und danach Schritt 3–5 erneut fahren.
- **Schema-Änderungen:** Wächst das App-Schema (`lib/core/db/schema.dart`), muss
  `postgres/init/01_schema.sql` mitwachsen — bei laufender DB per `alter table`,
  da das Init-SQL nur beim ersten Start läuft.
