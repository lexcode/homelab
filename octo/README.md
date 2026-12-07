# Octo

[Octo](https://github.com/winters27/octo) is a Subsonic-compatible proxy that
sits in front of Navidrome. It streams songs that are not in the library and
downloads the ones you heart.

**This stack runs on the Unraid host, not on this repository's Docker host.**

```
music app ──> Traefik (Pi, https://octo.lexcode.dev) ──> Octo (Unraid :5274) ──> Navidrome (Unraid, existing)
                                                            │
                                                            └──> Lidarr (Pi, 192.168.0.24:8686)
```

On the LAN, use `https://octo.lexcode.dev`. The proxy stack routes it to
`http://192.168.0.149:5274` as an external-routed backend (see
`proxy/config/traefik/dynamic/external.yml`). The direct address still works.

Navidrome is **not** replaced and must keep running. Point music apps at Octo;
to go back, point them at Navidrome again and stop Octo. Files Octo has already
added stay in the library.

## Check before deploying

1. **Navidrome** (verified 2026-12-07): container `navidrome`, port 4533,
   `/mnt/user/Media/Music` mounted at `/music`.
2. **Lidarr root folders** (verified 2026-12-07): `/data/music-unraid` is the
   same Unraid share; `/data/music` is on the Synology, which Navidrome does not
   mount. Many existing Lidarr artists are still under `/data/music`. Expect
   downloads for those artists to land on the Synology and not appear in
   Navidrome, unless the artist is moved to the Unraid root in Lidarr (which
   moves or re-points existing files, so back up first).
3. **Back up the music library**, or at least confirm a current backup exists.
   Octo mounts it read-write.

## Deploy (on Unraid)

Deployed 2026-12-07 as the **Compose Manager Plus** project `octo`, with its
files in `/mnt/user/appdata/octo-compose` (an *indirect folder* stack,
autostart on). It is not git-linked: after changing files here, copy them to
that folder and use *Compose Up* in the plugin.

To set it up again:

```bash
mkdir -p /mnt/user/appdata/octo-compose /mnt/user/appdata/octo
# copy compose.yml and .env.example into octo-compose, then:
cd /mnt/user/appdata/octo-compose
cp .env.example .env && chmod 600 .env   # fill in LIDARR_API_KEY
```

Then in Compose Manager Plus add a stack named `octo` with that folder as its
indirect path, and choose *Compose Up*.

Then:

1. Open `https://octo.lexcode.dev/admin` and sign in.
2. On the Lidarr page, choose the root folder, quality profile and metadata
   profile.
3. Add `https://octo.lexcode.dev` as the server in a Subsonic app, using your
   Navidrome login.
4. Heart one song and check where the files land, who owns them, and that
   Navidrome shows them once.

## Behaviour to expect

- Lidarr works per album: hearting one song fetches the whole album, and only
  if Prowlarr's indexers have a release.
- Library actions (which remove or replace files) are disabled.
- The dashboard can override settings from `compose.yml`.
- Plex/Plexamp cannot connect (Subsonic only).

## Why the existing slskd is not used

Per upstream's docs, slskd's download folder must be the folder Octo uses as its
library. The media stack's slskd downloads to `Downloads/soulseek`, which
Lidarr, Beets and Kima also use. Repointing it would affect all of them, and a
second slskd would need its own Soulseek account. Soulseek is therefore off.

## Enabling octo-sonic (off by default)

`octo-sonic` adds the "sounds alike" radio source and song transition profiles.
It reads each library song once, one at a time, then only new or changed ones.
Limits are 1 CPU core and 2 GB RAM; upstream publishes no typical usage or
first-pass duration. It uses bliss-rs and FFmpeg (no AI model). It works on
the Unraid CPU, which has no AVX.

Enabled on Unraid 2026-12-07. Its first pass started over about 1,260 audio
files, using up to about 0.6 of a core and 210 MB.

`octo-sonic` keeps no state. Octo sends it one song at a time and keeps the
results in `/mnt/user/appdata/octo`. Octo starts its first pass 2 minutes after
it starts, so `octo-sonic` is silent and idle until then. Progress and a pause
switch are on the dashboard.

Enable, in the compose folder on Unraid:

```bash
# in .env: RADIO_SOUNDS_ALIKE=true
printf sonic > /boot/config/plugins/compose.manager/projects/octo/default_profile
docker compose --profile sonic up -d
docker stats octo-sonic   # watch the first pass
```

The `default_profile` file is Compose Manager Plus's *Default profile* stack
setting: it makes *Compose Up* and autostart include `octo-sonic`. Without it,
a *Compose Up* from the plugin would leave `octo-sonic` out.

Disable:

```bash
# in .env: RADIO_SOUNDS_ALIKE=false
rm /boot/config/plugins/compose.manager/projects/octo/default_profile
docker compose --profile sonic stop octo-sonic
docker compose up -d
```

## Data and security

- `/mnt/user/appdata/octo` holds settings, the recovery code and caches. Back it
  up and keep it private.
- LAN only: `octo.lexcode.dev` resolves through the LAN wildcard and has no
  Cloudflare Tunnel hostname. Traefik adds HTTPS; the hop from the Pi to Unraid
  is plain HTTP on the LAN, as is the direct `:5274` address. Do not add a tunnel
  hostname or otherwise expose `/admin` or `/api/admin` publicly.
- `octo` and `yt-dlp-shim` have no user setting upstream; check ownership of new
  files on the share.

## Updating

Change `OCTO_IMAGE_TAG` after reading the release notes, then
`docker compose pull && docker compose up -d`.
