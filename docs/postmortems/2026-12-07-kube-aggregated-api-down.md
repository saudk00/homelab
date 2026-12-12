# Postmortem: KubeAggregatedAPIDown during metrics-server rollout

**Date:** 2026-12-07 · **Severity:** low (self-inflicted, no workload impact) · **Status:** resolved

## Summary
metrics-server shipped in two parts: the Kubernetes manifests first, then the Talos kubelet patch it depends on. Between the two, the `v1beta1.metrics.k8s.io` APIService was registered with no healthy backend for about 12 minutes, and Alertmanager paged Telegram with `KubeAggregatedAPIDown`.

## Impact
- `kubectl top` and the metrics API were unavailable.
- No HPAs exist yet, so no workloads were affected.
- One real page to the phone.

## Timeline (PT)
- **20:21** Part 1 merged (PR #28): metrics-server + kubelet-serving-cert-approver. The ApplicationSet was refreshed by hand.
- **20:23** Both apps synced. metrics-server pods Running at **0/1**: kubelets still served self-signed certs, and TLS verification is on (no `--kubelet-insecure-tls`).
- **20:27** `KubeAggregatedAPIDown` fired and was delivered to Telegram.
- **20:31–20:33** Part 2: Talos patch `rotate-server-certificates`, applied node by node with `talosctl`, dry-run first. All 5 kubelet CSRs were auto-approved.
- **20:33** metrics-server **1/1**, `kubectl top nodes` working.
- **20:39** APIService `Available=True`. The alert resolved after its 10-minute averaging window.

## Root cause
An aggregated API was registered before its backend could serve. Splitting the change into two PRs left a window where the APIService existed but every request failed.

## What went well
- The alerting pipeline caught a **real** failure end to end, not just the test alert.
- The node-by-node rollout with a dry-run diff meant no reboots and no surprises.
- TLS verification was never disabled to make the alert go away.

## What went poorly
- The dependency between the two parts was known, but the deploy order didn't account for it.

## Action items
- [x] Documented in ADR 0006
- [ ] When an aggregated API (metrics, custom metrics) depends on node-level changes, ship the node change **first**, or both together