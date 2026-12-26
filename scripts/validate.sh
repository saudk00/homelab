#!/usr/bin/env bash
set -euo pipefail

# Downloaded schemas are kept on disk so repeat runs (and CI, through
# actions/cache) do not fetch them again from raw.githubusercontent.com
CACHE="${KUBECONFORM_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/kubeconform}"
mkdir -p "$CACHE"

SCHEMAS=(
  -cache "$CACHE"
  -schema-location default
  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
)

# Skipped for policy checks: Kyverno ignores its own namespace in-cluster,
# and longhorn-system is the documented exception (ADR 0005)
POLICY_SKIP=(kyverno longhorn)

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
mkdir "$out/apps"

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
  if ! kustomize build --enable-helm "$tmp" > "$out/apps/$name.yaml"; then
    status=1
    rm -rf "$tmp" "$out/apps/$name.yaml"
    continue
  fi
  rm -rf "$tmp"
  if [[ " ${POLICY_SKIP[*]} " == *" $name "* ]]; then
    echo "    policy check skipped (excluded in-cluster)"
  else
    kyverno apply "$out/policies.yaml" --resource "$out/apps/$name.yaml" --audit-warn || status=1
  fi
done

# One kubeconform run for everything: each schema is looked up once per run,
# not once per app, which keeps the number of downloads small
echo "==> schemas: every rendered app and kubernetes/bootstrap/"
kubeconform -summary -ignore-missing-schemas "${SCHEMAS[@]}" \
  "$out"/apps/*.yaml kubernetes/bootstrap/root.yaml kubernetes/bootstrap/appsets/*.yaml || status=1

exit $status
