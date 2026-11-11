# 0003: Blocky for in-cluster DNS ad blocking

**Status:** Accepted

## Context
Network-wide ad blocking is a core requirement. Pi-hole on the Raspberry Pi is the primary, with a second ad blocker in-cluster for redundancy. AdGuard Home was the first candidate.

## Decision
Use Blocky in-cluster instead of AdGuard Home.

## Consequences
- Blocky is configured entirely from one file in Git. AdGuard rewrites its own config from its web UI, which fights GitOps.
- Blocky is stateless, so it runs as 2 replicas spread across nodes with a PodDisruptionBudget.
- Native Prometheus metrics feed straight into Grafana.
- No web UI in-cluster; Pi-hole on the Pi provides the UI.
- Nodes use public DNS directly, never Blocky, to avoid a circular dependency on in-cluster DNS.