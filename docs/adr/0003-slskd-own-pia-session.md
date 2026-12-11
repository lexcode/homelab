# slskd gets its own PIA session and a forwarded port

Supersedes the "firewalled by design" part of [ADR 0002](0002-soulseek-via-slskd-behind-vpn.md). slskd still runs behind PIA and never from the house IP. It now runs in a second WireGuard session, `vpn-slskd`, instead of sharing `vpn` with qBittorrent.

PIA forwards one port per session, not one per account. ADR 0002 recorded "a second VPN session with its own forwarded port" as the only route to a reachable and still-private client, pending a test of whether one account can hold two forwards at once. That test was run on 2026-12-11: `vpn` kept its forward (qBittorrent) while `vpn-slskd` got a second one, on the same account and `PIA_LOC` list.

`vpn-slskd`'s `PORT_SCRIPT` hook, `media/scripts/slskd-port-sync.sh`, writes the forwarded port into a marked block of `data/slskd/slskd.yml` (`soulseek.listen_port`). slskd's YAML overrides its environment variables and is reloaded at run time, so the hook needs no API key and no restart. `SLSKD_SLSK_LISTEN_PORT=50300` stays in compose only as a fallback.

With a reachable port, sharing is worth turning on. The music library (`MUSIC_LIBRARY_DIR`) is mounted read-only at `/share`, the path Octo's Sharing page writes into `slskd.yml`.

## Considered Options

- **Stay firewalled** (ADR 0002). This was the status quo. Octo flagged it: peers with closed ports cannot reach slskd at all, and some downloads fail.
- **Publish the port and forward it on the router.** Rejected, as in ADR 0002. slskd's traffic leaves from PIA's address, so a router forward would not reach it unless slskd left the VPN and exposed the house IP.
- **Move PIA's one forward from qBittorrent to slskd.** Rejected: torrents would lose inbound peers.
- **Set the port through slskd's API.** Not adopted: it needs an API key stored in another container. The YAML route needs nothing extra.

## Consequences

- There is one more always-on WireGuard container. It is small, but it is a second PIA session counting against the account's connection limit.
- `PORT_FATAL=0` on `vpn-slskd`, unlike `vpn`: a refused forward leaves slskd running firewalled instead of restart-looping. A dead tunnel still fails the health check and deunhealth restarts it.
- slskd's address on `servarrnetwork` is now `VPN_SLSKD_IP` (`172.39.0.14`), not `VPN_IP`. Its Traefik label and the published UI port `5030` moved to `vpn-slskd`.
- Recreating `vpn-slskd` orphans slskd, the same way `vpn` orphans qBittorrent: `docker compose up -d --force-recreate vpn-slskd slskd`.
- slskd scans the share over CIFS during startup and opens no ports, web UI included, until the scan finishes: about 4.5 minutes for the current library (43 GB, ~2,500 files). The share cache is kept on disk to spare the Pi's memory.
