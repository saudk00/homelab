#!/usr/bin/env bash
# Cluster smoke test. Read-only: every write is a server-side dry run.
# Run after any change, upgrade or rebuild: scripts/smoke-test.sh
set -uo pipefail

pass=0
fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

# A pod that satisfies Kyverno: pinned tag, requests and a memory limit.
pod_json() {
  echo "{\"spec\":{\"containers\":[{\"name\":\"smoke\",\"image\":\"$1\",\"command\":[\"sleep\",\"1\"],\"resources\":{\"requests\":{\"cpu\":\"10m\",\"memory\":\"16Mi\"},\"limits\":{\"memory\":\"32Mi\"}}}]}}"
}

expect_denied() { # description, pattern, command...
  local desc=$1 pattern=$2 out
  shift 2
  if out=$("$@" 2>&1); then
    bad "$desc (was allowed)"
  elif grep -qi "$pattern" <<<"$out"; then
    ok "$desc"
  else
    bad "$desc (denied, but not by $pattern)"
  fi
}

echo "== Nodes"
total=$(kubectl get nodes --no-headers | wc -l)
ready=$(kubectl get nodes --no-headers | awk '$2 == "Ready"' | wc -l)
[[ "$total" -gt 0 && "$ready" -eq "$total" ]] && ok "$ready/$total nodes Ready" || bad "$ready/$total nodes Ready"

echo "== Pods"
unhealthy=$(kubectl get pods -A --no-headers | grep -Evc 'Running|Completed')
[[ "$unhealthy" -eq 0 ]] && ok "no unhealthy pods" || bad "$unhealthy unhealthy pods"

echo "== Argo CD"
apps=$(kubectl -n argocd get applications --no-headers | wc -l)
drift=$(kubectl -n argocd get applications --no-headers | grep -Evc 'Synced +Healthy')
[[ "$apps" -gt 0 && "$drift" -eq 0 ]] && ok "$apps apps Synced and Healthy" || bad "$drift of $apps apps not Synced/Healthy"

echo "== Longhorn"
vols=$(kubectl -n longhorn-system get volumes.longhorn.io --no-headers | wc -l)
degraded=$(kubectl -n longhorn-system get volumes.longhorn.io --no-headers | grep -vc healthy)
[[ "$degraded" -eq 0 ]] && ok "$vols volumes healthy" || bad "$degraded of $vols volumes not healthy"

echo "== Backups"
now=$(date +%s)
for pair in talos-backup/talos-backup longhorn-system/backup-daily; do
  ns=${pair%%/*}
  name=${pair##*/}
  ts=$(kubectl -n "$ns" get cronjob "$name" -o jsonpath='{.status.lastSuccessfulTime}' 2>/dev/null)
  if [[ -z "$ts" ]]; then
    bad "$name has never succeeded or is missing"
    continue
  fi
  age=$(( (now - $(date -d "$ts" +%s)) / 3600 ))
  [[ "$age" -lt 26 ]] && ok "$name succeeded ${age}h ago" || bad "$name last succeeded ${age}h ago"
done

echo "== Admission"
expect_denied "Pod Security blocks a root pod in blocky" "PodSecurity" \
  kubectl -n blocky run smoke --image=busybox:1.37 --restart=Never --dry-run=server --overrides="$(pod_json busybox:1.37)"
expect_denied "Kyverno blocks the :latest tag" "latest" \
  kubectl -n default run smoke --image=busybox:latest --restart=Never --dry-run=server --overrides="$(pod_json busybox:latest)"
expect_denied "Kyverno blocks a pod without resources" "resources" \
  kubectl -n default run smoke --image=busybox:1.37 --restart=Never --dry-run=server
if kubectl -n default run smoke --image=busybox:1.37 --restart=Never --dry-run=server --overrides="$(pod_json busybox:1.37)" >/dev/null 2>&1; then
  ok "a compliant pod is admitted"
else
  bad "a compliant pod was rejected"
fi

echo "== DNS"
ip=$(kubectl -n blocky get svc blocky-dns -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null)
if ! command -v dig >/dev/null; then
  echo "  SKIP  dig not installed"
elif [[ -n "$ip" && -n "$(dig +short +time=2 +tries=1 example.com @"$ip")" ]]; then
  ok "Blocky answers on $ip"
else
  bad "Blocky did not answer on ${ip:-no LoadBalancer IP}"
fi

echo
echo "$pass passed, $fail failed"
[[ "$fail" -eq 0 ]]
