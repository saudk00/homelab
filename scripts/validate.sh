#!/usr/bin/env bash
set -euo pipefail

SCHEMAS=(
  -schema-location default
  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
)

status=0
for dir in kubernetes/infrastructure/*/ kubernetes/apps/*/; do
  [ -f "${dir}kustomization.yaml" ] || continue
  echo "==> ${dir}"
  tmp=$(mktemp -d)
  cp -r "${dir}." "$tmp"
  # CI has no age key, so drop KSOPS generators and validate everything else
  sed -i '/^generators:/d; /secret-generator.yaml/d' "$tmp/kustomization.yaml"
  if ! kustomize build --enable-helm "$tmp" | kubeconform -summary -ignore-missing-schemas "${SCHEMAS[@]}"; then
    status=1
  fi
  rm -rf "$tmp"
done
exit $status