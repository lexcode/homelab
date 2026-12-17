# Traefik Manager owns one routes file; Docker labels and `external.yml` stay the source of truth

Status: accepted (2026-12-17).

[ADR 0001](0001-replace-npm-with-traefik.md) chose per-stack Docker labels plus a committed `external.yml` over a centralized admin UI, and accepted that routing config is spread across stacks. Traefik Manager (`proxy/`, `manager.lexcode.dev`) adds a web UI for creating routes, which adds a third route source.

Decision: the UI may write exactly one file, `proxy/config/traefik/dynamic/ui-managed.yml` (the only file bind-mounted into it), in the directory Traefik's file provider already watches (reload without restart). The file is runtime state and is git-ignored.

- Routes that should be reviewed and reproducible stay in Docker labels (Docker-routed backends) or `external.yml` (external-routed backends). `ui-managed.yml` is for quick or experimental routes and is not recoverable from git; it is backed up with `data/traefik-manager/backups/` only if the host backs that up.
- `external.yml` is not *edited* by the UI: a tool that saves a file back out can reformat YAML and drop its comments. It is mounted read-only and listed in the manager's `CONFIG_PATHS` so its routes are visible in the UI. Unverified: how the UI behaves when asked to save a route from a read-only file.
- The UI has no Docker socket. Static config here is CLI flags in `compose.yml`, so restart-based tabs are unused. Label-based (Docker provider) routers are still visible, read-only, in its Dashboard and Docker tabs, which read live from the Traefik API (per upstream docs; verify on first use).
- It is LAN-only, like the dashboard: never added to the Cloudflare Tunnel, because it can create routes to any backend.

## Considered Options

- **No UI, labels and `external.yml` only** (the ADR 0001 position). Still the default for anything that should live in git; not chosen as the only path because ad-hoc routes to LAN devices are tedious to hand-edit.
- **Let the UI manage `external.yml` (read-write).** Rejected: risk of reformatting and losing comments in a committed file. Read-only visibility was chosen instead.
- **Mount the whole `dynamic/` directory read-write.** Rejected: the one-file rule would be only a convention. Instead only `ui-managed.yml` is bind-mounted, which needs the file to exist before start (`touch`, or Docker creates a directory there). Untested risk: if the app saves by writing a temp file and renaming, a single-file bind mount fails with "Device or resource busy"; fall back to the directory mount if so.

## Consequences

- Traefik discovers routes three ways, not two; `proxy/README.md` says so.
- Routes in `ui-managed.yml` are invisible to code review and are lost if the host is rebuilt without restoring that file.
- Anyone who can log in to the UI can route any hostname to any backend reachable from `proxynetwork`; its own login (and optional TOTP) is the only barrier beyond LAN reachability.
