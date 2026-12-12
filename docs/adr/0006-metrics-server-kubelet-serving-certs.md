# 0006: metrics-server with real kubelet serving certificates

**Status:** Accepted · 2026-12-07

## Context
metrics-server needs to scrape every kubelet over TLS. By default, Talos kubelets serve a self-signed certificate that the cluster CA never signed, so metrics-server can't verify them. The common shortcut is `--kubelet-insecure-tls`, which turns off certificate checking for every node.

## Decision
- Enable `rotate-server-certificates` on every kubelet through a Talos machine config patch. Kubelets then request serving certs from the cluster CA through CSRs.
- Run kubelet-serving-cert-approver to approve those CSRs automatically, but only for real nodes.
- Run metrics-server with full TLS verification: 2 replicas and a PDB.

## Consequences
- `kubectl top` and HPA work without disabling TLS anywhere.
- Kubelet certs rotate automatically.
- If the approver is down, new and rotated kubelet certs stay Pending, so `kubectl logs` and `exec` on that node break until it recovers.
- Rollout lesson: deploying the metrics APIService before the kubelets could serve valid certs triggered `KubeAggregatedAPIDown` for about 10 minutes. See the postmortem.