# homelab

Production-grade Kubernetes platform running on bare metal at home. Built on Talos Linux, managed entirely through GitOps, with high-availability control plane, replicated storage, full observability, policy enforcement, and off-site disaster recovery.

Every node, every app, and every config lives in this repo. If every machine died tomorrow, the whole platform can be rebuilt from Git.

## Architecture

```mermaid
flowchart TB
    subgraph internet["Internet"]
        gh["GitHub<br/>saudk00/homelab"]
        cf["Cloudflare<br/>Tunnel + DNS"]
        b2["Backblaze B2<br/>off-site backups"]
        mac["MacBook<br/>remote admin"]
    end

    subgraph home["Home network"]
        router["ISP router"]
        switch["TL-SG108E managed switch"]

        subgraph edge["Edge (always on)"]
            pi["Raspberry Pi 5<br/>Pi-hole · Tailscale · Uptime Kuma"]
        end

        subgraph desk["Workstation"]
            orion["orion<br/>Ryzen 9950X3D · RTX 5080<br/>talosctl · kubectl · k9s · Ollama"]
        end

        subgraph cluster["Talos Kubernetes cluster"]
            subgraph cp["Control plane (HA, schedulable)"]
                n1["node-1<br/>i7-7700T · 16GB"]
                n2["node-2<br/>i5-7500T · 8GB"]
                n3["node-3<br/>i5-7500T · 8GB"]
            end
            subgraph wk["Workers"]
                n4["node-4<br/>i5-7500T · 8GB"]
                n5["node-5<br/>i5-7500T · 8GB"]
            end
        end
    end

    router --- switch
    switch --- pi
    switch --- orion
    switch --- cluster
    mac -- "Tailscale" --> pi
    pi -- "subnet route" --> cluster
    orion -- "Talos + Kubernetes API" --> cluster
    gh -- "Argo CD pulls" --> cluster
    cf -- "outbound tunnel" --> cluster
    cluster -- "Velero" --> b2
    cluster -- "AI inference" --> orion
```

## Design principles

- **No SSH anywhere.** Talos is immutable and API-only. Nodes are managed with `talosctl` over mTLS.
- **Git is the source of truth.** Argo CD pulls every change from this repo. Nothing is applied by hand except the Argo CD bootstrap.
- **Secrets are encrypted in Git** with SOPS + age. The private key never touches the repo.
- **Highly available by default.** 3 control planes keep etcd quorum through a node failure. Critical apps run multiple replicas spread across nodes.
- **Zero open ports at home.** Public traffic enters through an outbound Cloudflare Tunnel. Admin access goes through Tailscale.
- **3-2-1 backups.** Replicated volumes in-cluster, snapshots off-site to Backblaze B2.

## Hardware

| Machine | Role | CPU | RAM | Storage |
|---|---|---|---|---|
| node-1 | Control plane | i7-7700T | 16GB DDR4 | 256GB NVMe |
| node-2 | Control plane | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-3 | Control plane | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-4 | Worker | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-5 | Worker | i5-7500T | 8GB DDR4 | 256GB NVMe |
| Raspberry Pi 5 | Edge: DNS, VPN, uptime | Cortex-A76 | 2GB | microSD |
| orion | Admin workstation + GPU inference | Ryzen 9 9950X3D | 128GB DDR5 | 4TB NVMe |

Cluster nodes are Lenovo ThinkCentre M910q mini PCs in a DeskPi RackMate T1 10" rack.

## Platform stack

| Layer | Tool | Purpose |
|---|---|---|
| OS | Talos Linux | Immutable, minimal, API-managed Kubernetes OS |
| Networking | Cilium + Hubble | eBPF networking, network policies, Gateway API, flow visibility |
| GitOps | Argo CD | Continuous sync of this repo to the cluster |
| Storage | Longhorn | Replicated block storage across nodes |
| Database | CloudNativePG | HA Postgres with automated failover |
| Certificates | cert-manager | Automated TLS via Let's Encrypt |
| Metrics | Prometheus + Alertmanager | Metrics collection and alerting |
| Dashboards | Grafana | Visualization for metrics, logs, and traces |
| Logs | Loki + Alloy | Centralized log aggregation |
| Policy | Kyverno | Admission control and policy enforcement |
| Vulnerabilities | Trivy Operator | Continuous image and config scanning |
| Backups | Velero | Cluster backups to Backblaze B2 |
| Ingress | Cloudflare Tunnel | Public access with zero open ports |
| Ad blocking | Pi-hole + AdGuard Home | Network-wide DNS ad blocking, 3 instances |
| CI | GitHub Actions + ARC | Self-hosted runners on the cluster |
| Dependencies | Renovate | Automated version update PRs |

## Node layout

| Node | Runs |
|---|---|
| node-1 | Control plane, etcd, Prometheus, Argo CD |
| node-2 | Control plane, etcd, Grafana, Alertmanager, cert-manager, Kyverno |
| node-3 | Control plane, etcd, Loki, Postgres primary, AdGuard replica |
| node-4 | Resume site, Homepage, cloudflared, Actions runners, AdGuard replica |
| node-5 | AI agents, Postgres replica, Velero, Trivy Operator |
| All nodes | Cilium, Longhorn, node-exporter, Alloy |
| Raspberry Pi 5 | Pi-hole (primary DNS), Tailscale subnet router, Uptime Kuma |
| orion | Ollama on RTX 5080 (external GPU service), cluster admin tooling |

Placement is enforced with node labels, affinity, and anti-affinity rules.

## Repository structure

```
homelab/
├── talos/                  # Talos machine configs (talhelper + SOPS)
│   └── patches/            # Per-node and cluster-wide config patches
├── kubernetes/
│   ├── bootstrap/          # Argo CD install, the only manual apply
│   ├── infrastructure/     # Cilium, Longhorn, monitoring, cert-manager, Kyverno, Velero
│   └── apps/               # Workloads: resume site, AdGuard, AI agents
├── ansible/                # Non-Talos hosts only: Raspberry Pi, orion
├── docs/
│   └── adr/                # Architecture decision records
├── .sops.yaml              # SOPS encryption rules (public key only)
└── README.md
```

## Roadmap

- [x] Repo reset for Talos migration
- [x] SOPS + age encryption
- [ ] Talos cluster secrets and machine configs
- [ ] Install Talos on all 5 nodes, bootstrap HA control plane
- [ ] Cilium networking
- [ ] Argo CD bootstrap (app-of-apps)
- [ ] Longhorn storage
- [ ] Prometheus, Grafana, Loki, Alertmanager
- [ ] Raspberry Pi 5: Pi-hole, Tailscale, Uptime Kuma
- [ ] AdGuard Home (in-cluster DNS redundancy)
- [ ] cert-manager + Cloudflare Tunnel
- [ ] Resume site with live cluster stats
- [ ] Kyverno + Trivy Operator
- [ ] Velero backups to Backblaze B2
- [ ] CloudNativePG
- [ ] Go microservice with signed images and OpenTelemetry tracing
- [ ] Argo Rollouts canary deployments
- [ ] SLOs and error budgets
- [ ] Chaos engineering with Chaos Mesh

## Decisions

Design choices are documented as ADRs in [`docs/adr`](docs/adr).
