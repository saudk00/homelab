# Postmortem: etcd metrics silently missing

**Date:** 2026-11-29 · **Severity:** low (no outage, blind spot) · **Status:** resolved

## Summary
The Grafana etcd dashboards showed no data after the cluster went live. The first fix reported success in Argo CD but changed nothing. etcd was unmonitored until it was scraped directly.

## Impact
No visibility into etcd health, leader elections or disk latency on a 3-node HA control plane. etcd alerts could never fire. No user-facing outage.

## Timeline
- **Day 1:** Cluster live. Grafana etcd dashboards empty.
- **Fix 1:** Set the chart's `kubeEtcd.endpoints` to the 3 control-plane IPs. Argo CD showed **Synced, Healthy**. Dashboards still empty.
- **Investigation:** No Endpoints object existed in the cluster, despite the Synced status. The PR was also still unmerged, so Argo was rendering an old revision.
- **Fix 2:** Disabled the kubeEtcd Service and ServiceMonitor, added a static `additionalScrapeConfigs` job for `:2381`, and manually deleted the orphaned Service and ServiceMonitor (infra apps run with `prune: false`).
- **Verified:** 3 etcd series at `up == 1` in Grafana.

## Root cause
1. On Talos, etcd is a host service, not a pod, so the chart's pod-selector discovery finds nothing.
2. Argo CD **excludes Endpoints and EndpointSlice by default**. It skipped them silently and still reported Synced.

## What went well
- Caught on day one, before etcd mattered.
- The fix (ADR 0007) is simple and doesn't depend on Argo resource exclusions.

## What went poorly
- "Synced" was trusted as "applied."
- An unmerged PR made it look like a fix had failed.

## Action items
- [x] Static etcd scrape (ADR 0007)
- [x] Verify in the cluster, not just in Argo: `kubectl get` the actual object
- [x] Check `gh pr list` and the Argo sync revision when a change "doesn't work"
- [ ] Remember `prune: false` on infra means removed resources need manual cleanup