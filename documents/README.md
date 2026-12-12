# Documents stack (paperless-ngx + paperless-ai + paperless-gpt)

AI-powered document management. [paperless-ngx](https://docs.paperless-ngx.com/) handles storage, search, and the web UI. [paperless-ai](https://github.com/clusterzx/paperless-ai) automatically analyses and tags new documents using an LLM. [paperless-gpt](https://github.com/icereed/paperless-gpt) provides manual-review OCR, title, tag, and correspondent generation.

## Architecture

```
Raspberry Pi 5 (server)          Desktop / main machine
┌──────────────────────────────┐         ┌──────────────────────┐
│  paperless-ngx        :8001  │         │  Ollama  :11434      │
│  paperless-ai         :3001  │────────▶│  - minicpm-v (OCR)   │
│  paperless-gpt        :8811  │  LAN    │  - qwen3:8b (tagging)│
│  postgresql-paperless-ngx    │         └──────────────────────┘
│  redis (broker)              │
└──────────────────────────────┘
```

The Raspberry Pi 5 is not powerful enough for LLM inference. Ollama runs on the desktop and is exposed on the LAN so the Pi can reach it. See [Ollama LAN setup](#ollama-lan-setup) if it's not accessible yet.

## Services

| Service                    | Port   | Purpose                                                        |
| -------------------------- | ------ | -------------------------------------------------------------- |
| `paperless-ngx`            | `8001` | Document storage, search, web UI                               |
| `paperless-ai`             | `3001` | Automatic AI document analysis and tagging                     |
| `paperless-gpt`            | `8811` | Manual-review AI tagging, OCR, title generation                |
| `postgresql-paperless-ngx` | —      | PostgreSQL database for paperless-ngx (internal only)          |
| `postgresql-paperless-ngx-backup` | — | Daily compressed pg_dump of the paperless-ngx database    |
| `broker`                   | —      | Redis message queue (required by paperless-ngx, internal only) |

## Models (Ollama)

| Model       | Role                                                                      |
| ----------- | ------------------------------------------------------------------------- |
| `minicpm-v` | Vision OCR — reads raw document scans/images and extracts text            |
| `qwen3:8b`  | Text LLM — generates titles, tags, and correspondents from extracted text |

Both models load on demand; Ollama unloads them after 5 minutes of inactivity.

## Quick start

### 1. Environment file

```bash
cp .env.example .env
```

Edit `.env` and fill in:

| Variable                | How to get it                                               |
| ----------------------- | ----------------------------------------------------------- |
| `PAPERLESS_SECRET_KEY`  | `python3 -c "import secrets; print(secrets.token_hex(32))"` |
| `PAPERLESS_API_TOKEN`   | See step 4 below                                            |
| `OLLAMA_HOST`           | LAN IP of your desktop, e.g. `http://192.168.0.118:11434`   |
| `PUID` / `PGID`         | Run `id` on the Pi to get your user/group IDs               |
| `TZ`                    | Your timezone, e.g. `Europe/Lisbon`                         |
| `PAPERLESS_DB_USERNAME` | Postgres username for paperless-ngx (choose any)            |
| `PAPERLESS_DB_PASSWORD` | Postgres password for paperless-ngx (choose any)            |
| `PAPERLESS_DB_NAME`     | Postgres database name for paperless-ngx (choose any)       |
| `PAPERLESS_USERNAME`    | Your paperless-ngx admin username (for paperless-ai)        |

### 2. Create the folder structure

If you're using bind mounts (like this stack does), create the directories up front so Docker doesn't create them as root.

**Local directories** (on the Pi's SD card):

```bash
mkdir -p \
  data/paperless-ngx/{data,export,consume,redis} \
  data/postgresql-paperless-ngx \
  data/db_dumps \
  data/paperless-ai \
  data/paperless-gpt/{hocr,pdf}

# postgres runs as UID 999 inside the container — fix ownership so it can initialise
sudo chown -R 999:999 data/postgresql-paperless-ngx
```

**Remote directories** (on your NAS/external mount at `/data`):

```bash
mkdir -p \
  /data/documents/paperless/paperless-ngx/media \
  /data/documents/paperless/paperless-gpt/prompts
```

### 3. Pull Ollama models (on the desktop)

```bash
ollama pull minicpm-v
ollama pull qwen3:8b
```

### 4. Start the database and paperless-ngx first, then create an admin user

```bash
cd documents
docker compose up -d broker postgresql-paperless-ngx paperless-ngx
```

Wait ~20 seconds, then create a superuser:

```bash
docker compose exec paperless-ngx python3 manage.py createsuperuser
```

Generate the API token for that user:

```bash
docker compose exec paperless-ngx python3 manage.py drf_create_token <username>
```

Paste the token into `.env` as `PAPERLESS_API_TOKEN`.

### 5. Start the full stack

```bash
docker compose up -d
```

| URL                   | What             |
| --------------------- | ---------------- |
| `http://<pi-ip>:8001` | paperless-ngx UI |
| `http://<pi-ip>:3001` | paperless-ai UI  |
| `http://<pi-ip>:8811` | paperless-gpt UI |

### Paperless URL roles

Containers reach paperless-ngx through the Compose network using its service
name and container port. Keep `PAPERLESS_API_URL` set to
`http://paperless-ngx:8000/api` for paperless-ai and `PAPERLESS_BASE_URL` set to
`http://paperless-ngx:8000` for paperless-gpt.

Browsers and external clients cannot use the Compose service name. Use the
host-published URL `http://<pi-ip>:8001` or your configured public URL instead;
`PAPERLESS_PUBLIC_URL` supplies that external address to paperless-gpt.

## Optional Google Document AI credentials

The default stack uses Ollama and does not mount Google Cloud credentials. To
use Google Document AI, set `GOOGLE_APPLICATION_CREDENTIALS_HOST` in `.env` to
the host path of the dedicated credential file, configure the Google Document
AI environment values under `paperless-gpt` in `compose.yml`, and include the
opt-in override when starting the stack:

```bash
docker compose -f compose.yml -f compose.google-docai.yml up -d
```

The override requires the host path and mounts the file read-only at
`/app/credentials.json`. If this stack previously ran with Google credentials
mounted, assess and rotate those credentials according to your cloud security
policy.

## Usage

paperless-gpt processes documents by tag:

| Tag                      | Effect                                                                |
| ------------------------ | --------------------------------------------------------------------- |
| `paperless-gpt`          | Queue for **manual** review — you approve suggestions in the UI       |
| `paperless-gpt-auto`     | **Automatic** — title, tags, and correspondent applied without review |
| `paperless-gpt-ocr-auto` | **Automatic OCR** — runs vision OCR then updates the document         |

Tag a document in paperless-ngx, then visit the paperless-gpt UI to review or monitor progress.

## Ollama LAN setup

Ollama must listen on the LAN interface (not just `127.0.0.1`) for the Pi to reach it.

On the desktop (Arch Linux / Omarchy):

```bash
sudo mkdir -p /etc/systemd/system/ollama.service.d
sudo tee /etc/systemd/system/ollama.service.d/override.conf << 'EOF'
[Service]
Environment=OLLAMA_HOST=0.0.0.0:11434
EOF
sudo systemctl daemon-reload && sudo systemctl restart ollama
```

Verify from the Pi:

```bash
curl -sS http://<desktop-ip>:11434/api/version
```

## Backups and recovery

`postgresql-paperless-ngx-backup` writes a compressed `pg_dump` of the
paperless-ngx database once a day (`@daily`), after the database reports
healthy. It keeps 7 daily, 4 weekly and 6 monthly dumps by default; change that
with `PAPERLESS_DB_BACKUP_KEEP_DAYS`, `PAPERLESS_DB_BACKUP_KEEP_WEEKS` and
`PAPERLESS_DB_BACKUP_KEEP_MONTHS` in `.env`.

Dumps go to `data/db_dumps` by default, which is on the Pi's SD card, the same
disk as the database. To survive a disk failure, set `PAPERLESS_DB_BACKUP_DIR`
to a directory on backed-up storage, or copy `data/db_dumps` off-device. On the
Pi the intended target is the Unraid `Backups` share, mounted at `/data/backups`
(see the CIFS note in [media/README.md](../media/README.md)):

```bash
mkdir -p /data/backups/documents
# documents/.env
PAPERLESS_DB_BACKUP_DIR=/data/backups/documents
```

Check `mountpoint -q /data/backups` first: if the CIFS mount is down, the path
is still a valid empty directory on the SD card. The backup container runs as
root, which can write to the CIFS mount; the `uid=1000` mount option does not
block it.

The dump holds the database only: titles, tags, correspondents, custom fields
and OCR text. The document files themselves live under
`/data/documents/paperless/paperless-ngx/media` and are not in the dump. A
full restore needs both.

To restore a dump, stop the containers that use the database while keeping
PostgreSQL running, inspect the chosen compressed dump, and pipe it into `psql`:

```bash
docker compose stop paperless-ngx paperless-ai paperless-gpt postgresql-paperless-ngx-backup
gunzip -c data/db_dumps/daily/CHOSEN_DUMP.sql.gz |
  docker compose exec -T postgresql-paperless-ngx sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose up -d
```

Restore into an empty database unless the dump's contents explicitly support a
different procedure. Preserve `data/postgresql-paperless-ngx` before recovery so
the previous state remains available for rollback.

If the backup container logs a permission error writing `/db_dumps`, make the
directory writable by UID 999:

```bash
sudo chown -R 999:999 data/db_dumps
```

## Data layout

Storage is split between the Pi's local SD card (small, fast-access) and a remote mount at `/data` (large, backed-up).

**Local (Pi SD card) — `./data/`:**

```
documents/
├── compose.yml
├── compose.google-docai.yml # optional Google Document AI credential mount
├── .env                  # not committed
├── .env.example
└── data/                 # not committed (gitignored)
    ├── paperless-ngx/
    │   ├── data/         # search index and app state (rebuilable)
    │   ├── export/       # manual exports
    │   ├── consume/      # drop files here to auto-import
    │   └── redis/        # broker persistence (transient)
    ├── postgresql-paperless-ngx/  # postgres data (chown 999:999)
    ├── db_dumps/                  # daily pg_dump files (unless PAPERLESS_DB_BACKUP_DIR is set)
    ├── paperless-ai/              # paperless-ai state
    └── paperless-gpt/
        ├── hocr/         # hOCR output (if enabled, transient)
        └── pdf/          # enhanced PDF output (if enabled, transient)
```

**Remote (NAS/external mount) — `/data/`:**

```
/data/documents/paperless/
├── paperless-ngx/
│   └── media/            # stored documents and thumbnails ⚠️ largest directory — back this up
└── paperless-gpt/
    └── prompts/          # customisable AI prompt templates
```

Drop files into `data/paperless-ngx/consume/` and they will be automatically imported.
