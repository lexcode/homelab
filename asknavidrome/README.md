# AskNavidrome

[AskNavidrome](https://github.com/rosskouk/asknavidrome) is a self-hosted Alexa skill that
plays the music library on Echo devices, using [Octo](../octo/README.md) as its Subsonic
server. You start music by voice ("Alexa, ask navisonic to play rock music"). The Echo then
streams over Wi-Fi.

It does **not** replace the default music service: a plain "Alexa, play X" is unaffected, and
Echos do not appear as speakers in music apps.

**Status: not yet deployed or tested.** Upstream does not test against Octo.

## What is public

`https://alexa.lexcode.dev` is reachable from the internet, because Amazon calls it.

- The skill rejects requests without a valid Amazon signature and timestamp, and
  `NAVI_SKILL_ID` limits it to your skill. Keep the skill **in development, never
  published**: anyone using a published skill can stream your library.
- Traefik forwards only `/`.
- Stream URLs carry the user name and a salted password hash, so use a dedicated
  **non-admin** Navidrome user with a password used nowhere else.
- Do not put a Cloudflare Access login on this hostname: Amazon cannot sign in.

## Music server address

`NAVI_URL` is used by this container **and** handed to the Echo to stream from. The default,
`https://octo.lexcode.dev`, is LAN only, so both must resolve it and reach it on the LAN.
Upstream says the server must be public; whether a LAN-only name works with your Echo is the first thing to test.

Do not use `music.lexcode.dev` without reading
[proxy/README.md](../proxy/README.md#dashboard-managed-routes-not-in-this-repo): the tunnel
sends it to Octo, but on the LAN it reaches Kima.

## First deployment

First update the checkout on the Docker host (`git pull` on `main`).

1. Create the `alexa` user in Navidrome (not an admin), with a password used nowhere else.
2. In the [Alexa developer console](https://developer.amazon.com/alexa/console/ask), signed
   in with the same Amazon account as the Echos:
   - **Create Skill**: custom model, provision your own hosting, start from scratch. Set the
     locale to your Echo's language. Upstream's voice samples are English only: for another
     language, translate them.
   - **JSON Editor**: paste upstream's
     [`alexa.json`](https://github.com/rosskouk/asknavidrome/blob/main/alexa.json). Change
     `invocationName` if you do not want "navisonic". Add your playlist names to the
     `playlist_names` slot type if you want to play playlists. Save.
   - **Interfaces**: enable **Audio Player**.
   - Copy the **Skill ID**.
3. Recreate the proxy, which creates `asknavidromenetwork`. This briefly interrupts every
   routed service:

   ```bash
   cd ../proxy && docker compose up -d
   ```

4. Start this stack, from `asknavidrome/`:

   ```bash
   cp .env.example .env && chmod 600 .env
   # set NAVI_SKILL_ID, NAVI_USER, NAVI_PASS (write any $ as $$)
   docker compose up -d
   docker compose logs asknavidrome
   ```

   The app does **not** exit if it cannot reach the music server: with a wrong URL or
   password it still reports ready and healthy. Check the log shows
   `Successfully connected to Navidrome` (needs `NAVI_DEBUG` 1 or higher).
5. In the Cloudflare Zero Trust dashboard, add the tunnel public hostname
   `alexa.lexcode.dev` with origin `http://traefik:8081`. If Cloudflare's firewall or bot
   rules block Amazon, add a skip rule for this hostname.
6. In the Alexa console, **Endpoint**: HTTPS, `https://alexa.lexcode.dev`, certificate type
   "sub-domain of a domain that has a wildcard certificate". Save and **Build**. Enable
   testing in **Development**.
7. Set `HOMEPAGE_VAR_ASKNAVIDROME_URL` in `homepage/.env`, then `docker compose up -d` in
   `homepage/`.

## Check

1. "Alexa, ask navisonic to play music by *an artist in your library*".
2. Ask for an artist that is **not** in the library (served by Octo).
3. If Alexa answers but nothing plays, the Echo cannot use the stream: check `NAVI_URL`
   resolves for it, and that the file format is one
   [Alexa supports](https://developer.amazon.com/en-US/docs/alexa/custom-skills/audioplayer-interface-reference.html#audio-stream-requirements).
   The skill does not ask for transcoding, so FLAC files will likely not play. Untested
   fix: after the first request, set MP3 transcoding for the `AskNavidrome` player in
   Navidrome.

## Operations

There is no persistent data: the queue is held in memory and lost on restart. Keep a copy of
`.env` somewhere private. The image floats on `latest`: update with
`docker compose pull && docker compose up -d`. To pin or roll back, set
`ASKNAVIDROME_IMAGE_TAG` in `.env` to a release such as `v0.10`.

To start at boot (the unit assumes the repository is at `/home/lexcode/git/homelab`):

```bash
sudo cp ../systemd/asknavidrome.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now asknavidrome.service
```

To remove public access, delete the tunnel hostname, then `docker compose down`.
