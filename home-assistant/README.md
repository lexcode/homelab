# Home Assistant

[Home Assistant](https://www.home-assistant.io/) home automation, routed **LAN-only** at
`https://home.lexcode.dev` by the [`proxy/`](../proxy/README.md) stack. There is no
Cloudflare Tunnel hostname; do not add one.

This is the upstream **Container** install: add-ons (apps) are not available.

## Host networking

The container uses `network_mode: host`, as upstream does, because mDNS/SSDP device discovery
does not cross a Docker bridge. It is **not** `privileged`.

- It shares the host's network, so it can reach services bound to the host's loopback, and it
  listens on port `8123` on every host interface.
- Traefik reaches it through `host.docker.internal` (`extra_hosts` in `proxy/compose.yml`).
- **Bluetooth and USB radios (Zigbee, Z-Wave) are not passed through.** They need `devices:`
  mappings, or a `/run/dbus` mount for Bluetooth.
- **Matter** also needs a separate Matter Server container, which this stack does not include.

## Prerequisites

- Docker Engine 23.0.0 or later and Docker Compose v2 (Docker Desktop is not supported
  upstream)
- LAN DNS resolving `*.lexcode.dev` to the Traefik host
- The [`proxy/`](../proxy/README.md) stack (re)created with its `host.docker.internal` entry
- Host port `8123` free
- If the host runs a firewall, containers allowed to reach port `8123`

## First deployment

1. **Environment and data directory**

   ```bash
   cp .env.example .env
   mkdir -p data/config
   ```

2. **Check the page size** with `getconf PAGESIZE`. The Raspberry Pi 5 kernel may use 16K
   pages, which can break Home Assistant's memory allocator
   (`<jemalloc>: Unsupported system page size`). If the result is not `4096`, set
   `DISABLE_JEMALLOC=true` in `.env`.

3. **Start this stack and recreate the proxy:**

   ```bash
   docker compose up -d
   cd ../proxy && docker compose up -d
   ```

4. **Onboard on the direct port**, `http://<host-lan-ip>:8123`, and create the owner account.

5. **Trust the proxy.** In **Settings > System > Network > HTTP server**, turn on **Trust
   X-Forwarded-For** and add `172.39.0.0/16` (this repo's pinned subnets) to **Trusted
   proxies**. Home Assistant restarts; sign in and confirm within 5 minutes or it reverts.
   This is a UI setting since 2026.8 — do not add an `http:` block to `configuration.yaml`.
   Any container in a trusted range can forge a client IP. If the log rejects an address
   outside this range, add that address's subnet.

6. **Add the Homepage link.** Set
   `HOMEPAGE_VAR_HOME_ASSISTANT_URL=https://home.lexcode.dev` in `homepage/.env`, then:

   ```bash
   cd ../homepage && docker compose up -d
   ```

7. Open `https://home.lexcode.dev`.

## Ports and data

| Item         | Value                                       |
| ------------ | ------------------------------------------- |
| Host port    | `8123`, plain HTTP on the LAN               |
| Route        | `https://home.lexcode.dev`                  |
| Config + DB  | `./data/config` → `/config` (not committed) |

## Backup and updates

`data/config` holds the accounts, tokens, `secrets.yaml` and the history database. Stop the
container before copying it. The archive contains secrets, so write it outside the
repository:

```bash
docker compose stop
sudo tar -czf ~/home-assistant-$(date +%F).tar.gz data/config
docker compose start
```

To restore, stop the container, move the current data aside and unpack the archive:

```bash
docker compose stop
sudo mv data/config data/config.old
sudo tar -xzf ~/home-assistant-YYYY-MM-DD.tar.gz
docker compose start
```

The image floats on `stable`. Back up first, then `docker compose pull && docker compose up -d`.

## Boot with systemd (optional)

```bash
sudo cp ../systemd/home-assistant.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now home-assistant.service
```

The unit assumes the repository is at `/home/lexcode/git/homelab`; see
[`systemd/README.md`](../systemd/README.md).

## Operations

```bash
# Read-only container status, from the repository root
bash scripts/status.sh home-assistant

# Logs, from home-assistant/
docker compose logs -f homeassistant
```

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `400 Bad Request` at `home.lexcode.dev`, direct port works | The proxy is not trusted. Do step 5; if it persists, add the subnet of the address the log names. |
| Traefik returns `502` / `404` | The container is not running, `proxy/` was not recreated, or a firewall blocks containers from port `8123`. |
| `<jemalloc>: Unsupported system page size` | Set `DISABLE_JEMALLOC=true` in `.env`, then `docker compose up -d`. |
| Devices are not discovered | Check the device is on the same LAN segment as the host; discovery does not cross VLANs. |

## Homepage

The Automation group has a link and container status card (`HOMEPAGE_VAR_HOME_ASSISTANT_URL`
in `homepage/.env`). The
[Home Assistant widget](https://gethomepage.dev/widgets/services/homeassistant/) is not
configured: it needs a long-lived access token created after onboarding.
