# Homepage

Docker Compose stack for [**Homepage**](https://gethomepage.dev) — a self-hosted dashboard with service widgets, Docker integration, and resource monitoring.

## Prerequisites

- Docker and Docker Compose v2
- A Cloudflare Tunnel or reverse proxy if you want external HTTPS access

## Quick start

1. **Environment file**

   ```bash
   cp .env.example .env
   ```

   Edit `.env` and set at minimum:
   - `PUID` / `PGID` — host user/group (commonly `1000` / `1000`)
   - `HOMEPAGE_ALLOWED_HOSTS` — hostname(s) used to access the dashboard (e.g. `homepage.yourdomain.com` or `localhost:3003`)
   - Service URLs and API keys for any widgets you want to enable

2. **Start**

   ```bash
   docker compose up -d
   ```

3. Open `http://localhost:3003` (or your configured hostname).

## Ports

| Service  | Port (host) | Notes  |
| -------- | ----------- | ------ |
| homepage | `3003`      | Web UI |

`dockerproxy` publishes **no host port at all**. Homepage reaches it as `dockerproxy:2375` over
`homepagenetwork`, so nothing outside that network can address the Docker API — including
`network_mode: host` workloads, which share the host loopback and would otherwise reach a
`127.0.0.1`-published proxy (see [`media/README.md`](../media/README.md)).

## Services

- **`homepage`** — the dashboard itself. Config lives in `./data/homepage/config/`, images in `./data/homepage/images/`.
- **`dockerproxy`** — [Tecnativa Docker Socket Proxy](https://github.com/Tecnativa/docker-socket-proxy) — exposes a read-only Docker API at `dockerproxy:2375` on `homepagenetwork` only, with no published host port. Homepage accesses Docker only through this proxy; the raw Docker socket is mounted only in the proxy container. `POST=0` ensures no write operations are possible. Note that `POST=0` blocks writes but still allows reads of container configuration, so the proxy must not be reachable from workloads you do not trust.

## Configuration files

All config lives under `./data/homepage/config/` and is hot-reloaded — no container restart needed after edits.

| File             | Purpose                                    |
| ---------------- | ------------------------------------------ |
| `settings.yaml`  | Global settings: layout, background, theme |
| `services.yaml`  | Service cards and widgets                  |
| `widgets.yaml`   | Info widgets (CPU, memory, disk, weather)  |
| `bookmarks.yaml` | Bookmark links                             |
| `docker.yaml`    | Docker integration (points to dockerproxy) |

## Background image

Images placed in `./data/homepage/images/` are available at `/images/filename.ext` in `settings.yaml`:

```yaml
background:
  image: /images/your-image.jpg
  blur: sm
```

The images directory maps to `/app/public/images` inside the container.

## Service variables

All sensitive values are passed via `HOMEPAGE_VAR_*` environment variables and referenced in `services.yaml` as `{{HOMEPAGE_VAR_*}}`. This keeps secrets out of the config files, which are committed to git.

### Cloudflare Tunnel widget

The Proxy section includes a `cloudflared` widget. Set these in `.env`:

| Variable                             | Description                                                                                     |
| ------------------------------------ | ----------------------------------------------------------------------------------------------- |
| `HOMEPAGE_VAR_CLOUDFLARED_URL`       | URL to the Cloudflare Zero Trust dashboard                                                      |
| `HOMEPAGE_VAR_CLOUDFLARED_ACCOUNTID` | Account ID from the Zero Trust dashboard URL: `https://one.dash.cloudflare.com/<accountid>/...` |
| `HOMEPAGE_VAR_CLOUDFLARED_TUNNELID`  | Tunnel UUID found in Networks → Tunnels → click tunnel name                                     |
| `HOMEPAGE_VAR_CLOUDFLARED_TOKEN`     | API token with **Account → Cloudflare Tunnel: Read** permission (not a tunnel token)             |

> The API token must be scoped to **Account**, not a Zone. Cloudflare's permission is named **"Cloudflare Tunnel"** in current docs, but some Account API Token permission pickers still list the same underlying permission under its legacy name, **"Argo Tunnel (Legacy)"** — if you don't see "Cloudflare Tunnel" as an option, look for that instead.
>
> Create the token as an **Account API Token** (Cloudflare's recommended, non-user-associated credential) rather than the deprecated https://dash.cloudflare.com/profile/api-tokens page.

### Gotify widget

The Notifications section includes a [`gotify`](https://gethomepage.dev/widgets/services/gotify/) widget (messages/apps/clients summary). Set in `.env`:

| Variable                   | Description                                                                 |
| -------------------------- | --------------------------------------------------------------------------- |
| `HOMEPAGE_VAR_GOTIFY_URL`  | Base URL of your Gotify server (same host/port as in `notifications/`).     |
| `HOMEPAGE_VAR_GOTIFY_KEY`  | **Client** token from the Gotify admin UI (**Clients**), not an application token used for API pushes. |

Gotify must run on the **same Docker host** as Homepage so `server: docker` / `container: gotify` resolve. If Gotify lives elsewhere, remove those two lines from `services.yaml` and keep `href` + `widget` only.

### Dockge card

The Monitoring section includes a Dockge card with Docker status. Set `HOMEPAGE_VAR_DOCKGE_URL` to the URL users should open, such as `http://<host-lan-ip>:5002` or its authenticated reverse-proxy URL. Dockge must run on the same Docker host for its container status to appear.

### Traefik Manager card

The Proxy section includes a Traefik Manager card with Docker status. Set `HOMEPAGE_VAR_TRAEFIK_MANAGER_URL` to `https://manager.lexcode.dev` (the container publishes no host port, so there is no direct `host:port` URL). It is LAN-only and not in the Cloudflare Tunnel. Traefik Manager must run on the same Docker host as Homepage for its container status to appear; see [proxy/README.md](../proxy/README.md#traefik-manager).

## Docker integration

`docker.yaml` points Homepage at the `dockerproxy` sidecar. Homepage has no direct Docker socket mount; only `dockerproxy` mounts the raw socket:

```yaml
docker:
  host: dockerproxy
  port: 2375
```

Services in `services.yaml` can then use `server: docker` and `container: <name>` to show container status.

## Layout

- `compose.yml` — services
- `.env.example` — template (no secrets)
- `./data/homepage/config/` — YAML config files (committed)
- `./data/homepage/images/` — background and custom images (committed)
