# 0007: Scrape etcd with a static Prometheus config

**Status:** Accepted (2026-11-29)

## Context
kube-prometheus-stack finds etcd through a headless Service, plus a ServiceMonitor that selects etcd pods. On Talos, etcd runs as a host service, not a pod, so the selector matches nothing and the etcd dashboards stay empty.

The next fix, hand-writing the Endpoints through the chart's `kubeEtcd.endpoints`, also failed silently. Argo CD excludes Endpoints and EndpointSlice by default, so it reported Synced while never applying them.

## Decision
- Disable the chart's kubeEtcd Service and ServiceMonitor.
- Add an `additionalScrapeConfigs` job that scrapes the 3 control planes directly on `:2381`.
- Expose etcd metrics on that port through a Talos patch (`listen-metrics-urls`).

## Consequences
- etcd health, leader changes and disk latency are all visible, and the alerts work.
- Node IPs are hard-coded in the scrape config, so it must be updated if control planes change. That's acceptable given static IPs.
- Lesson: "Synced" in Argo CD does not mean "applied" for excluded resource kinds. See the postmortem.