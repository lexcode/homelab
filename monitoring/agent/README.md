# Beszel agent (remote hosts)

Runs only the Beszel agent, for a machine that reports to a hub elsewhere. The
hub machine uses [`../compose.yml`](../compose.yml), which already includes an
agent, so do not run this stack there.

The agent uses host networking to see the host's network interfaces, and mounts
the Docker socket to report container stats.

## Setup

```bash
cp .env.example .env   # set the hub URL, key and token
mkdir -p data/beszel_agent_data
docker compose up -d
```

## NVIDIA GPU

The default image cannot read NVIDIA GPUs. On a host with one:

1. Install the NVIDIA Container Toolkit and register it with Docker. Restarting
   Docker interrupts running containers. On Arch:

   ```bash
   sudo pacman -S nvidia-container-toolkit
   sudo nvidia-ctk runtime configure --runtime=docker
   sudo systemctl restart docker
   ```

2. Uncomment `COMPOSE_FILE=compose.yml:compose.nvidia.yml` in `.env`.
3. Run `docker compose up -d`.
4. Check that `docker exec beszel-agent nvidia-smi -L` lists the card.

Leave `COMPOSE_FILE` unset on hosts without an NVIDIA GPU.

## Moving an existing standalone agent

To keep the same system in the hub, reuse the old agent's key, token, hub URL
and data. Set the first three in `.env`, then run this from this directory, with
`OLD` set to the old agent's directory:

```bash
(cd "$OLD" && docker compose down)
mkdir -p data
sudo cp -a "$OLD/beszel_agent_data" data/
docker compose up -d
```

Only one agent can use a given listen port, so stop any native `beszel-agent`
service too.
