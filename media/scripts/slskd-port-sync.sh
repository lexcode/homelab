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
# slskd UI and by Octo (its "Octo: sharing" block). The new file is built next to slskd.yml, given
# its owner and mode (slskd runs as PUID and must still be able to write it), and renamed over it,
# so a failed write never leaves a truncated config behind.
#
# On a fresh install the hook fires before slskd has ever started (slskd waits for this
# container's health check), so slskd.yml does not exist yet. The sync then waits for it in the
# background, like port-sync.sh waits for qBittorrent, instead of blocking the VPN's startup.

set -u

conf="${SLSKD_CONFIG_FILE:-/slskd/slskd.yml}"
wait_secs="${SLSKD_CONFIG_WAIT_SECS:-900}"
poll_secs="${SLSKD_CONFIG_POLL_SECS:-5}"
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

# Returns 0 when the file holds the port afterwards (written or already there), 1 otherwise.
sync_port() {
  # Both markers exactly once, or neither. A lone begin marker would make the strip below drop
  # every line after it, Octo's block and the UI's options included.
  begins=$(grep -cxF -- "$begin" "$conf")
  ends=$(grep -cxF -- "$end" "$conf")
  if [ "$begins" != "$ends" ] || [ "$begins" -gt 1 ]; then
    log "${conf} has ${begins} begin and ${ends} end marker(s) for the managed block; fix it by hand, not writing ${port}"
    return 1
  fi

  current=$(awk -v b="$begin" -v e="$end" '$0 == b { in_block = 1; next } $0 == e { in_block = 0 } in_block && /listen_port:/ { print $2 }' "$conf")

  tmp="${conf}.slskd-port-sync.$$"
  # Strip our own block, then refuse if a `soulseek:` key is still there: a second top-level key
  # would make the YAML invalid, and merging into someone else's block is not this script's job.
  if ! awk -v b="$begin" -v e="$end" '$0 == b { skip = 1; next } $0 == e { skip = 0; next } !skip' "$conf" > "$tmp"; then
    rm -f "$tmp"
    log "could not write ${tmp}; ${conf} left unchanged"
    return 1
  fi
  if grep -q '^soulseek:' "$tmp"; then
    rm -f "$tmp"
    log "${conf} already has a soulseek: section outside the managed block; set listen_port: ${port} there by hand"
    return 1
  fi

  if [ "$current" = "$port" ]; then
    rm -f "$tmp"
    log "listen port already ${port}"
    return 0
  fi

  if printf '%s\nsoulseek:\n  listen_port: %s\n%s\n' "$begin" "$port" "$end" >> "$tmp" &&
    chown "$(stat -c '%u:%g' "$conf")" "$tmp" &&
    chmod "$(stat -c '%a' "$conf")" "$tmp" &&
    mv -f "$tmp" "$conf"; then
    log "listen port ${current:-unset} -> ${port} (PIA forwarded port), written to ${conf}"
    return 0
  fi
  rm -f "$tmp"
  log "could not replace ${conf}; it is left unchanged and slskd keeps listen port ${current:-its fallback}"
  return 1
}

if [ -f "$conf" ]; then
  sync_port
  exit $?
fi

log "${conf} does not exist yet (slskd has not started once); waiting up to ${wait_secs}s for it"
(
  waited=0
  while [ ! -f "$conf" ]; do
    if [ "$waited" -ge "$wait_secs" ]; then
      log "gave up: ${conf} did not appear within ${wait_secs}s; restart vpn-slskd once slskd has run"
      exit 1
    fi
    sleep "$poll_secs"
    waited=$((waited + poll_secs))
  done
  # slskd creates the file and may still be writing it; let it settle before reading.
  sleep "$poll_secs"
  sync_port
) &

exit 0
