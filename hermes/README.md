# Hermes Agent

[Hermes Agent](https://github.com/NousResearch/hermes-agent) (Nous Research) runs
in a Docker sandbox on the **desktop PC**. It uses the local Qwen4 model from
[omarchy-llm-manager](https://github.com/lexcode/omarchy-llm-manager) and can
only touch its own folders under `hermes/data/`.

**This stack runs on the PC, not the Raspberry Pi.** The model server listens
on the PC's `127.0.0.1:8888` only, so Hermes has to run on that machine to
reach it without exposing the model on the LAN.

## How it is sandboxed

```text
PC host
├── llama-server 127.0.0.1:8888       (omarchy-llm-manager, unchanged)
│        ▲ TCP, host loopback
├── llama-relay   host network, socat → Unix socket in a Docker volume
│        ▲ Unix socket (volume llama-socket)
└── hermes-network (own bridge)
    └── netns of llama-proxy: 127.0.0.1:8888 → Unix socket
        └── hermes  (joins that netns; runs the agent and its terminal)
```

| What the agent can reach | Why |
| --- | --- |
| `hermes/data/hermes` → `/opt/data` | Its home: `config.yaml`, `.env`, sessions, memory, skills |
| `hermes/data/workspace` → `/workspace` | Where it builds things. You see the results on the PC here. |
| `http://127.0.0.1:8888` inside the container | The local model, through the relay only |
| The internet | git clone, package installs, web tools |

What it **cannot** reach:

- The rest of your home folder or any other host path (no other mounts)
- The Docker socket. The image ships `docker-cli`, but there is no socket to use.
- Services bound to the PC's `127.0.0.1`: it is not on the host network.
  Services the PC publishes on its LAN IP or on Docker ports are a different
  matter (see below).
- Other stacks' Docker networks

Other limits: `no-new-privileges`, a 4 GB memory cap, 4 CPUs and 2048 processes
(see `.env.example`). The two socat containers drop all capabilities and have
read-only root filesystems.

### Not covered: the LAN

Like any bridge-networked container, Hermes can open connections to other
machines on your LAN: the Pi's services, the Unraid host, and the UniFi
console. Some of those are Docker-socket UIs published on LAN ports, such as
Dockge (`management/`, port 5002) and Dozzle (`monitoring/`, port 8181). An
agent with no approvals that reaches them could control containers on the Pi.

**Apply a LAN egress rule before you set `HERMES_YOLO_MODE=1`.** This stack
does not add one, because it changes the PC's firewall. A starting point to
review (run on the PC after the first `docker compose up`):

```bash
SUBNET=$(docker network inspect hermes-network -f '{{(index .IPAM.Config 0).Subnet}}')
# Inserted in reverse order: the DNS ACCEPTs end up above the REJECTs.
for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16; do
  sudo iptables -I DOCKER-USER -s "$SUBNET" -d "$net" -j REJECT
done
# DNS goes to AdGuard / the UDM on the LAN; without these, git/pip/npm fail.
sudo iptables -I DOCKER-USER -s "$SUBNET" -p udp --dport 53 -j ACCEPT
sudo iptables -I DOCKER-USER -s "$SUBNET" -p tcp --dport 53 -j ACCEPT
```

Limits of that rule:

- It is lost on reboot unless you persist it.
- `DOCKER-USER` only filters traffic *forwarded* to other machines. Traffic
  from the container to the **PC itself** (its LAN IP, the bridge gateway, or
  ports published by other containers on the PC) goes through the host's
  INPUT chain instead. Check that with `sudo ufw status verbose` and close
  anything on the PC that should not be reachable from `$SUBNET`.

Hermes still reaches the model, because that goes over the Unix socket and not
the network.

### Compared with sandcastle and ai-jail

- [ai-jail](https://github.com/akitaonrails/ai-jail) wraps a CLI agent on the
  host in bubblewrap, Landlock and seccomp. Its own README calls it accident
  prevention, not a hard boundary. That's the same job this container does,
  using Docker instead of bubblewrap.
- [sandcastle](https://github.com/mattpocock/sandcastle) is a TypeScript
  library that starts coding agents (Claude Code, Codex, OpenCode, Pi and
  others) in a sandbox per run, with git worktrees. Hermes is not one of its
  agent providers, and Hermes is a long-running service, not a one-shot run.

Neither one adds anything here that the container doesn't already do. The gap
they share is the same as this stack's: network access.

## Requirements

- Docker and Docker Compose v2 on the PC
- omarchy-llm-manager installed, and its server **running** (brain icon → Start)
  whenever Hermes works. It auto-stops after 30 idle minutes, and Hermes
  cannot start it.
- About 1–4 GB of free RAM for Hermes, on top of the model

## First start

```bash
cd hermes
cp .env.example .env          # set HERMES_UID/HERMES_GID to `id -u` / `id -g`
mkdir -p data/hermes data/workspace
docker compose up -d
docker compose logs -f hermes
```

Create the `data/` folders yourself, as your user. Docker would otherwise
create them owned by root, and the agent couldn't write to `/workspace`.

Point Hermes at the local model. This writes to `data/hermes/config.yaml`:

```bash
docker compose exec hermes hermes config set model.provider custom
docker compose exec hermes hermes config set model.base_url http://127.0.0.1:8888/v1
docker compose exec hermes hermes config set model.default qwen4
docker compose exec hermes hermes config set model.api_key local
docker compose exec hermes hermes config set terminal.backend local
docker compose exec hermes hermes config set terminal.cwd /workspace
docker compose restart hermes
```

llama-server ignores the key, but OpenAI-compatible clients need one; `local`
is what omarchy-llm-manager's own Pi config sends. `qwen4` matches the model id in omarchy-llm-manager's `config/pi-models.json`.
To see what the server reports, run
`docker compose exec hermes curl -s http://127.0.0.1:8888/v1/models`.

Leave `terminal.backend` set to `local`: commands then run inside this
container, which is the sandbox. Don't switch it to `docker` or `ssh`.

## Using it

```bash
docker compose exec hermes hermes            # interactive session
docker compose exec hermes hermes doctor     # health check
```

`docker exec` as root is dropped to the `hermes` user by the image's shim, so
files it writes stay owned by your uid.

## Autonomy

Set `HERMES_YOLO_MODE=1` in `.env` and run `docker compose up -d`. Hermes then
stops asking before risky commands. Even with that set, Hermes still:

- blocks its built-in hardline commands and anything matching your
  `approvals.deny` globs in `config.yaml`
- refuses commands too complex for it to check
- refuses to rewrite its own instruction files (`AGENTS.md`, `CLAUDE.md`,
  `SOUL.md`) when nobody is there to approve

Leave it at `0` for the first sessions. Apply the LAN egress rule (see "Not
covered: the LAN"), watch what the agent does, then switch it on.

If it pushes to GitHub, give it a **fine-grained token** scoped to the repos it
should touch, or a separate bot account. Never use your main token. Put the
token in `data/hermes/.env`, not in this stack's `.env`.

## Upgrade

Change `HERMES_VERSION` in `.env` to a newer tag, then:

```bash
docker compose pull hermes && docker compose up -d
```

Your config and memory are in `data/hermes` and are kept. To go back, set the
old tag again and run the same commands.

## Backup

Back up `data/hermes` (memory, skills, sessions, config with any keys) and
`data/workspace` (what it built). Both are ignored by git.

## Not yet verified on a live host

These were written from Hermes' upstream files but have not been run yet:

- The s6-overlay `/init` starting under `no-new-privileges`. If `hermes` exits
  at start with a permission error, remove that line and report it.
- The socket relay. If `curl http://127.0.0.1:8888/v1/models` from inside
  `hermes` fails while llama-server is up, check
  `docker compose logs llama-relay llama-proxy`.
- Whether `alpine/socat` runs as root. With all capabilities dropped, a
  non-root socat could not create the socket in the root-owned volume.
- Whether the gateway needs a messaging platform configured to stay up.
- How much memory the agent uses (third-party guides say about 250 MB idle,
  more with the browser tool).
