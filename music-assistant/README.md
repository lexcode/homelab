# Music Assistant

[Music Assistant](https://www.music-assistant.io/) plays the music library on speakers and
TVs, routed **LAN-only** at `https://music-assistant.lexcode.dev` by the
[`proxy/`](../proxy/README.md) stack. Do not add a Cloudflare Tunnel hostname.
(`music.lexcode.dev` is already taken: see
[`proxy/`](../proxy/README.md).)

## What plays together

| Players | In sync? |
| --- | --- |
| AirPlay, Google Cast, Sonos, Snapcast, Sendspin | Only within the combinations in upstream's [group docs](https://www.music-assistant.io/faq/groups/) |
| DLNA TVs, mixed ecosystems | No. A Universal Group plays them together, unsynced |
| Alexa / Echo | Not set up here; no synchronized multi-room |

[Alexa support](https://www.music-assistant.io/player-support/alexa/) is experimental: it
needs a custom Alexa skill, your Amazon login and OTP secret stored in Music Assistant, and
public HTTPS access. This stack deliberately does none of that.

## Requirements

- 64-bit host (Raspberry Pi 4 or newer), 2 GB RAM minimum, 4 GB+ recommended alongside
  other stacks
- Players on the same LAN segment as the host: discovery does not cross VLANs
- Host ports `8095` (UI), `8097` (audio streams) and `39831` (AirPlay remote) free. If the
  host runs a firewall, upstream does not support restricting this container's ports: it
  also uses random ports towards players. Containers must be able to reach port `8095`,
  or Traefik returns `502`
- LAN DNS resolving `*.lexcode.dev` to Traefik, and the `proxy/` stack running with its
  `host.docker.internal` entry

Host networking means the UI is also reachable over plain HTTP at `http://<host-ip>:8095`.
The container is not privileged and mounts no music: the library comes over Subsonic.

## First deployment

1. From `music-assistant/`:

   ```bash
   cp .env.example .env
   mkdir -p data
   docker compose up -d
   ```

2. Open `http://<host-ip>:8095` and create the admin account. Use a strong password and
   keep it: it cannot be recovered.
3. Check the `Started streamserver on ...` line in `docker compose logs music-assistant` shows
   the host's LAN address. This host has many Docker networks, so if players appear but
   stay silent, set **Settings > System > Network > Audio streaming > Published IP
   address** to the LAN IP (turn on **Show advanced settings**).
4. **Settings > Music providers > add Open Subsonic**, with your Navidrome username and
   password:
   - Base URL `http://192.168.0.149`, port `5274` (Octo, so songs outside the library
     work). Upstream tests Navidrome and Gonic, not Octo.
   - If Octo misbehaves, use port `4533` (Navidrome directly).
   - Upstream warns that m4a, opus and VBR files may not play over Subsonic. Test one
     library song and one song outside the library on a real speaker.
5. In Home Assistant: **Settings > Devices & services > Add integration > Music
   Assistant** (it may be discovered automatically). Enter the host's LAN IP and port
   `8095`, then sign in with the admin account.
6. Set `HOMEPAGE_VAR_MUSIC_ASSISTANT_URL=https://music-assistant.lexcode.dev` in
   `homepage/.env`, then `docker compose up -d` in `homepage/`.
7. Check the players appear, group two that can sync (see the table above) and play a song
   on both.

## Backup, updates, boot

`data/` holds settings, provider credentials and the library database. Stop the container
before copying it. The archive contains secrets, so write it outside the repository:

```bash
docker compose stop
sudo tar -czf ~/music-assistant-$(date +%F).tar.gz data
docker compose start
```

To restore, stop the container, move the current data aside and unpack the archive:

```bash
docker compose stop
sudo mv data data.old
sudo tar -xzf ~/music-assistant-YYYY-MM-DD.tar.gz
docker compose start
```

The image floats on `latest`. Back up first, then `docker compose pull && docker compose up -d`.
To pin or roll back, set `MUSIC_ASSISTANT_IMAGE_TAG` in `.env` to a release.

To start at boot (the unit assumes the repository is at `/home/lexcode/git/homelab`):

```bash
sudo cp ../systemd/music-assistant.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now music-assistant.service
```
