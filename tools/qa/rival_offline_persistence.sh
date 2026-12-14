#!/usr/bin/env bash
# Host-only; creates disposable synthetic saves, never reads the player's profile.
set -euo pipefail
project=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/havoc-rival-offline.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
script=tests/integration/rival_offline_persistence.gd

test_process() {
  local lane=$1
  shift
  mkdir -p "$scratch/$lane"
  local log="$scratch/$lane-$1.log"
  if ! XDG_DATA_HOME="$scratch/$lane/data" XDG_CONFIG_HOME="$scratch/$lane/config" XDG_CACHE_HOME="$scratch/$lane/cache" \
    timeout 180 "${GODOT_BIN:-godot}" --headless --audio-driver Dummy --path "$project" --script "res://$script" -- "$@" >"$log" 2>&1; then
    cat "$log"
    echo "Rival persistence test failed or did not finish." >&2
    return 1
  fi
  cat "$log" >&2
  sed -n "s/^L4_RIVAL_PERSISTENCE_OFFLINE_PASS $1 .*sha256=//p" "$log"
}
a=$(test_process replica-a replicate)
b=$(test_process replica-b replicate)
[[ $a =~ ^[0-9a-f]{64}$ && $a == "$b" ]]
reopened=$(test_process replica-a reopen "$a")
[[ $a == "$reopened" ]]
echo "L4_RIVAL_PERSISTENCE_REPLICAS_PASS sha256=$a"
