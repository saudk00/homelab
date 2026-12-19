#!/usr/bin/env bash
set -euo pipefail

# Apply a Talos machine config to one node without hand-typing node/file pairs.
# Checks before anything is sent:
#   1. the node exists in talconfig.yaml (its IP comes from there)
#   2. the generated config file contains that IP
#   3. the live machine at that IP reports the expected hostname
# Then dry-runs. Applies only with --apply and a typed confirmation.
#
# Usage:
#   scripts/talos-apply.sh node-2            # checks + dry run
#   scripts/talos-apply.sh node-2 --apply    # checks + dry run + apply
#   scripts/talos-apply.sh all               # checks + dry run on every node
#
# Run `talhelper genconfig` in talos/ first.

cd "$(dirname "$0")/../talos"
export TALOSCONFIG="${TALOSCONFIG:-$PWD/clusterconfig/talosconfig}"

node_ip() {
  yq ".nodes[] | select(.hostname == \"$1\") | .ipAddress" talconfig.yaml
}

check_and_dry_run() {
  local node=$1 ip file live
  ip=$(node_ip "$node")
  if [[ -z "$ip" || "$ip" == "null" ]]; then
    echo "error: $node is not in talconfig.yaml" >&2
    return 1
  fi
  file="clusterconfig/homelab-$node.yaml"
  if [[ ! -f "$file" ]]; then
    echo "error: $file missing, run talhelper genconfig first" >&2
    return 1
  fi
  if ! grep -q "$ip/" "$file"; then
    echo "error: $file does not contain $ip, refusing" >&2
    return 1
  fi
  live=$(talosctl -n "$ip" get hostname -o jsonpath='{.spec.hostname}' || true)
  if [[ "$live" != "$node" ]]; then
    echo "error: $ip reports hostname '$live', expected '$node', refusing" >&2
    return 1
  fi
  echo "==> $node ($ip) <- $file"
  talosctl -n "$ip" apply-config -f "$file" --dry-run
}

node=${1:?usage: talos-apply.sh <node-N|all> [--apply]}

if [[ "$node" == "all" ]]; then
  status=0
  for n in $(yq '.nodes[].hostname' talconfig.yaml); do
    check_and_dry_run "$n" || status=1
  done
  exit "$status"
fi

check_and_dry_run "$node"

if [[ "${2:-}" == "--apply" ]]; then
  read -rp "Type '$node' to apply: " confirm
  if [[ "$confirm" != "$node" ]]; then
    echo "aborted"
    exit 1
  fi
  talosctl -n "$(node_ip "$node")" apply-config -f "clusterconfig/homelab-$node.yaml"
fi