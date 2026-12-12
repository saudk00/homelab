#!/usr/bin/env bash
set -euo pipefail

SCHEMAS=(
  -schema-location default
  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
)

# Skipped for policy checks: Kyverno ignores its own namespace in-cluster,
# and longhorn-system is the documented exception (ADR 0005)
POLICY_SKIP=(kyverno longhorn)

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

kustomize build kubernetes/infrastructure/kyverno-policies > "$out/policies.yaml"

status=0
for dir in kubernetes/infrastructure/*/ kubernetes/apps/*/; do
  [ -f "${dir}kustomization.yaml" ] || continue
  name=$(basename "$dir")
  echo "==> ${dir}"
  tmp=$(mktemp -d)
  cp -r "${dir}." "$tmp"
  # CI has no age key, so drop KSOPS generators and validate everything else
  sed -i '/^generators:/d; /secret-generator.yaml/d' "$tmp/kustomization.yaml"
  if ! kustomize build --enable-helm "$tmp" > "$out/$name.yaml"; then
    status=1
    rm -rf "$tmp"
    continue
  fi
  rm -rf "$tmp"
  kubeconform -summary -ignore-missing-schemas "${SCHEMAS[@]}" "$out/$name.yaml" || status=1
  if [[ " ${POLICY_SKIP[*]} " == *" $name "* ]]; then
    echo "    policy check skipped (excluded in-cluster)"
  else
    kyverno apply "$out/policies.yaml" --resource "$out/$name.yaml" --audit-warn 2>&1 | grep -v "ClusterPolicy is deprecated" || status=1
  fi
done

echo "==> kubernetes/bootstrap/"
kubeconform -summary -ignore-missing-schemas "${SCHEMAS[@]}" kubernetes/bootstrap/root.yaml kubernetes/bootstrap/appsets/*.yaml || status=1

exit $status