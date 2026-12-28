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

## First deployment

1. **Environment and data directory**

   ```bash
   cp .env.example .env
   mkdir -p data/config
   ```

2. **Check the page size** with `getconf PAGESIZE`. The Raspberry Pi 5 kernel may use 16K
   pages, which can break Home Assistant's memory allocator
   (`<jemalloc>: Unsupported system page size`). If the result is not `4096`, add
   `DISABLE_JEMALLOC: "true"` under `environment:` in `compose.yml`.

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

The image floats on `stable`. Back up first, then `docker compose pull && docker compose up -d`.

## Homepage

The Automation group has a link and container status card (`HOMEPAGE_VAR_HOME_ASSISTANT_URL`
in `homepage/.env`). The
[Home Assistant widget](https://gethomepage.dev/widgets/services/homeassistant/) is not
configured: it needs a long-lived access token created after onboarding.
