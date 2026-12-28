# Proxy (Cloudflare Tunnel + Traefik + optional Tailscale Funnel)

Docker Compose stack for [**cloudflared**](https://github.com/cloudflare/cloudflared), [**Traefik**](https://doc.traefik.io/traefik/), [**Traefik Manager**](#traefik-manager) (a route-editing web UI), and an optional [**Tailscale Funnel**](https://tailscale.com/kb/1223/funnel) sidecar. The tunnels expose services over HTTPS without opening inbound ports on the router. Traefik listens on the host (`80`, `443`) and is attached to each stack's **named Docker network** so it can proxy to containers by service name.

Two ingress paths feed into Traefik:

- **Cloudflare Tunnel** for most hostnames (admin UIs, dashboards, low-bandwidth apps).
- **Tailscale Funnel** for a single public hostname that should **bypass Cloudflare's network** — typically a media server, since Cloudflare's [Self-Serve Subscription Agreement §2.8](https://www.cloudflare.com/terms/) prohibits using the Cloudflare proxy to serve video.

**Networks:** Traefik joins `servarrnetwork`, `analyticsnetwork`, `monitoringnetwork`, `documentsnetwork`, `terminalnetwork`, `homepagenetwork`, `managementnetwork`, `adguardnetwork`, `notificationsnetwork`, `teslamatenetwork`, `n8nnetwork`, `n8n-sandbox-network`, and `audiobookshelfnetwork` as `external: true` networks. Those networks must already exist — start the corresponding stacks once before bringing up the proxy stack, or use the [`systemd/`](../systemd/) units (see the root [README.md](../README.md#boot-with-systemd-optional)) so `proxy.service` starts after the other stacks. The separate `resonarrnetwork` is owned by this stack, so proxy startup creates it even when Resonarr is not deployed; Resonarr then joins it as an external network. `asknavidromenetwork` works the same way for [`asknavidrome/`](../asknavidrome/README.md).

## Routing model

Traefik discovers routes two ways, matching where the backend actually lives (a third, UI-written source is described under [Traefik Manager](#traefik-manager), [ADR 0005](../docs/adr/0005-traefik-manager-ui-managed-routes.md)):

- **Docker-routed backends** — a container defined in one of this repo's own stacks. Add `traefik.*` labels directly to that service in its own `compose.yml` (see any of `homepage/`, `media/`, `monitoring/`, `dns/`, `notifications/`, `management/` for examples). Traefik's Docker provider runs with `exposedByDefault=false`, so nothing is routed unless explicitly labeled — no stack accidentally becomes public.

  Minimum label set for a new Docker-routed backend:

  ```yaml
  labels:
    - traefik.enable=true
    - traefik.http.routers.<name>.rule=Host(`<name>.yourdomain.com`)
    - traefik.http.routers.<name>.entrypoints=websecure
    - traefik.http.routers.<name>.tls.certresolver=letsencrypt
    - traefik.http.services.<name>.loadbalancer.server.port=<container-internal-port>
  ```

  If the backend runs with `network_mode: service:vpn` (or any other shared-namespace sidecar pattern) it has no network attachment of its own — put the labels on the container that actually owns the network attachment instead (see `vpn` in `media/compose.yml`, which carries the router labels for both `prowlarr` and `qbittorrent`, each declaring its own `loadbalancer.server.port` explicitly).

  A backend with `network_mode: host` (`home-assistant/`) takes the same labels and needs no shared network: Traefik reaches it at `host.docker.internal`, mapped to the host by `extra_hosts` on the `traefik` service.

- **External-routed backends** — a device or host with no Docker Compose stack in this repo (a NAS, a router, another machine on the LAN). Add a static entry to [`config/traefik/dynamic/external.yml`](./config/traefik/dynamic/external.yml) instead — Traefik's file provider watches that directory and reloads on change, no restart needed.

## Traefik Manager

[Traefik Manager](https://traefik-manager.xyzlab.dev/docker.html) is a web UI for creating and editing Traefik routes, services and middlewares. It is served at **`https://manager.lexcode.dev`**, **LAN-only** like the Traefik dashboard: `*.lexcode.dev` is a DNS-only wildcard, and this hostname must **not** be added to the Cloudflare Tunnel (it can create routes to any backend).

How it is wired here:

- **Routes it shows and owns:** it loads two files from the directory Traefik's file provider already watches (`CONFIG_PATHS`). `config/traefik/dynamic/ui-managed.yml` is the only one it can edit (read-write bind mount; runtime state, git-ignored, and **must exist before the first `up`**, see Start below). `external.yml` is bind-mounted **read-only**, so its routes appear in the UI but cannot be changed there. Docker-label routes are not in either file, so the Routes tab does not list them; they appear read-only in the manager's Dashboard and Docker tabs, which read live from the Traefik API (the API URL below, no Docker socket needed). Edit them through their labels. If the UI fails to save `ui-managed.yml` with "Device or resource busy", it replaces the file by rename, which a single-file bind mount does not allow; fall back to mounting the directory. Verify on first use, along with whether the UI copes with the read-only `external.yml` (it should show it and refuse or ignore saves to it). Routes you want in version control still belong in `external.yml` or in Docker labels, edited by hand.
- **Traefik API URL:** in the first-run wizard use **`http://traefik:8091`** (the internal `traefik` entrypoint, reachable over `proxynetwork`), not the `:8080` the upstream docs show — `8080` is not a Traefik entrypoint in this stack.
- **Login:** on first start it generates an admin password and prints it to the log. Read it with `docker logs traefik-manager 2>&1 | grep -A3 AUTO-GENERATED`, then finish the wizard (TOTP is optional). **The password is logged only once, on the very first start** — recreating the container (for example after changing its environment) discards that log, and the stored hash cannot be read back. If it is gone, set a new one from a real terminal (it needs a TTY, so it will not work from a non-interactive shell):

  ```bash
  ssh -t <host> "docker exec -it traefik-manager flask reset-password --prompt"
  ```

  Add `--disable-otp` if the TOTP device is lost too. There is no secret in `.env` for this.
- **No Docker socket:** upstream offers socket-based Traefik restarts for static-config edits. They are not enabled: static config here is CLI flags in `compose.yml`, so the **Static Config** and **Plugins** tabs do not apply, and the Docker socket is a high-risk capability this stack avoids granting.
- **Runs as root** inside the container (upstream default) so it can write the bind mounts; it publishes no host port and is reachable only through Traefik.
- **Persistence:** `data/traefik-manager/config/` (settings, generated keys) and `data/traefik-manager/backups/` (copies taken before each change). Both are git-ignored; include them in host backups.
- **Image:** `ghcr.io/chr0nzz/traefik-manager:latest` (multi-arch, includes `linux/arm64`). Floating tag, so a `docker compose pull` can change the version; pin a release tag if you need reproducible deploys.
- **Health check:** none in `compose.yml`; the image ships its own (`curl -f http://localhost:5000/`), which `docker ps` reports as `healthy`.
- **Trusted proxies:** `TRAEFIK_MANAGER_TRUSTED_PROXIES` (in `proxy/.env`; optional so a missing value cannot block the rest of the proxy stack, but you should set it) is set to `proxynetwork`'s subnet so only Traefik's forwarded client IP is believed; unset or empty, the app falls back to its default (verify on first use) and is expected to trust every private range and anything on the LAN could spoof the IP in its rate limits and audit log. The subnet is Docker-assigned per host (`docker network inspect proxynetwork`), so update it if the network is recreated.

## TLS: DNS-01, not HTTP-01

Every router shares **one `*.yourdomain.com` wildcard certificate**, obtained via DNS-01 through Cloudflare's API (`CF_DNS_API_TOKEN`) rather than per-host HTTP-01. This isn't a style choice — most homelab subdomains resolve to a private LAN IP (DNS-only, not proxied through Cloudflare) or don't have a public DNS record at all, so they're not reachable from Let's Encrypt's HTTP-01 validation servers and per-host HTTP-01 simply cannot work for them. DNS-01 only needs the API token to prove control of the DNS zone — it doesn't care whether the specific hostname is publicly routable, so one wildcard covers every host uniformly regardless of how (or whether) it resolves publicly.

The wildcard's `domains` (main + SAN) only needs declaring **once** — see the `jellyfin-cloudflare` router in `config/traefik/dynamic/external.yml`. Every other router just references `tls.certresolver: letsencrypt` (or the equivalent label) and Traefik matches it against the already-obtained wildcard by SNI automatically. Don't redeclare `domains` elsewhere — it's unnecessary and would just trigger a redundant ACME request.

Tailscale Funnel's route (`jellyfin-tailscale`) is the one exception: it has no `tls:` block at all, since Tailscale terminates TLS at its own edge before traffic ever reaches Traefik, and `*.ts.net` isn't part of your domain's zone anyway — the wildcard couldn't cover it even if requested.

## Prerequisites

- A Cloudflare account with a domain
- A tunnel created in the [Cloudflare Zero Trust dashboard](https://one.dash.cloudflare.com) → Networks → Tunnels
- A Cloudflare API token scoped to `Zone:DNS:Edit` on your zone (Cloudflare dashboard → My Profile → API Tokens → Create Token → "Edit zone DNS" template) — Traefik uses this for DNS-01 certificate validation. See [TLS: DNS-01, not HTTP-01](#tls-dns-01-not-http-01) for why.
- Other homelab stacks that define the external networks above (at least once) before the proxy stack, if you rely on Traefik's cross-network routing

## Quick start

1. **Create a tunnel** in the Cloudflare dashboard and copy the tunnel token.

2. **Environment file**

   ```bash
   cp .env.example .env
   ```

   Set `CLOUDFLARED_TOKEN` to the token from the tunnel dashboard, `ACME_EMAIL` to an address for Let's Encrypt expiry notices, `CF_DNS_API_TOKEN` to the DNS-edit token from Prerequisites above, and `TRAEFIK_DASHBOARD_AUTH` to a `user:hash` pair for the dashboard (generate with `openssl passwd -apr1`, then **double every `$`** — see the note in `.env.example`).

3. **Start other stacks first** (or use systemd ordering) so external Docker networks exist.

4. **Start**

   ```bash
   touch config/traefik/dynamic/ui-managed.yml   # Traefik Manager's file must exist, or Docker creates a directory there
   docker compose up -d
   ```

   This starts Cloudflare Tunnel, Traefik and Traefik Manager. Tailscale Funnel is excluded by default through the `tailscale` Compose profile.

5. **Traefik dashboard:** `https://traefik.lexcode.dev/dashboard/`, behind basicauth (`TRAEFIK_DASHBOARD_AUTH`). It is routed like any other backend — `websecure` entrypoint, wildcard cert — and is reachable **on the LAN only**: `*.lexcode.dev` is a DNS-only wildcard pointing at the Docker host, and this hostname is deliberately absent from the Cloudflare Tunnel ingress, so it is not publicly routable. TeslaMate at `tesla.lexcode.dev` and Octo at `octo.lexcode.dev` follow the same LAN-only model.

   The dashboard and its `/api` have **no authentication of their own**, and `/api` returns every router, service and backend address in the lab. The basicauth middleware is the only thing guarding it — don't remove it, and don't add this hostname to the tunnel.

   A **break-glass path** remains for when the cert or the auth middleware is itself what's broken: an unauthenticated router on the `traefik` entrypoint, published on `127.0.0.1:8091` only. (Port `8080` is unavailable — the `vpn` container publishes qbittorrent's WebUI there on `0.0.0.0`.) Reach it with `ssh -L 8091:localhost:8091 <host>`, then open `http://localhost:8091/dashboard/`.

## Public hostnames

In the Cloudflare tunnel dashboard, each public hostname's **origin** is whatever address **the `cloudflared` process** can reach.

Because **cloudflared runs in Docker** in this stack (same Compose file as Traefik, both on `proxynetwork`), **`http://127.0.0.1:80` is wrong** — inside that container, `127.0.0.1` is the tunnel container itself, not the host and not Traefik.

**Tunnel → Traefik (for Docker-routed public backends):** set the origin to the backend's dedicated Docker-private Traefik entrypoint. Resonarr and AskNavidrome use **`http://traefik:8081`**; Cloudflare terminates public TLS, and this entrypoint accepts its internal HTTP request without reapplying the `web` entrypoint's HTTP-to-HTTPS redirect. It is not published on the host. Do not use `http://traefik:80`: that listener redirects to HTTPS and creates a loop because the tunnel repeats its HTTP origin request. The backend declares a matching non-TLS router for this entrypoint alongside its normal `websecure` router.

If you ever run **cloudflared on the host** instead, then `http://127.0.0.1:80` can reach Traefik via the published host port `80`.

AskNavidrome needs the hostname `alexa.lexcode.dev` with origin `http://traefik:8081` (not yet created; see [asknavidrome/README.md](../asknavidrome/README.md)).

### Dashboard-managed routes (not in this repo)

Some tunnel hostnames are defined only in the Cloudflare Zero Trust dashboard; `cloudflared` runs with a token and no config mount, so nothing in version control declares them. Record each one here so the ingress map is complete.

| Hostname | Tunnel origin | Notes |
|---|---|---|
| `music.lexcode.dev` | `http://192.168.0.149:5274` (Octo on Unraid, direct) | Bypasses Traefik. Publicly reachable through Cloudflare, so any access policy or WAF rule is managed in Cloudflare, not here. On the LAN the same name resolves through the `*.lexcode.dev` wildcard to Traefik's `kima` router in `external.yml`, which points at Kima (`:3030`), not Octo. |

Because these routes skip Traefik, none of its middlewares or path rules apply. When adding or changing a dashboard-managed hostname, update this table, and check that Cloudflare itself restricts anything sensitive (Octo's `/admin` and `/api/admin`).

## Tailscale Funnel (optional)

[**Tailscale Funnel**](https://tailscale.com/kb/1223/funnel) publishes a single service to the public internet through Tailscale's edge. No router port forward, no home IP exposed, no Cloudflare in the traffic path — which is what you want for streaming (Jellyfin, Plex, Navidrome, etc.) because the Cloudflare free/Pro/Business terms forbid proxying video through their CDN.

In this stack it runs alongside `cloudflared` and forwards incoming Funnel traffic to Traefik on `proxynetwork`, so Traefik keeps handling all host-based routing the same way it does for the Cloudflare Tunnel.

### Prerequisites

- A [Tailscale](https://tailscale.com) account (free personal tier works)
- In the admin console → **DNS** tab → **MagicDNS** and **HTTPS Certificates** enabled
- In **Access Controls**, Funnel permitted in the ACL, for example:

  ```json
  {
    "nodeAttrs": [
      { "target": ["*"], "attr": ["funnel"] }
    ]
  }
  ```

### Setup

1. **Create an auth key** at [login.tailscale.com/admin/settings/keys](https://login.tailscale.com/admin/settings/keys) (Reusable = yes, Ephemeral = no, optional tag `tag:funnel`). Copy the `tskey-auth-…` value.

2. **Environment file** — add these to `proxy/.env`:

   ```bash
   TS_AUTHKEY=tskey-auth-xxxxxxxxxxxxxxxxxx
   TS_HOSTNAME=jellyfin
   ```

   `TS_HOSTNAME` becomes the MagicDNS name `https://<TS_HOSTNAME>.<tailnet>.ts.net`.

3. **Serve config** — `config/tailscale-funnel/serve.json` in this folder is the Funnel config. The template forwards `:443` to `http://traefik:8082` and `${TS_CERT_DOMAIN}` is substituted automatically with the container's tailnet FQDN at runtime. Traefik has a dedicated `tailscale` entrypoint (port `8082`, not published to the host — only reachable over `proxynetwork`) for this traffic, separate from `web`/`websecure`: Tailscale already terminates TLS at its own edge and forwards decrypted HTTP, so this traffic must skip both the `web` entrypoint's HTTP→HTTPS redirect and Traefik's own ACME resolver (a `.ts.net` hostname has no public DNS Let's Encrypt could validate against anyway). Leave the serve config as-is to go through Traefik, or edit the `Proxy` URL to hit a service directly.

4. **Bring it up**

   ```bash
   cd proxy
   docker compose --profile tailscale up -d
   docker logs -f tailscale-funnel
   ```

   This starts or updates the complete proxy stack with Funnel enabled. You'll
   see a line like `Available on the internet: https://jellyfin.tail-xxxx.ts.net/`.
   That is your public URL.

   The repository's `proxy.service` uses the default Compose startup and does
   not enable Funnel. Enabling Funnel at boot requires a separately reviewed
   systemd customization.

5. **Add the Funnel hostname as a router** — since the Funnel target (Jellyfin, in this repo's case) is an external-routed backend, add its Funnel hostname as another router pointing at the same service in [`config/traefik/dynamic/external.yml`](./config/traefik/dynamic/external.yml) (see the `jellyfin-tailscale` router for the working example — same `service:` block as the Cloudflare-facing router, just a different `Host()` rule and no forced SSL needed since Tailscale terminates TLS at its own edge).

6. **Custom domain (optional)** — if you want `jellyfin.yourdomain.com` instead of the `.ts.net` URL, add a CNAME in Cloudflare DNS (**grey cloud / DNS-only**) pointing to `<TS_HOSTNAME>.<tailnet>.ts.net`, then register that custom domain in the Tailscale admin → DNS tab. See [Tailscale Serve custom domains](https://tailscale.com/kb/1312/serve#custom-domains).

### Client setup (what to tell the people you share with)

1. Install the **Jellyfin app** on their phone or TV (Play Store / App Store / Android TV / Google TV / Fire TV / Apple TV).
2. On first launch → *Connect to Server* → paste the Funnel URL (or custom domain).
3. Log in. Casting from phone → Chromecast/Google TV/Apple TV works because the URL is publicly reachable HTTPS — the TV doesn't need Tailscale installed.

### Why kernel networking (`TS_USERSPACE=false`)

Userspace mode works without `/dev/net/tun` and `NET_ADMIN` but trades throughput. Funnel already proxies through Tailscale's edge, so the kernel-networking container on a Raspberry Pi 5 / Linux host keeps streaming smooth. If you are on a platform where `/dev/net/tun` is awkward (Docker Desktop Mac/Windows, rootless Docker without TUN), flip to `TS_USERSPACE=true` in `compose.yml` and drop the `devices`/`cap_add` keys.

### State, auth, and resets

- State persists under `data/tailscale-funnel/`. After the first successful login you can remove or rotate `TS_AUTHKEY` in `.env` and the container will keep running (`TS_AUTH_ONCE=true`).
- To fully re-register (for example after deleting the device from the tailnet), stop the container, delete `data/tailscale-funnel/`, put a fresh auth key in `.env`, and bring it back up.

### Notes and limits

- Funnel is **HTTPS only** on ports `443`, `8443`, or `10000`. The serve config here uses `443`.
- Tailscale applies **fair-use** bandwidth policies on Funnel. 1 movie/day scale is comfortable; if you ever stream more and hit throttling, fall back to a grey-cloud DNS A record + DDNS container updating the A record (router must support port forwarding 80/443, and you must not be behind CGNAT).
- Tailscale Funnel is **independent of `cloudflared`** — you can enable or disable either path without touching the other.

## Migrating from Nginx Proxy Manager

This stack replaced NPM in place. If you're bringing an existing NPM-fronted homelab across:

1. Recreate each of NPM's proxy hosts as either a Docker-label route (if the backend is a container in this repo) or an entry in `config/traefik/dynamic/external.yml` (if it isn't) — see [Routing model](#routing-model).
2. Update the Cloudflare Tunnel's public hostname origins in the Zero Trust dashboard from `http://nginx-proxy-manager:80` to `http://traefik:80` (one edit covers every hostname, since Traefik does the per-hostname routing itself).
3. Update `config/tailscale-funnel/serve.json`'s `Proxy` value the same way, if you run Tailscale Funnel.
4. Stop `nginx-proxy-manager` before starting `traefik` — both bind `80`/`443` and can't run together. Expect a brief gap while Traefik's DNS-01 challenge issues the wildcard certificate (NPM's certs aren't migrated; Traefik starts from a fresh ACME account).
5. NPM's `block_exploits` (its built-in "block common exploits" nginx snippet) has no Traefik equivalent here and was not replicated — see [ADR-0001](../docs/adr/0001-replace-npm-with-traefik.md) for why.
6. NPM's data directory (`data/nginx-proxy-manager/`) is left on disk, untouched, as a rollback path — delete it manually once you're confident you don't need it.

## Homepage widget

The [Homepage](../homepage/) dashboard includes a `cloudflared` widget for this tunnel. In addition to `CLOUDFLARED_TOKEN` (the tunnel token used here), the widget requires a separate **API token** with `Account → Cloudflare Tunnel: Read` permission. See [homepage/README.md](../homepage/README.md#cloudflare-tunnel-widget) for details.

## Notes

- **cloudflared** uses outbound connections only; no inbound router port forward is required.
- **Traefik** publishes `80` and `443` on the host for local and tunnel-terminated HTTP(S), and `8091` on `127.0.0.1` only for the unauthenticated break-glass dashboard route (`8080` is taken by qbittorrent's WebUI). The normal dashboard route is `traefik.lexcode.dev` over `443`, behind basicauth.
- **DNS / AdGuard Home** (LAN resolver / ad blocking) is a separate stack: [`dns/`](../dns/README.md). The **bridge** setup publishes the web UI on **`ADGUARD_HTTP_PORT`** (default **3005**) so it does not fight Traefik for **80**/**443** on the same host.
- `restart: unless-stopped` ensures the tunnel reconnects after a reboot.
- To restrict access by country, use Cloudflare WAF Custom Rules (Security → WAF → Custom Rules). Optional for public services; not required for basic tunnel operation.

## Layout

- `compose.yml` — `cloudflared`, `traefik`, `traefik-manager`, optional `tailscale-funnel`
- `config/traefik/dynamic/external.yml` — static routes for external-routed backends (committed, no secrets)
- `config/traefik/dynamic/ui-managed.yml` — routes created in Traefik Manager (generated, git-ignored)
- `config/tailscale-funnel/serve.json` — Tailscale Funnel serve config template (committed)
- `data/traefik/letsencrypt/` — Traefik's ACME account and certificates (not committed)
- `data/traefik-manager/` — Traefik Manager settings and backups (not committed)
- `data/tailscale-funnel/` — Tailscale state dir (not committed)
- `data/nginx-proxy-manager/` — former NPM data and Let's Encrypt certs, left in place as rollback insurance (not committed)
- `.env.example` — template (no secrets)
