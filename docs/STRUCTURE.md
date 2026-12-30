# Repository layout

This document uses the same style as common monorepo README trees: **what lives where**, with short comments. Runtime state under `*/data/` is usually **not** committed (see `.gitignore`); paths shown are the intended layout after `docker compose up`.

---

Stacks are portable units: the repo records no per-stack host (see [ADR 0004](adr/0004-per-host-stack-inventory.md)). Today every stack runs on the Raspberry Pi 5 Docker host except `kima/` and `octo/`, which run on Unraid with their configuration copied into Compose Manager Plus. `scripts/status.sh --all` checks only the stacks deployed on the host it runs on.

## Whole project (`homelab/`)

```text
homelab/
├── README.md                 # Top-level overview, quick starts, systemd notes
├── .gitignore
├── .ai-memory.toml           # ai-memory workspace/project scope for this checkout
├── docs/
│   └── STRUCTURE.md          # This file
├── media/                    # Servarr + VPN + *arr stack
├── audiobookshelf/           # LAN-only audiobook and podcast server
├── asknavidrome/             # Public Alexa skill for the music library
├── home-assistant/           # LAN-only home automation
├── kima/                     # Kima music server (compose here, deployed on Unraid)
├── octo/                     # Octo Subsonic proxy (compose here, deployed on Unraid)
├── documents/                # paperless-ngx, AI helpers, broker, DBs
├── monitoring/               # Beszel hub + agent, Dozzle
├── management/               # Dockge Compose stack manager
├── terminal/                 # Atuin sync server + Postgres
├── analytics/                # Your Spotify (API + web + MongoDB)
├── homepage/                 # Homepage dashboard + docker socket proxy
├── notifications/            # Gotify, iGotify assistant, changedetection.io
├── resonarr/                 # Resonarr API and persistent download worker
├── teslamate/                # LAN-only TeslaMate + Grafana, Postgres, Mosquitto, backups
├── n8n/                      # LAN-only n8n workflow automation (SQLite)
├── n8n-sandbox/              # n8n Assistant code-execution sandbox (privileged runner)
├── ai-memory/                # Shared coding-agent memory server
├── proxy/                    # cloudflared + Traefik + Traefik Manager UI (+ optional Tailscale)
├── dns/                      # AdGuard Home
└── systemd/                  # Optional unit files to start stacks at boot
```

---

## `media/`

```text
media/
├── compose.yml               # qBittorrent/VPN, slskd's own VPN (vpn-slskd), Sonarr, Radarr, Lidarr, Chaptarr, Bazarr, Seerr, Prowlarr, FlareSolverr, slskd, SuggestArr, Beets, deunhealth
├── .env.example
├── README.md                 # Ports, /data layout, optional NAS mounts, Chaptarr, Soulseek and Beets workflows
├── beets/                    # Beets image and config (committed)
│   ├── Dockerfile            # beets + fpcalc + flac; idle container, manual imports only
│   ├── config.yaml           # Mounted read-only at /config/config.yaml
│   └── beet.sh               # Wrapper for the common `docker compose exec beets` commands
└── data/                     # Per-app config (not committed); create dirs before first run — see media/README.md
    ├── pia/
    ├── pia-shared/
    ├── pia-slskd/            # vpn-slskd's PIA state (slskd's own session)
    ├── pia-slskd-shared/     # port.dat for slskd's forwarded port
    ├── qbittorrent/
    ├── sonarr/
    ├── radarr/
    ├── lidarr/
    ├── chaptarr/
    ├── bazarr/
    ├── seerr/
    ├── prowlarr/
    ├── suggestarr/
    ├── slskd/                # slskd.yml, SQLite search/transfer state — local disk only
    └── beets/                # library.db, import.log
```

Host media libraries and downloads are expected under **`/data`** on the machine (bind mounts), as described in **media/README.md**.

---

## `asknavidrome/`

```text
asknavidrome/
├── compose.yml               # AskNavidrome Alexa skill, Traefik labels, health check
├── .env.example              # Skill ID, Navidrome user, server URL, hostname
└── README.md                 # Public exposure, Alexa console setup, checks
```

Reachable from the internet at `alexa.lexcode.dev` through the Cloudflare Tunnel.
No persistent data.

---

## `audiobookshelf/`

```text
audiobookshelf/
├── compose.yml               # Audiobookshelf, audiobookshelfnetwork, Traefik labels, health check
├── .env.example              # Host port, bridge subnet, PUID/PGID, TZ, library paths
├── README.md                 # LAN-only route, storage, permissions, backups, updates
└── data/                     # Not committed
    └── audiobookshelf/
        ├── config/           # SQLite DB, settings, generated secrets
        └── metadata/         # Covers and extracted metadata
```

Runs on the Raspberry Pi 5 Docker host, the same host as `media/` and `dns/`,
but on its own bridge network (`audiobookshelfnetwork`) so it needs neither the
VPN namespace nor `servarrnetwork`. The audiobook, ebook and podcast roots are
host paths from `.env` (`/data/audiobooks`, `/data/ebooks` and
`/data/podcasts` by default).
Traefik routes `https://audio.lexcode.dev` to the container **LAN-only** —
there is no Cloudflare Tunnel hostname.

---

## `home-assistant/`

```text
home-assistant/
├── compose.yml               # Home Assistant (host networking), Traefik labels
├── .env.example              # Time zone, optional jemalloc switch
├── README.md                 # Proxy trust setup, host networking, backups
└── data/
    └── config/               # Accounts, secrets, history database (not committed)
```

Available only on the LAN through Traefik at `home.lexcode.dev`; it has no Cloudflare Tunnel route.

---

## `documents/`

```text
documents/
├── compose.yml               # paperless-ngx, paperless-ai, paperless-gpt, broker, Redis, Postgres
├── .env.example
├── README.md                 # Ollama LAN, API token, tagging workflow
└── data/                     # DB volumes, app data (not committed)
```

---

## `monitoring/`

```text
monitoring/
├── compose.yml               # Beszel hub, Beszel agent, Dozzle
├── .env.example
├── README.md                 # Keys, mounts, remote agents, Dozzle actions
└── data/                     # Hub/agent state (not committed)
```

---

## `management/`

```text
management/
├── compose.yml               # Dockge UI and management network
├── .env.example
├── README.md                 # Setup, updates, proxying, and security guidance
└── data/
    └── dockge/               # Dockge settings (not committed)
```

Dockge mounts this repository at the same absolute host/container path and mounts the Docker socket with write access so it can manage the existing Compose stacks.

---

## `terminal/`

```text
terminal/
├── compose.yml               # Atuin server + Postgres + daily backups
├── .env.example
├── README.md                 # Client configuration
└── data/                     # Not committed
    ├── config/               # Atuin server config
    ├── database/             # Postgres data (PG 18+ layout under cluster dir)
    └── db_dumps/             # Backup images from postgres-backup-local
```

---

## `analytics/`

```text
analytics/
├── compose.yml               # your_spotify server + client + MongoDB
├── .env.example
├── README.md                 # Spotify app, tunnel, ARM notes
└── data/                     # MongoDB and app data (not committed)
```

---

## `homepage/`

```text
homepage/
├── compose.yml               # Homepage + Docker Socket Proxy
├── .env.example
├── README.md                 # Widget env vars, dockerproxy
└── data/
    └── homepage/
        ├── config/           # Dashboard YAML/JS/CSS (some files committed as templates)
        │   ├── settings.yaml
        │   ├── services.yaml
        │   ├── widgets.yaml
        │   ├── bookmarks.yaml
        │   ├── docker.yaml
        │   ├── kubernetes.yaml
        │   ├── proxmox.yaml
        │   ├── custom.js
        │   └── custom.css
        └── images/           # Background assets referenced from settings
```

Secrets belong in **`.env`** via `HOMEPAGE_VAR_*`; keep tokens out of committed YAML when possible.

---

## `notifications/`

```text
notifications/
├── compose.yml               # Gotify, iGotify assistant, changedetection.io (notificationsnetwork)
├── .env.example
├── README.md                 # Ports, data dir, clients, Homepage widget
└── data/                     # Per-service state (not committed)
    ├── gotify/
    ├── igotify/
    └── changedetection/
```

---

## `teslamate/`

```text
teslamate/
├── compose.yml               # TeslaMate, PostgreSQL, Grafana, Mosquitto, daily DB backups
├── .env.example              # TeslaMate encryption, database, Grafana, and retention settings
├── README.md                 # LAN-only Traefik setup, token onboarding, backups
└── data/                     # Not committed
    ├── database/             # PostgreSQL cluster
    ├── grafana/              # Grafana state
    ├── mosquitto/            # MQTT persistence
    ├── import/               # TeslaMate import files
    └── db_dumps/             # Daily PostgreSQL backups
```

TeslaMate is available only on the LAN through Traefik at `tesla.lexcode.dev`; it has no Cloudflare Tunnel route.

---

## `n8n/`

```text
n8n/
├── compose.yml               # n8n workflow automation (n8nnetwork)
├── .env.example              # hostname, timezone, encryption key
├── README.md                 # LAN-only Traefik setup, SQLite data layout, credentials key
└── data/                     # Not committed
    ├── n8n/                  # SQLite database and n8n state
    └── files/                # Optional working files for Read/Write File nodes
```

n8n is available only on the LAN through Traefik at `n8n.lexcode.dev`; it has no Cloudflare Tunnel route.

---

## `n8n-sandbox/`

```text
n8n-sandbox/
├── compose.yml               # n8n Assistant sandbox: sandbox-certs, sandbox-api, runner, SearXNG
├── .env.example              # sandbox version, shared secrets, two hostnames, memory ceilings
├── searxng-settings.yml      # enables SearXNG's JSON API for web search
├── README.md                 # Setup 2 wiring, memory/security notes, upgrade path
└── data/                     # Not committed
    ├── tls/                  # mTLS material generated by sandbox-certs
    └── runner-docker/        # Inner Docker daemon storage for the privileged runner
```

No editor and no database: this stack is only the sandbox that `n8n/` calls when n8n Assistant runs code. `n8n/` **owns** `n8n-sandbox-network` (it must stay startable on its own, the same reason `proxy/` owns `resonarrnetwork`); this stack joins it as `external: true` and reaches `sandbox-api` by service name. `sandbox-runner-1` is privileged Docker-in-Docker by design and publishes no ports.

Routed LAN-only via Traefik: `n8n-searxng.lexcode.dev` (search UI + JSON API) and `n8n-sandbox-api.lexcode.dev` (`X-Api-Key` protected control plane). `sandbox-runner-1` is never exposed, and n8n keeps using the internal `http://sandbox-api:8080`.

---

## `ai-memory/`

```text
ai-memory/
├── compose.yml           # ai-memory server (aimemorynetwork)
├── .env.example
├── README.md             # Pi setup, migration, and client configuration
└── data/                 # Wiki, database, logs, and other state (not committed)
```

---

## `proxy/`

```text
proxy/
├── compose.yml               # cloudflared, traefik, traefik-manager, optional tailscale-funnel, external Docker networks
├── .env.example
├── README.md                 # Tunnel token, hostnames, Tailscale Funnel setup, routing model
├── config/
│   ├── traefik/
│   │   └── dynamic/
│   │       ├── external.yml  # static routes for external-routed (non-Docker) backends (committed)
│   │       └── ui-managed.yml # routes created in Traefik Manager (runtime state, git-ignored)
│   └── tailscale-funnel/
│       └── serve.json        # Tailscale Serve/Funnel config (committed template)
└── data/                     # Traefik certs, tunnel and tailscale state (not committed)
    ├── traefik/
    ├── traefik-manager/      # config/ (settings, keys) and backups/ (pre-change copies)
    ├── nginx-proxy-manager/  # former NPM data, left as rollback insurance
    └── tailscale-funnel/
```

---

## `dns/`

```text
dns/
├── compose.yml               # AdGuard Home
├── .env.example
├── README.md                 # Ports, DHCP/DNS, UniFi notes
└── data/                     # AdGuard workdir (not committed)
```

---

## `resonarr/`

```text
resonarr/
├── compose.yml               # API behind Traefik plus a private queue worker
├── .env.example              # GHCR image pin, Spotify, auth, frontend-origin configuration
├── README.md                 # First deployment, OAuth, updates, rollback, backups
├── data/                     # SQLite state (not committed)
└── downloads-staging/        # Incomplete worker output (not committed)
```

The permanent music library is a host bind mount configured by
`RESONARR_MUSIC_HOST_PATH`; Resonarr finalizes completed files directly there.

---

## `octo/`

```
octo/
├── compose.yml               # Octo and its yt-dlp helper (optional octo-sonic profile)
├── .env.example              # Navidrome, Lidarr and Unraid path settings
└── README.md
```

Deployed on the Unraid host in front of the existing Navidrome; nothing runs on
this Docker host. The proxy stack routes `https://octo.lexcode.dev` (LAN only)
to Unraid as an external-routed backend.

## `kima/`

```text
kima/
├── compose.yml               # Kima all-in-one image — the Unraid deployment configuration
├── .env.example              # Image tag, Unraid paths, port, HTTPS cookie flag, callbacks
└── README.md                 # Deploying on Unraid, routing, GPU, performance, updates
```

Kima is **deployed on the Unraid host, not on this Docker host**: `compose.yml`
is the file pasted into Unraid's Docker Compose support, and runtime state
lives on Unraid under `/mnt/user/appdata/kima` (bind-mounted at `/data`),
not in a `data/` directory here. The proxy stack routes
`https://music.lexcode.dev` to Unraid as an external-routed backend.

---

## `systemd/`

```text
systemd/
├── README.md                 # Install paths, ordering (proxy After= other stacks)
├── media.service
├── audiobookshelf.service
├── home-assistant.service
├── media-beets-import.service # Oneshot: beet.sh import-auto (quiet-mode inbox import)
├── media-beets-import.timer  # Hourly trigger for the above; opt-in, not stack boot
├── documents.service
├── monitoring.service
├── management.service
├── terminal.service
├── analytics.service
├── homepage.service
├── notifications.service
├── teslamate.service
├── n8n-sandbox.service     # Joins n8n-sandbox-network; ordered after n8n.service
├── n8n.service
├── dns.service
├── ai-memory.service
├── resonarr.service
├── asknavidrome.service      # Ordered after proxy.service, which owns its network
└── proxy.service
```

Edit `WorkingDirectory=` in each unit if your clone is not at `/home/lexcode/git/homelab`.
