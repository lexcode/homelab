#!/usr/bin/env bash
# Tests for media/scripts/port-sync.sh, run against a fake qBittorrent API (stubbed curl and sleep).

set -u

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_root=$(mktemp -d)
trap 'rm -rf "$test_root"' EXIT
export test_root
failures=0

fail() {
  printf 'not ok - %s\n' "$1"
  failures=$((failures + 1))
}

mkdir "$test_root/bin"
# Refuses connections for the first $REFUSALS calls, then serves and stores the listen port.
cat >"$test_root/bin/curl" <<'STUB'
#!/bin/sh
calls=$(($(cat "$test_root/calls") + 1))
echo "$calls" >"$test_root/calls"
[ "$calls" -gt "$REFUSALS" ] || exit 7
case "$*" in
  *setPreferences*) printf '%s\n' "$*" | sed -n 's/.*"listen_port":\([0-9]*\).*/\1/p' >"$test_root/port" ;;
  *) printf '{"dht":true,"listen_port":%s,"pex":true}' "$(cat "$test_root/port")" ;;
esac
STUB
printf '#!/bin/sh\nexit 0\n' >"$test_root/bin/sleep"
chmod +x "$test_root/bin/curl" "$test_root/bin/sleep"

# The pipe stays open until the script's background loop ends, so $(...) waits for it.
run_sync() {
  echo 0 >"$test_root/calls"
  echo 41066 >"$test_root/port"
  echo "${3:-$2}" >"$test_root/port.dat"
  output=$(REFUSALS=$1 PORT_FILE="$test_root/port.dat" PATH="$test_root/bin:$PATH" sh "$repo_root/media/scripts/port-sync.sh" "$2")
}

# 50 refusals, 4s apart: qBittorrent comes up more than 3 minutes after the VPN.
run_sync 50 30458
[[ $(cat "$test_root/port") == 30458 ]] || fail "late qBittorrent was not synced: $output"

run_sync 100000 30458
[[ $output == *'gave up'* ]] || fail "expected an unreachable qBittorrent to be reported, got: $output"

run_sync 0 80
[[ $output == *'nothing to do'* && $(cat "$test_root/port") == 41066 ]] || fail "port 80 was not ignored: $output"

# PIA moved to 30458 while the run for 11111 was still waiting: the old run must not write its port.
run_sync 50 11111 30458
[[ $(cat "$test_root/port") == 41066 && $output == *'newer run'* ]] || fail "a superseded run wrote its port: $output"

# Without an argument the published port is used.
run_sync 0 '' 30458
[[ $(cat "$test_root/port") == 30458 ]] || fail "port.dat was not used without an argument: $output"

# The image turns TORRENTING_PORT into --torrenting-port on every start, undoing the sync.
service=$(awk '/^  [a-z]/ { f = ($1 == "qbittorrent:") } f' "$repo_root/media/compose.yml")
[[ $service == *'container_name: qbittorrent'* ]] || fail 'qbittorrent service not found in media/compose.yml'
if grep -v '^ *#' <<<"$service" | grep -qE 'TORRENTING_PORT|--torrenting-port|env_file:'; then
  fail 'the qbittorrent service must not set TORRENTING_PORT'
fi

if [[ $failures -ne 0 ]]; then
  printf '%s test assertion(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'All port-sync tests passed\n'
