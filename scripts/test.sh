#!/usr/bin/env bash
#
# Run every repository check: shell syntax, ShellCheck (errors only), the tests
# in tests/, and the Compose validation gate. Read-only: starts no containers
# and needs no Docker daemon. Exits non-zero when any check fails.
#
# ShellCheck is skipped when it is not installed, unless REQUIRE_SHELLCHECK=1
# (CI sets it), in which case a missing shellcheck is a failure.

set -u

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_root" || exit 1

if [[ $# -ne 0 ]]; then
  printf 'Usage: %s\n' "$0" >&2
  exit 2
fi

status=0

pass() {
  printf 'PASS %s\n' "$1"
}

fail() {
  printf 'FAIL %s\n' "$1"
  status=1
}

# Tracked shell scripts, excluding vendored agent-skill templates.
if ! script_list=$(git ls-files -- '*.sh' ':!:.agents/'); then
  printf 'FAIL git-ls-files (run from a git checkout)\n'
  exit 1
fi
# Portable array fill: mapfile is bash 4+, and macOS ships bash 3.2.
shell_scripts=()
while IFS= read -r script; do
  [[ -n $script ]] && shell_scripts+=("$script")
done <<<"$script_list"
if [[ ${#shell_scripts[@]} -eq 0 ]]; then
  fail 'no-shell-scripts'
fi

for script in "${shell_scripts[@]}"; do
  if output=$(bash -n "$script" 2>&1); then
    pass "bash-syntax $script"
  else
    fail "bash-syntax $script"
    printf '%s\n' "$output" >&2
  fi
done

# Hook scripts run under busybox ash in production: parse them with sh too.
for script in media/scripts/*.sh; do
  if output=$(sh -n "$script" 2>&1); then
    pass "sh-syntax $script"
  else
    fail "sh-syntax $script"
    printf '%s\n' "$output" >&2
  fi
done

if command -v shellcheck >/dev/null 2>&1; then
  if [[ ${#shell_scripts[@]} -gt 0 ]] && shellcheck --severity=error "${shell_scripts[@]}"; then
    pass 'shellcheck'
  else
    fail 'shellcheck'
  fi
elif [[ ${REQUIRE_SHELLCHECK:-0} == 1 ]]; then
  fail 'shellcheck not-installed'
else
  printf 'SKIP shellcheck not-installed\n'
fi

for test_script in tests/*_test.sh; do
  if output=$(bash "$test_script" 2>&1); then
    pass "test $test_script"
  else
    fail "test $test_script"
    printf '%s\n' "$output" >&2
  fi
done

if bash scripts/validate.sh; then
  pass 'validate'
else
  fail 'validate'
fi

if [[ $status -eq 0 ]]; then
  printf 'All checks passed\n'
else
  printf 'Some checks failed\n'
fi
exit "$status"
