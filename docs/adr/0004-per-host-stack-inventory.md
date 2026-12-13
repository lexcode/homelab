# Stacks are portable, and status.sh checks what is deployed on the host it runs on

Status: proposed (2026-12-13) — not yet implemented.

A stack in this repo is a unit any host can run, not something tied to one machine. The homelab has an Unraid host, a Raspberry Pi 5 (the main Docker host) and a Raspberry Pi 4 that does not run any stack from this repo yet. Some stacks should run on more than one host: AdGuard Home is meant to run on two hosts at all times (primary and fallback), and Tailscale may run on every machine. Any stack may be moved or tried on another host later, so no stack is pinned to a host.

The repo does not match that yet. `scripts/status.sh` and `scripts/validate.sh` glob every `compose.yml` (`scripts/status.sh:5-11`), and `status.sh --all` expects every one of them to run on the current host (`scripts/status.sh:71-72`). A stack with no containers is reported as `FAIL <stack> <service> missing` (`scripts/status.sh:162`). Run on the main host, `--all` therefore fails for `kima/` and `octo/`, which are deployed on Unraid (`docs/STRUCTURE.md:341,354`), and for optional stacks such as `n8n-sandbox/` (`README.md:326`). That teaches the operator to ignore red output. `AGENTS.md` §6 asks scripts to be explicit about the host they target.

Decision: the repo records no per-stack host. Moving a stack means running it elsewhere, with no repo change.

- `status.sh --all` checks the stacks that have at least one container on the host it runs on. Stacks that are not deployed there are skipped, not failed. A named stack (`status.sh <stack>`) is always checked, and fails if it is not deployed.
- `status.sh` runs only on the main Docker host (the Raspberry Pi 5), so it takes no host argument and reads no inventory file. Hosts it does not run on, such as Unraid, are not checked by it.
- `validate.sh` keeps validating every stack. It renders each `compose.yml` from `.env.example`, does not depend on the host, and every stack must stay deployable anywhere.

Operator answers that shaped this:

- The Unraid AdGuard is a separate Community Apps install today, to be replaced later by this repo's `dns/` stack, so `dns/` will run on two hosts.
- `resonarr/` is deployed on the main host and may be retired. That needs no repo change now.
- Stacks reach Unraid by copying the needed configuration into the Compose Manager Plus plugin. There is no repo clone on Unraid, and `status.sh` will not run there. Copy and paste stays until drift between the copy and the repo becomes a problem; then a clone on Unraid is the next step. Managing stacks from git on a future Proxmox host is undecided.
- Not audited: which stacks depend on files outside their own directory, and so are not portable by copying one directory.

## Considered Options

- **One host per stack, in a root file** (`hosts.txt` or JSON, one line per `host stack`). Not adopted: it says where a stack is meant to run, which has to be edited on every move, and it presumes a single host per stack.
- **A host field in each `compose.yml`** (`x-homelab: {host: …}`). Rejected: one value per stack contradicts running AdGuard on two hosts, and reading it needs a rendered config with `.env` values.
- **Keep `--all` as is and document which failures to ignore** (the status quo). Rejected: it keeps the red output that people learn to ignore.
- **A `--host` flag or `HOMELAB_HOST` with an opt-in `hosts.txt`** (`<host> <stack>` per line, so a listed stack that is not running fails). Not adopted: `status.sh` only runs on one host, so there is nothing to select. It can be added if the script ever runs on several hosts, or if a stack that crashed and was removed goes unnoticed.
- **Check what is deployed, and nothing else.** Adopted.

## Consequences

- `GLOSSARY.md:3` must stop saying "single-host", and the glossary needs a term for a host.
- `GLOSSARY.md:20` (External-routed backend) must allow backends that have a Compose stack in this repo but run on another host (`kima`, `octo`).
- `docs/STRUCTURE.md` and `README.md` must say that stacks are portable, and which ones are deployed where today (once confirmed).
- `status.sh --all` changes behaviour (skip stacks with no containers), and `tests/status_test.sh` needs cases for a skipped stack and a named stack that is not deployed.
- `validate.sh` is unchanged.
- A new stack needs no entry anywhere.
- A stack that crashed and was removed is no longer reported by `--all`, because nothing says it should be there. Naming it (`status.sh <stack>`) still fails.
- Stacks that run on two hosts differ only by per-host `.env` values and Compose profiles. Hard-coded host values, such as the `adguard2` route in `proxy/config/traefik/dynamic/external.yml`, are found and fixed when a stack is actually moved.
- Which systemd units to enable per host stays a hand-maintained list (`README.md:323`).
