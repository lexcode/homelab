# Stacks are portable, and status.sh checks what is deployed on the host it runs on

Status: proposed (2026-12-13) — not yet implemented.

A stack in this repo is a unit any host can run, not something tied to one machine. The homelab has an Unraid host, a Raspberry Pi 5 (the main Docker host) and a Raspberry Pi 4 that does not run any stack from this repo yet. Some stacks should run on more than one host: AdGuard Home is meant to run on two hosts at all times (primary and fallback), and Tailscale may run on every machine. Any stack may be moved or tried on another host later, so no stack is pinned to a host.

The repo does not match that yet. `scripts/status.sh` and `scripts/validate.sh` glob every `compose.yml` (`scripts/status.sh:5-11`), and `status.sh --all` expects every one of them to run on the current host (`scripts/status.sh:71-72`). A stack with no containers is reported as `FAIL <stack> <service> missing` (`scripts/status.sh:162`). Run on the main host, `--all` therefore fails for `kima/` and `octo/`, which are deployed on Unraid (`docs/STRUCTURE.md:341,354`), and for optional stacks such as `n8n-sandbox/` (`README.md:326`). That teaches the operator to ignore red output. `AGENTS.md` §6 asks scripts to be explicit about the host they target.

Decision: the repo records no per-stack host. Moving a stack means running it elsewhere, with no repo change.

- `status.sh --all` checks the stacks that have at least one container on the host it runs on. Stacks that are not deployed there are skipped, not failed. A named stack (`status.sh <stack>`) is always checked, and fails if it is not deployed.
- A host that wants "this must be running" can opt in with one tracked file, `hosts.txt`, with lines of `<host> <stack>`. The host comes from `--host NAME` or `HOMELAB_HOST`. When it is given, `--all` also fails for a listed stack that has no containers. Without it, there is no host check and nothing is read. A host name that is not in the file is an error (exit 2), never a silent fall back to all stacks.
- `validate.sh` keeps validating every stack. It renders each `compose.yml` from `.env.example`, does not depend on the host, and every stack must stay deployable anywhere.

Operator answers that shaped this: the Unraid AdGuard is a separate Community Apps install today, to be replaced later by this repo's `dns/` stack, so `dns/` will run on two hosts. When a stack is moved to Unraid, the operator copies its `compose.yml` there and runs it. Not yet answered, and deferred:

- Whether `resonarr/` is deployed on the main host. `README.md:323` enables `resonarr.service` in the standard list, while issue #42 is still open.
- Whether a stack copied to Unraid also takes its directory (config files, `.env`, `data/`) or only `compose.yml`. A stack is portable by copying one directory only if its Compose file does not depend on files outside it. Which stacks fail that is a separate audit.
- Whether `status.sh` can ever run on Unraid. That needs a repo clone there.

## Considered Options

- **One host per stack, in a root file** (`hosts.txt` or JSON, one line per `host stack`). Not adopted: it says where a stack is meant to run, which has to be edited on every move, and it presumes a single host per stack.
- **A host field in each `compose.yml`** (`x-homelab: {host: …}`). Rejected: one value per stack contradicts running AdGuard on two hosts, and reading it needs a rendered config with `.env` values.
- **Keep `--all` as is and document which failures to ignore** (the status quo). Rejected: it keeps the red output that people learn to ignore.
- **Pick the host by `hostname` alone.** Not adopted as the only mechanism: it hides which host is being checked. `--host` / `HOMELAB_HOST` is explicit and `hostname` is not used implicitly.
- **Check what is deployed, and nothing else** (no `hosts.txt`). Not adopted alone: a stack that crashed and was removed, or never started, goes unnoticed. `hosts.txt` is optional and covers that.

## Consequences

- `GLOSSARY.md:3` must stop saying "single-host", and the glossary needs a term for a host.
- `GLOSSARY.md:20` (External-routed backend) must allow backends that have a Compose stack in this repo but run on another host (`kima`, `octo`).
- `docs/STRUCTURE.md` and `README.md` must say that stacks are portable, and which ones are deployed where today (once confirmed).
- `status.sh --all` changes behaviour (skip stacks with no containers, optional `--host`), and `tests/status_test.sh` needs cases for skipped stacks, a listed stack that is missing, and an unknown host.
- `validate.sh` is unchanged.
- A new stack needs no entry anywhere. A host that opts in to `hosts.txt` lists the stacks it must run.
- Stacks that run on two hosts differ only by per-host `.env` values and Compose profiles. Hard-coded host values, such as the `adguard2` route in `proxy/config/traefik/dynamic/external.yml`, are found and fixed when a stack is actually moved.
- Which systemd units to enable per host stays a hand-maintained list (`README.md:323`). Generating it from `hosts.txt` is a possible follow-up.
