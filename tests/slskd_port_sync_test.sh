#!/usr/bin/env bash
# Tests for media/scripts/slskd-port-sync.sh, run against throwaway copies of slskd.yml.

set -u

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
script="$repo_root/media/scripts/slskd-port-sync.sh"
test_root=$(mktemp -d)
trap 'chmod -R u+w "$test_root" 2>/dev/null; rm -rf "$test_root"' EXIT

failures=0
output=
exit_code=0
case_dir=

begin='# >>> vpn-slskd: listen port (written by media/scripts/slskd-port-sync.sh)'
end='# <<< vpn-slskd: listen port'

new_case() {
  case_dir="$test_root/$1"
  mkdir -p "$case_dir"
  conf="$case_dir/slskd.yml"
}

write_octo_config() {
  cat >"$conf" <<'EOF'
web:
  authentication:
    username: admin
# >>> Octo: sharing. Octo's dashboard writes this part (Soulseek page, Sharing); change it there.
shares:
  directories:
    - '[Music]/share'
# <<< Octo: sharing
EOF
}

# Output goes to a file, not $(...): the script's background wait would hold a pipe open and
# make the capture block until it finished.
run_sync() {
  SLSKD_CONFIG_FILE="$conf" SLSKD_CONFIG_WAIT_SECS="${WAIT_SECS:-30}" \
    SLSKD_CONFIG_POLL_SECS=1 sh "$script" "$@" >"$case_dir.output" 2>&1
  exit_code=$?
  output=$(cat "$case_dir.output")
}

fail() {
  printf 'not ok - %s\n' "$1"
  failures=$((failures + 1))
}

assert_status() {
  [[ $exit_code -eq $1 ]] || fail "expected exit $1, got $exit_code: $output"
}

assert_output_contains() {
  [[ $output == *"$1"* ]] || fail "expected output to contain '$1', got: $output"
}

assert_output_not_contains() {
  [[ $output != *"$1"* ]] || fail "expected output not to contain '$1', got: $output"
}

assert_port() {
  local got
  got=$(awk -v b="$begin" -v e="$end" '$0 == b { f = 1; next } $0 == e { f = 0 } f && /listen_port:/ { print $2 }' "$conf")
  [[ $got == "$1" ]] || fail "expected listen_port $1 in the managed block, got '${got}'"
}

assert_file_contains() {
  grep -qF -- "$1" "$conf" || fail "expected $conf to contain '$1'"
}

assert_unchanged() {
  cmp -s "$conf" "$1" || fail "expected $conf to be unchanged"
}

wait_for_port() {
  local i
  for i in $(seq 1 15); do
    grep -q "listen_port: $1" "$conf" 2>/dev/null && return 0
    sleep 1
  done
  return 1
}

# Writes the block and keeps Octo's block intact.
new_case write
write_octo_config
run_sync 41234
assert_status 0
assert_output_contains 'listen port unset -> 41234'
assert_port 41234
assert_file_contains "- '[Music]/share'"
assert_file_contains '# <<< Octo: sharing'

# Idempotent, then replaces the port with exactly one block.
run_sync 41234
assert_status 0
assert_output_contains 'listen port already 41234'
run_sync 50555
assert_status 0
assert_output_contains 'listen port 41234 -> 50555'
assert_port 50555
[[ $(grep -cxF -- "$begin" "$conf") -eq 1 ]] || fail 'expected exactly one managed block after a port change'

# Keeps the file's mode.
chmod 640 "$conf"
run_sync 50556
[[ $(stat -c '%a' "$conf") == 640 ]] || fail "expected mode 640 to be kept, got $(stat -c '%a' "$conf")"

# A begin marker without its end marker must not truncate the rest of the file.
new_case lone-begin
write_octo_config
printf '%s\nsoulseek:\n  listen_port: 41234\n' "$begin" >>"$conf"
printf 'transfers:\n  download:\n    slots: 5\n' >>"$conf"
cp "$conf" "$case_dir/before"
run_sync 50555
assert_status 1
assert_output_contains 'fix it by hand'
assert_unchanged "$case_dir/before"

# A soulseek: section outside the managed block is left for a human.
new_case foreign-soulseek
printf 'soulseek:\n  description: hi\n' >"$conf"
cp "$conf" "$case_dir/before"
run_sync 41234
assert_status 1
assert_output_contains 'already has a soulseek: section'
assert_unchanged "$case_dir/before"

# A failed write is reported as a failure and leaves the config as it was.
if [[ $(id -u) -ne 0 ]]; then
  new_case write-failure
  write_octo_config
  cp "$conf" "$case_dir/before"
  chmod 444 "$conf"
  chmod 555 "$case_dir"
  run_sync 41234
  chmod 755 "$case_dir"
  assert_status 1
  assert_output_not_contains 'written to'
  assert_unchanged "$case_dir/before"
else
  printf 'skip - write-failure case needs a non-root user\n'
fi

# Fresh install: the config appears after the hook ran; the port is still written.
new_case late-config
run_sync 41234
assert_status 0
assert_output_contains 'waiting up to'
write_octo_config
wait_for_port 41234 || fail 'expected the port to be written once slskd.yml appeared'
assert_file_contains '# <<< Octo: sharing'

# Unusable ports are ignored.
new_case bad-ports
write_octo_config
cp "$conf" "$case_dir/before"
for bad in abc 80 70000; do
  run_sync "$bad"
  assert_status 0
  assert_output_contains 'nothing to do'
done
assert_unchanged "$case_dir/before"

if [[ $failures -ne 0 ]]; then
  printf '%s test assertion(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'All slskd-port-sync tests passed\n'
