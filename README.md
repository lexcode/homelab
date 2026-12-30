# Homelab

Personal infrastructure-as-code for Docker Compose stacks: media automation, a self-hosted audiobook and podcast server, a self-hosted music server (Kima, on the Unraid host), document management, shell history sync, shared coding-agent memory, lightweight host monitoring, container management, analytics, a Netflix IE acquisition feed, workflow automation (n8n), push notifications (Gotify and optional iGotify assistant for iOS), web-change monitoring (changedetection.io), home automation (Home Assistant), multi-room music (Music Assistant), DNS-level ad blocking, and a self-hosted dashboard.

```mermaid
flowchart TB
    subgraph ingress["Public ingress"]
        cf["Cloudflare Tunnel"]
        ts["Tailscale Funnel"]
    end

    subgraph docker["Docker Compose host"]
        traefik["proxy/traefik"]
        homepage["homepage/"]
        analytics["analytics/"]
        documents["documents/"]

        subgraph local["Other local stacks"]
            direction LR
            media["media/"]
            audiobookshelf["audiobookshelf/"]
            homeassistant["home-assistant/"]
            musicassistant["music-assistant/"]
            monitoring["monitoring/"]
            management["management/"]
            terminal["terminal/"]
            notifications["notifications/"]
            dns["dns/"]
            aimemory["ai-memory/"]
            resonarr["resonarr/"]
            teslamate["teslamate/"]
            n8n["n8n/"]
            n8nsandbox["n8n-sandbox/"]
        end
    end

    subgraph desktop["Desktop (LAN)"]
        ollama["Ollama :11434"]
    end

    cf -- tunnel --> traefik
    ts -- funnel --> traefik
    traefik -- HTTP --> homepage
    traefik -- HTTP --> analytics
    documents -- LAN --> ollama
```

## Layout

See **[docs/STRUCTURE.md](docs/STRUCTURE.md)** for a directory tree of the whole repo and each stack (compose files, `data/`, systemd units).

| Directory                    | Purpose                                                                                                                                                                             |
| ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [`media/`](media/)           | Servarr stack (qBittorrent over WireGuard PIA, Sonarr, Radarr, Lidarr, Chaptarr, Bazarr, Seerr, Prowlarr, FlareSolverr, slskd/Soulseek, SuggestArr, Beets, deunhealth) — see **[media/README.md](media/README.md)**. |
| [`audiobookshelf/`](audiobookshelf/) | LAN-only [Audiobookshelf](https://github.com/advplyr/audiobookshelf) audiobook, ebook and podcast server on the Raspberry Pi 5 — see **[audiobookshelf/README.md](audiobookshelf/README.md)**. |
| [`home-assistant/`](home-assistant/) | LAN-only [Home Assistant](https://www.home-assistant.io/) home automation at `home.lexcode.dev` — see **[home-assistant/README.md](home-assistant/README.md)**. |
| [`music-assistant/`](music-assistant/) | LAN-only [Music Assistant](https://www.music-assistant.io/) for playing the library on speakers and TVs — see **[music-assistant/README.md](music-assistant/README.md)**. |
| [`kima/`](kima/)             | [Kima](https://github.com/Chevron7Locked/kima-hub) music server, deployed on the Unraid host (compose lives here, runs there) — see **[kima/README.md](kima/README.md)**. |
| [`octo/`](octo/) | [Octo](https://github.com/winters27/octo) Subsonic proxy in front of the existing Navidrome, deployed on the Unraid host and routed LAN-only at `octo.lexcode.dev` (no Cloudflare Tunnel route) — see **[octo/README.md](octo/README.md)**. |
| [`documents/`](documents/)   | AI-powered document management (paperless-ngx + paperless-gpt with Ollama OCR and tagging) — see **[documents/README.md](documents/README.md)**.                                    |
| [`monitoring/`](monitoring/) | [Beszel](https://github.com/henrygd/beszel) hub plus co-located agent — see **[monitoring/README.md](monitoring/README.md)**.                                                       |
| [`management/`](management/) | [Dockge](https://github.com/louislam/dockge) Compose stack manager with click-to-update workflows — see **[management/README.md](management/README.md)**. |
| [`terminal/`](terminal/)     | [Atuin](https://atuin.sh/) self-hosted shell history sync server — see **[terminal/README.md](terminal/README.md)**.                                                                |
| [`analytics/`](analytics/)   | [Your Spotify](https://github.com/Yooooomi/your_spotify) self-hosted Spotify listening statistics — see **[analytics/README.md](analytics/README.md)**.                             |
| [`homepage/`](homepage/)     | [Homepage](https://gethomepage.dev) self-hosted dashboard with service widgets and Docker integration — see **[homepage/README.md](homepage/README.md)**.                           |
| [`notifications/`](notifications/) | [Gotify](https://gotify.net/) plus optional [iGotify assistant](https://github.com/androidseb25/iGotify-Notification-Assistent) for iOS push, and [changedetection.io](https://github.com/dgtlmoon/changedetection.io) for web-page change monitoring — see **[notifications/README.md](notifications/README.md)**. |
| [`teslamate/`](teslamate/)   | LAN-only Tesla vehicle telemetry, Grafana dashboards, PostgreSQL, Mosquitto, and backups — see **[teslamate/README.md](teslamate/README.md)**. |
| [`n8n/`](n8n/)               | LAN-only [n8n](https://n8n.io/) workflow automation with SQLite storage — see **[n8n/README.md](n8n/README.md)**. |
| [`n8n-sandbox/`](n8n-sandbox/) | Code-execution sandbox for n8n Assistant: sandbox-api, privileged Docker-in-Docker runner, and bundled SearXNG (`n8n-searxng.lexcode.dev`; sandbox API at `n8n-sandbox-api.lexcode.dev`) — see **[n8n-sandbox/README.md](n8n-sandbox/README.md)**. |
| [`ai-memory/`](ai-memory/) | [ai-memory](https://github.com/akitaonrails/ai-memory) server for shared coding-agent context — see **[ai-memory/README.md](ai-memory/README.md)**. |
| [`proxy/`](proxy/)           | [Cloudflare Tunnel](https://github.com/cloudflare/cloudflared) + [Traefik](https://traefik.io/) (with the [Traefik Manager](proxy/README.md#traefik-manager) route UI at `manager.lexcode.dev`) + optional [Tailscale Funnel](https://tailscale.com/kb/1223/funnel) for video/high-bandwidth services — see **[proxy/README.md](proxy/README.md)**.                                                  |
| [`dns/`](dns/)               | LAN DNS / filtering ([AdGuard Home](https://github.com/AdguardTeam/AdGuardHome)) — **primary** on Raspberry Pi 5, **secondary** on Unraid; DHCP DNS via **UniFi Dream Machine Pro** — see **[dns/README.md](dns/README.md)**. |
| [`resonarr/`](resonarr/)     | Resonarr API and persistent download worker, published from GHCR — see **[resonarr/README.md](resonarr/README.md)**. |
| [`systemd/`](systemd/)       | Optional systemd units to start each stack at boot — see **Boot with systemd** below.                                                                                               |

Each stack owns its `compose.yml`, `.env.example`, and runtime data under `./data/` (not committed).

## Requirements

- Docker and Docker Compose v2
- `jq` for the read-only stack status command
- Separate `.env` files per stack (copy from each `.env.example`)

Networks are isolated by design (for example media on `172.39.0.0/24`, monitoring on `172.39.1.0/24`, analytics on `172.39.2.0/24`, AdGuard Home on `172.39.5.0/24`, management on `172.39.8.0/24`, and Audiobookshelf on `172.39.10.0/24`). Adjust subnets in `.env` if they clash with your LAN or other projects.

## Validate configuration

Run the repository-wide validation gate to validate every stack from its committed `.env.example` without starting containers or printing rendered configuration. It reports one pass or fail per stack and exits non-zero when any Compose configuration is invalid.

```bash
bash scripts/validate.sh
```

Use `bash scripts/validate.sh --list` to show the discovered stack directories.

To run every check — shell syntax, ShellCheck (when installed), the tests in `tests/`, and the validation gate above — use the single test entrypoint. GitHub Actions runs the same command on every pull request and push to `main`.

```bash
bash scripts/test.sh
```

## Check stack status

Use the read-only status command to compare the services selected by the
rendered Compose configuration with the containers Docker reports. It exits
non-zero when an expected service is missing, exited, restarting, or unhealthy.
Services without a healthcheck are reported as `no-healthcheck`.
One-shot services (`restart: "no"`) that exited with code 0 are
reported as `completed` and pass; a non-zero exit still fails.

```bash
bash scripts/status.sh analytics
bash scripts/status.sh --all
```

Stacks are portable and the repo records no per-stack host
([ADR 0004](docs/adr/0004-per-host-stack-inventory.md)). Run the command on the
main Docker host (the Raspberry Pi 5). `--all` checks only stacks that have at
least one container there and prints `SKIP <stack> not-deployed` for the rest,
such as `kima/` and `octo/` (deployed on Unraid, by copying their configuration
into Compose Manager Plus). A named stack is always checked and fails if it is
not deployed. A stack that crashed and was removed is therefore not reported by
`--all`; name it to check it.

Compose profiles are opt-in here just as they are during startup. Pass each
profile explicitly when its services should be expected; otherwise optional
services are excluded and cannot cause false missing-service failures.

```bash
bash scripts/status.sh --profile tailscale proxy
```

## Media

See **[media/README.md](media/README.md)** for environment variables, ports, qBittorrent/VPN notes, an **example `/data` directory tree** (libraries and download folders), and **optional persistent CIFS mounts** when movies and TV live on a remote NAS under `/data`.

Quick start:

```bash
cd media
cp .env.example .env   # edit with your secrets and LAN/VPN settings
docker compose up -d
```

## Audiobookshelf

See **[audiobookshelf/README.md](audiobookshelf/README.md)** for the LAN-only `audio.lexcode.dev` route, library and state paths, permissions, backups, and the separate config/metadata directories. The stack runs on the Raspberry Pi 5 Docker host, not behind the media VPN.

Quick start:

```bash
cd audiobookshelf
cp .env.example .env   # set PUID/PGID, the library paths, and the host port
mkdir -p data/audiobookshelf/config data/audiobookshelf/metadata
sudo chown -R 1000:1000 data/audiobookshelf
docker compose up -d
```

The library paths must exist before startup — mount the audiobook share at `/data/audiobooks` (or set `AUDIOBOOKSHELF_AUDIOBOOKS_DIR` to wherever it is mounted) and create an empty `/data/ebooks` or `/data/podcasts` for library types you do not use.

Do **not** add `audio.lexcode.dev` to Cloudflare Tunnel; it is intentionally available only through the LAN DNS and Traefik.

## Home Assistant

See **[home-assistant/README.md](home-assistant/README.md)** for the LAN-only `home.lexcode.dev` route, first-run proxy trust setup, and why it uses host networking.

Quick start:

```bash
cd home-assistant
cp .env.example .env
mkdir -p data/config
docker compose up -d
cd ../proxy && docker compose up -d   # recreates Traefik so it can reach Home Assistant
```

Then trust the proxy (see the stack README); until then `home.lexcode.dev` returns 400.

Do **not** add `home.lexcode.dev` to Cloudflare Tunnel; it is intentionally available only through the LAN DNS and Traefik.

## Music Assistant

See **[music-assistant/README.md](music-assistant/README.md)** for playing the library on speakers and TVs, and which players can sync.

Quick start:

```bash
cd music-assistant
cp .env.example .env
mkdir -p data
docker compose up -d
```

Do **not** add `music-assistant.lexcode.dev` to Cloudflare Tunnel; it is intentionally available only through the LAN DNS and Traefik.

## Documents

See **[documents/README.md](documents/README.md)** for the full setup including Ollama LAN configuration, how to generate the paperless-ngx API token, model roles, and the tag-based processing workflow.

> Ollama runs on a separate, more powerful machine on the LAN. paperless-ngx and paperless-gpt run on the server (e.g. Raspberry Pi).

Quick start:

```bash
cd documents
cp .env.example .env   # set PAPERLESS_SECRET_KEY, PAPERLESS_API_TOKEN, OLLAMA_HOST
docker compose up -d broker paperless-ngx
docker compose exec paperless-ngx python3 manage.py createsuperuser
docker compose exec paperless-ngx python3 manage.py drf_create_token <username>
# paste token into .env, then:
docker compose up -d
```

## Monitoring

See **[monitoring/README.md](monitoring/README.md)** for Beszel hub and agent setup, environment variables, extra filesystem mounts, remote agents, and Dozzle container actions.

Quick start:

```bash
cd monitoring
cp .env.example .env   # set BESZEL_URL; add BESZEL_AGENT_KEY / TOKEN from the UI after first visit
docker compose up -d
```

## Container management

See **[management/README.md](management/README.md)** for Dockge setup, stack discovery, update guidance, reverse-proxy configuration, and Docker socket security considerations.

Quick start:

```bash
cd management
cp .env.example .env   # set HOMELAB_ROOT to this repository's absolute host path
mkdir -p data/dockge
docker compose up -d
```

## Terminal

See **[terminal/README.md](terminal/README.md)** for Atuin sync server setup, Postgres notes, and how to point shell clients at this server.

Quick start:

```bash
cd terminal
cp .env.example .env   # set ATUIN_DB_NAME, ATUIN_DB_USERNAME, ATUIN_DB_PASSWORD
docker compose up -d
```

## Analytics

See **[analytics/README.md](analytics/README.md)** for Spotify developer app setup, Cloudflare Tunnel configuration, DNS notes, and ARM/Raspberry Pi specifics.

Quick start:

```bash
cd analytics
cp .env.example .env   # set YOUR_SPOTIFY_API_ENDPOINT, YOUR_SPOTIFY_CLIENT_ENDPOINT, SPOTIFY_PUBLIC, SPOTIFY_SECRET
docker compose up -d
```

## Homepage

See **[homepage/README.md](homepage/README.md)** for config file layout, Docker integration via dockerproxy, background image setup, and service widget variables.

Quick start:

```bash
cd homepage
cp .env.example .env   # set HOMEPAGE_ALLOWED_HOSTS and service URLs/keys
docker compose up -d
```

## Notifications (Gotify + iGotify)

See **[notifications/README.md](notifications/README.md)** for ports, persistent data under `./data/gotify`, `./data/igotify`, and `./data/changedetection`, iOS assistant env vars, clients, and *arr Connect.

Quick start:

```bash
cd notifications
cp .env.example .env   # set GOTIFY_DEFAULTUSER_PASS; for Local iGotify set GOTIFY_* / SECNTFY_* per README
docker compose up -d
```

## TeslaMate

See **[teslamate/README.md](teslamate/README.md)** for the LAN-only Traefik route, Tesla API token setup, Grafana dashboards, and database backup guidance.

Quick start:

```bash
cd teslamate
cp .env.example .env   # set generated encryption/database/Grafana secrets
docker compose up -d
```

Do **not** add `tesla.lexcode.dev` to Cloudflare Tunnel; it is intentionally available only through the LAN DNS and Traefik.

## N8n

See **[n8n/README.md](n8n/README.md)** for the LAN-only Traefik route, SQLite data layout, webhook URL, and the `N8N_ENCRYPTION_KEY` used to encrypt workflow credentials. n8n Assistant's sandbox is a separate stack — see **[n8n-sandbox/README.md](n8n-sandbox/README.md)**.

Quick start:

```bash
cd n8n
cp .env.example .env   # set N8N_ENCRYPTION_KEY (openssl rand -base64 48); keep it permanent
mkdir -p data/n8n data/files && sudo chown -R 1000:1000 data
docker compose up -d
```

Do **not** add `n8n.lexcode.dev` to Cloudflare Tunnel; it is intentionally available only through the LAN DNS and Traefik. The Assistant sandbox in [`n8n-sandbox/`](n8n-sandbox/) has two more LAN-only names: `n8n-searxng.lexcode.dev` (search UI + JSON API) and `n8n-sandbox-api.lexcode.dev` (the `X-Api-Key` protected control plane). Do not add those to the Tunnel either.

## AI memory

See **[ai-memory/README.md](ai-memory/README.md)** for Raspberry Pi setup, bearer-token configuration, native-data migration, and desktop client integration.

Quick start:

```bash
cd ai-memory
cp .env.example .env   # set AI_MEMORY_AUTH_TOKEN and AI_MEMORY_ALLOWED_HOSTS
mkdir -p data
docker compose up -d
```

## Proxy

See **[proxy/README.md](proxy/README.md)** for Cloudflare Tunnel setup, adding public hostnames, and the optional [Tailscale Funnel](proxy/README.md#tailscale-funnel-optional) sidecar for publicly exposing a single service (for example Jellyfin) outside the Cloudflare CDN — Cloudflare’s terms prohibit proxying video.

Quick start:

```bash
cd proxy
cp .env.example .env   # set CLOUDFLARED_TOKEN; TS_AUTHKEY only if using Tailscale Funnel
docker compose up -d
```

This starts Cloudflare Tunnel and Traefik only. After configuring
the optional variables, enable [Tailscale Funnel](proxy/README.md#tailscale-funnel-optional)
with `docker compose --profile tailscale up -d`.

## DNS (AdGuard Home)

See **[dns/README.md](dns/README.md)** for bridge networking, port defaults vs Traefik, systemd-resolved, and **UniFi DMP** DHCP DNS (**primary** = Pi `dns/` stack, **secondary** = Unraid AdGuard).

Quick start:

```bash
cd dns
cp .env.example .env   # adjust ADGUARD_DNS_PORT / ADGUARD_HTTP_PORT if needed
docker compose up -d
```

## Boot with systemd (optional)

Unit files live in [`systemd/`](systemd/). They run each stack with `docker compose up -d` from the matching directory as oneshot services and are suitable for enabling stacks at boot on a single host. Successful activation means detached Compose startup completed; container health and restart behavior remain Docker/Compose responsibilities.

An active unit is therefore an orchestration result, not a health assertion.
Use `bash scripts/status.sh <stack>` (or `--all`) as the repository health
authority. The units intentionally have no `ExecStartPost` health hook because
application warm-up times vary, and a fixed delay or immediate health check
would turn normal startup into an unreliable unit failure.

The default `proxy.service` startup excludes the optional Tailscale Funnel
profile.

**Install (paths assume this repo at `/home/lexcode/git/homelab`; edit the unit files if your clone lives elsewhere):**

```bash
sudo cp systemd/*.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now media.service audiobookshelf.service home-assistant.service music-assistant.service documents.service monitoring.service management.service analytics.service terminal.service homepage.service notifications.service teslamate.service n8n.service dns.service ai-memory.service resonarr.service proxy.service
```

`n8n-sandbox.service` is optional: enable it only when n8n Assistant's sandbox is in use. It is ordered after `n8n.service`, because n8n owns `n8n-sandbox-network`.

**After pulling systemd unit updates:** The files in this repository are source
copies; systemd uses the installed copies under `/etc/systemd/system/`. Reinstall
them and reload systemd after pulling changes:

```bash
git pull
sudo cp systemd/*.service /etc/systemd/system/
sudo systemctl daemon-reload
```

Already-enabled units do not need to be enabled again. Updated behavior takes
effect the next time each unit starts, such as after a reboot. To apply changes
immediately, restart the affected units during a maintenance window; restarting
one of these units runs `docker compose down` before starting it again.

**Why `proxy.service` lists other stacks in `After=`:** The proxy stack includes [Traefik](https://doc.traefik.io/traefik/) joined to **external** Docker networks (`servarrnetwork`, `documentsnetwork`, etc.). Those networks are created when each respective `docker compose` stack starts. If `proxy.service` runs first, Compose fails with “network … not found.” The producer units use oneshot activation, so their `After=` ordering holds proxy startup until each `docker compose up -d` command has completed and created its network.

`teslamate.service` creates `teslamatenetwork`, so `proxy.service` starts after
it. TeslaMate is routed at `tesla.lexcode.dev` only on the LAN and deliberately
has no Cloudflare Tunnel hostname. `n8n.service` creates `n8nnetwork` and
`n8n-sandbox-network` the same way; n8n is LAN-only at `n8n.lexcode.dev`, and the
n8n Assistant sandbox is LAN-only at `n8n-searxng.lexcode.dev` (search UI + JSON API)
and `n8n-sandbox-api.lexcode.dev` (`X-Api-Key` protected control plane).
`n8n-sandbox.service` then joins `n8n-sandbox-network` as external, so it is
ordered *after* another stack's unit (`After=n8n.service`) rather than before
`proxy.service`. `n8n.service` in turn starts after `teslamate.service`, because
n8n imports `teslamatenetwork`.

Cross-stack ordering is encoded in `proxy.service`, `n8n.service`,
`n8n-sandbox.service`, and `resonarr.service`; other units only need
`After=docker.service` and `Requires=docker.service`.
`tests/systemd_order_test.sh` checks that every unit is ordered after the
stacks whose networks it imports as `external: true`.

**`Requires=` vs `After=`:** Other stacks do not use `Requires=` on each other so one failing service does not block Docker or unrelated stacks. Only `proxy` needs strict ordering relative to the stacks whose networks it imports.

## Secrets and git

Do not commit real `.env` files or credentials. Never put tunnel tokens, API keys, or passwords in `compose.yml` comments. Runtime database and agent state under `media/data`, `documents/data`, `monitoring/data`, `management/data`, `terminal/data`, `analytics/data`, `notifications/data`, `teslamate/data`, `n8n/data`, `n8n-sandbox/data`, `dns/data`, `ai-memory/data`, `home-assistant/data`, `music-assistant/data`, and similar paths are intended to stay local.

`.cursor/` is listed in `.gitignore` so editor-specific rules stay on your machine and are not shared via the repo; remove that line if you intentionally want to version Cursor project config.
