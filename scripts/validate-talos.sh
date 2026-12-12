#!/usr/bin/env bash
set -euo pipefail

# CI has no age key: build every node config with a throwaway secret, then validate it
cd talos
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

talhelper validate talconfig talconfig.yaml
talhelper gensecret > "$out/secret.yaml"
talhelper genconfig -s "$out/secret.yaml" -o "$out/clusterconfig"

for f in "$out"/clusterconfig/*.yaml; do
  echo "==> $(basename "$f")"
  talosctl validate --config "$f" --mode metal
done