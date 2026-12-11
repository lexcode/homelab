#!/bin/sh
# Keep slskd's Soulseek listen port on the port PIA forwarded to the `vpn-slskd` container.
#
# Runs inside `vpn-slskd` via docker-wireguard-pia's PORT_SCRIPT hook, which fires once a port
# forward succeeds and passes the port as $1. `vpn-slskd` is a second PIA session that exists
# only for slskd, because the main `vpn` container's single forwarded port belongs to
# qBittorrent (see port-sync.sh).
#
# slskd reads options in the order defaults < environment < YAML < command line, and it watches
# its YAML file and applies changes at run time; the Soulseek server is told about a new listen
# port without a reconnect. So the port is written into a marked block of slskd.yml, which
# overrides compose's SLSKD_SLSK_LISTEN_PORT fallback and needs neither an API key nor a restart.
#
# Everything outside the marked block is left alone: other parts of slskd.yml are written by the
# slskd UI and by Octo (its "Octo: sharing" block). The file is rewritten in place (`cat >`), so it
# keeps its inode, owner and mode; slskd runs as PUID and must still be able to write it.

set -u

conf="${SLSKD_CONFIG_FILE:-/slskd/slskd.yml}"
begin='# >>> vpn-slskd: listen port (written by media/scripts/slskd-port-sync.sh)'
end='# <<< vpn-slskd: listen port'

log() { printf 'slskd-port-sync: %s\n' "$*"; }

port="${1:-}"
if [ -z "$port" ] && [ -r /pia-shared/port.dat ]; then
  port=$(tr -dc '0-9' < /pia-shared/port.dat)
fi

case "$port" in
  '' | *[!0-9]*)
    log "no usable forwarded port ('${port}'), nothing to do"
    exit 0
    ;;
esac
if [ "$port" -lt 1024 ] || [ "$port" -gt 65535 ]; then
  log "forwarded port ${port} is outside 1024-65535 (slskd's allowed range), nothing to do"
  exit 0
fi

if [ ! -f "$conf" ]; then
  log "${conf} does not exist yet (slskd has not started once); not creating it"
  exit 0
fi

# Strip our own block, then refuse if a `soulseek:` key is still there: a second top-level key
# would make the YAML invalid, and merging into someone else's block is not this script's job.
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
awk -v b="$begin" -v e="$end" '$0 == b { skip = 1; next } $0 == e { skip = 0; next } !skip' "$conf" > "$tmp"

if grep -q '^soulseek:' "$tmp"; then
  log "${conf} already has a soulseek: section outside the managed block; set listen_port: ${port} there by hand"
  exit 0
fi

current=$(awk -v b="$begin" -v e="$end" '$0 == b { in_block = 1; next } $0 == e { in_block = 0 } in_block && /listen_port:/ { print $2 }' "$conf")
if [ "$current" = "$port" ]; then
  log "listen port already ${port}"
  exit 0
fi

{
  cat "$tmp"
  printf '%s\nsoulseek:\n  listen_port: %s\n%s\n' "$begin" "$port" "$end"
} > "$tmp.new"
cat "$tmp.new" > "$conf"
rm -f "$tmp.new"

log "listen port ${current:-unset} -> ${port} (PIA forwarded port), written to ${conf}"
exit 0
