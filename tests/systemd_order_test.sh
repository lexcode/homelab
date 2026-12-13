#!/usr/bin/env bash
# Every stack whose compose.yml joins another stack's network as `external: true`
# must start after that stack: the owner's systemd unit has to appear in the
# consumer unit's After= line, or `docker compose up` can fail at boot with
# "network ... declared as external, but could not be found".

set -u

repo_root=${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
failures=0
checked=0

render_networks() {
  local stack=$1
  (
    cd "$repo_root/$stack" &&
      GOTIFY_DEFAULTUSER_PASS=test-only-placeholder \
      AI_MEMORY_AUTH_TOKEN=test-only-placeholder \
      SERVICE_ENV_FILE=.env.example \
        docker compose --env-file .env.example config --format json 2>/dev/null
  ) | jq -r --arg stack "$stack" '
      .networks // {} | to_entries[]
      | [$stack, .value.name, ((.value.external // false) | tostring)]
      | @tsv'
}

mapfile -t stacks < <(bash "$repo_root/scripts/validate.sh" --list)
network_rows=()
for stack in "${stacks[@]}"; do
  if ! rows=$(render_networks "$stack"); then
    printf 'not ok - could not render networks for %s\n' "$stack"
    failures=$((failures + 1))
    continue
  fi
  [[ -n $rows ]] && mapfile -t -O "${#network_rows[@]}" network_rows <<<"$rows"
done

owner_of() {
  local network=$1 row stack name external
  for row in "${network_rows[@]}"; do
    IFS=$'\t' read -r stack name external <<<"$row"
    if [[ $name == "$network" && $external == false ]]; then
      printf '%s\n' "$stack"
      return 0
    fi
  done
  return 1
}

for row in "${network_rows[@]}"; do
  IFS=$'\t' read -r consumer network external <<<"$row"
  [[ $external == true ]] || continue

  consumer_unit=$repo_root/systemd/$consumer.service
  [[ -f $consumer_unit ]] || continue

  if ! owner=$(owner_of "$network"); then
    printf 'not ok - %s joins external network %s but no stack owns it\n' "$consumer" "$network"
    failures=$((failures + 1))
    continue
  fi
  [[ -f $repo_root/systemd/$owner.service ]] || continue

  checked=$((checked + 1))
  after=$(grep -h '^After=' "$consumer_unit" | sed 's/^After=//' | tr '\n' ' ')
  if [[ " $after " != *" $owner.service "* ]]; then
    printf 'not ok - systemd/%s.service joins %s (owned by %s) but is not After=%s.service\n' \
      "$consumer" "$network" "$owner" "$owner"
    failures=$((failures + 1))
  fi
done

if [[ $checked -eq 0 ]]; then
  printf 'not ok - no cross-stack network edges were checked\n'
  failures=$((failures + 1))
fi

if [[ $failures -ne 0 ]]; then
  printf '%s test assertion(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'All systemd order tests passed (%s edges)\n' "$checked"
