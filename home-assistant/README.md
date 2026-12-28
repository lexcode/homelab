# Home Assistant

[Home Assistant](https://www.home-assistant.io/) home automation, routed **LAN-only** at
`https://home.lexcode.dev` by the [`proxy/`](../proxy/README.md) stack. There is no
Cloudflare Tunnel hostname; do not add one.

This is the upstream **Container** install: add-ons (apps) are not available.

## Networking trade-off

Upstream's example uses `network_mode: host` and `privileged: true`. This stack uses its own
bridge network (`homeassistantnetwork`) and neither, so:

- **mDNS/SSDP auto-discovery does not work.** Add devices by IP address where the integration
  allows it. Integrations that depend on discovery or multicast (for example HomeKit,
  Matter, some casting devices) will not work.
- **Bluetooth and USB radios (Zigbee, Z-Wave) are not passed through.** They need `devices:`
  mappings, or a `/run/dbus` mount for Bluetooth.

If you need discovery, switching to host networking also changes how Traefik reaches the
container and the trusted proxy address.

## Prerequisites

- Docker Engine 23.0.0 or later and Docker Compose v2 (Docker Desktop is not supported
  upstream)
- LAN DNS resolving `*.lexcode.dev` to the Traefik host
- The [`proxy/`](../proxy/README.md) stack started **after** this one, so Traefik can join
  `homeassistantnetwork`
- Host port `8123` free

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

3. **Start this stack before (re)creating the proxy**, which needs `homeassistantnetwork`:

   ```bash
   docker compose up -d
   cd ../proxy && docker compose up -d
   ```

4. **Onboard on the direct port**, `http://<host-lan-ip>:8123`, and create the owner account.

5. **Trust the proxy.** In **Settings > System > Network > HTTP server**, turn on **Trust
   X-Forwarded-For** and add `172.39.11.0/24` (your `HOME_ASSISTANT_SUBNET`) to **Trusted
   proxies**. Home Assistant restarts; sign in and confirm within 5 minutes or it reverts.
   This is a UI setting since 2026.8 — do not add an `http:` block to `configuration.yaml`.

6. Open `https://home.lexcode.dev`.

## Ports and data

| Item         | Value                                             |
| ------------ | ------------------------------------------------- |
| Host port    | `8123` (`HOME_ASSISTANT_PORT`), plain HTTP on LAN |
| Route        | `https://home.lexcode.dev`                        |
| Config + DB  | `./data/config` → `/config` (not committed)       |
| Bridge       | `172.39.11.0/24` (`HOME_ASSISTANT_SUBNET`)        |

## Backup and updates

`data/config` holds the accounts, tokens, `secrets.yaml` and the history database. Stop the
container before copying it:

```bash
docker compose stop
sudo tar -czf home-assistant-$(date +%F).tar.gz data/config
docker compose start
```

To restore, stop the container, move the current data aside and unpack the archive:

```bash
docker compose stop
sudo mv data/config data/config.old
sudo tar -xzf home-assistant-YYYY-MM-DD.tar.gz
docker compose start
```

The image floats on `stable`. Back up first, then `docker compose pull && docker compose up -d`.

## Boot with systemd (optional)

```bash
sudo cp ../systemd/home-assistant.service ../systemd/proxy.service /etc/systemd/system/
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
| `400 Bad Request` at `home.lexcode.dev`, direct port works | The proxy is not trusted. Do step 5; the log names the rejected address. |
| Traefik returns `502` / `404` | The container is not running, or `proxy/` has not joined `homeassistantnetwork`. |
| `<jemalloc>: Unsupported system page size` | Set `DISABLE_JEMALLOC=true` in `.env`, then `docker compose up -d`. |
| Devices are not discovered | Expected on a bridge network; see [Networking trade-off](#networking-trade-off). |

## Homepage

The Automation group has a link and container status card (`HOMEPAGE_VAR_HOME_ASSISTANT_URL`
in `homepage/.env`). The
[Home Assistant widget](https://gethomepage.dev/widgets/services/homeassistant/) is not
configured: it needs a long-lived access token created after onboarding.
