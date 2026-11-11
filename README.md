# homelab

Production-grade Kubernetes platform on bare metal. Built on Talos Linux, managed entirely through GitOps, with a highly available control plane, replicated storage, full observability, policy enforcement, and vulnerability scanning.

Every node, every app, and every config lives in this repo. If every machine died tomorrow, the whole platform can be rebuilt from Git.

## Architecture

```mermaid
flowchart TB
    subgraph internet["Internet"]
        gh["GitHub<br/>saudk00/homelab"]
        mac["MacBook<br/>remote admin"]
    end

    subgraph home["Home network 192.168.0.0/24"]
        router["Router .1"]
        switch["TL-SG108E switch"]

        subgraph edge["Edge (always on)"]
            pi["Raspberry Pi 5 .210<br/>Pi-hole · Tailscale · Uptime Kuma"]
        end

        subgraph desk["Workstation"]
            orion["orion<br/>Ryzen 9 · RTX 5080<br/>talosctl · kubectl · Ollama"]
        end

        subgraph cluster["Talos Kubernetes cluster · API VIP .200"]
            subgraph cp["Control plane (HA, schedulable)"]
                n1["node-1 .201<br/>i7-7700T · 16GB"]
                n2["node-2 .202<br/>i5-7500T · 8GB"]
                n3["node-3 .203<br/>i5-7500T · 8GB"]
            end
            subgraph wk["Workers"]
                n4["node-4 .204<br/>i5-7500T · 8GB"]
                n5["node-5 .205<br/>i5-7500T · 8GB"]
            end
            blocky["Blocky DNS .241<br/>2 replicas"]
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
    cluster -- "AI inference" --> orion
```

## Design principles

- **No SSH anywhere.** Talos is immutable and API-only. Nodes are managed with `talosctl` over mTLS.
- **Git is the source of truth.** Argo CD syncs everything from this repo. Only the bootstrap is applied by hand.
- **Secrets are encrypted in Git** with SOPS + age, decrypted in-cluster by KSOPS. The private key never touches the repo.
- **Highly available by default.** 3 control planes keep etcd quorum through a node failure. Critical apps run multiple replicas spread across nodes.
- **Every change is validated.** CI renders every app and validates it against Kubernetes and CRD schemas before merge.
- **Policy before enforcement.** Kyverno policies run in Audit mode first, then graduate to Enforce once violations are fixed.

## Hardware

| Machine | Role | CPU | RAM | Storage |
|---|---|---|---|---|
| node-1 | Control plane | i7-7700T | 16GB DDR4 | 256GB NVMe |
| node-2 | Control plane | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-3 | Control plane | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-4 | Worker | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-5 | Worker | i5-7500T | 8GB DDR4 | 256GB NVMe |
| Raspberry Pi 5 | Edge: DNS, VPN, uptime | Cortex-A76 | 2GB | microSD |
| orion | Admin workstation + GPU inference | Ryzen 9 | 128GB DDR5 | 4TB NVMe |

Cluster nodes are Lenovo ThinkCentre M910q mini PCs in a DeskPi RackMate T1 10" rack.

## Platform stack

| Layer | Tool | Purpose |
|---|---|---|
| OS | Talos Linux 1.14 | Immutable, API-managed Kubernetes OS |
| Kubernetes | 1.37 | 3 control planes behind a floating VIP |
| Networking | Cilium + Hubble | eBPF networking, kube-proxy replacement, L2 load balancer IPs |
| GitOps | Argo CD + ApplicationSets | Every folder under `kubernetes/` becomes an app automatically |
| Secrets | SOPS + age + KSOPS | Encrypted in Git, decrypted at sync time |
| Storage | Longhorn | Replicated block storage across nodes |
| Database | CloudNativePG | HA Postgres operator |
| Metrics | Prometheus + Alertmanager | Metrics collection and alerting |
| Dashboards | Grafana | Metrics and logs in one place |
| Logs | Loki + Alloy | Cluster-wide log aggregation |
| Policy | Kyverno | Admission control, audit-first rollout |
| Vulnerabilities | Trivy Operator | Continuous image scanning |
| DNS / ad blocking | Blocky + Pi-hole | 3 ad-blocking DNS servers, cluster and edge |
| CI | GitHub Actions + kubeconform | Manifest validation on every PR |
| Dependencies | Renovate | Automated version update PRs |

## Repository structure

```
homelab/
├── .github/workflows/      # CI: manifest validation
├── docs/
│   ├── adr/                # Architecture decision records
│   ├── bootstrap.md        # Bare metal to GitOps runbook
│   └── network.md          # IP plan
├── kubernetes/
│   ├── bootstrap/          # Root app, ApplicationSets, repo credentials
│   ├── infrastructure/     # Platform: Cilium, Argo CD, Longhorn, monitoring, policy
│   └── apps/               # Workloads: Blocky
├── scripts/validate.sh     # Renders and validates every app (local + CI)
├── talos/
│   ├── talconfig.yaml      # Cluster definition: nodes, IPs, extensions
│   ├── talsecret.sops.yaml # Encrypted cluster secrets
│   └── patches/            # Talos machine config patches
├── .sops.yaml              # Encryption rules (public key only)
└── renovate.json
```

## Docs

- [Bootstrap runbook](docs/bootstrap.md): bare metal to fully GitOps-managed
- [Network](docs/network.md): IP plan
- [Architecture decisions](docs/adr): why things are the way they are

## Roadmap

- [x] SOPS + age encryption
- [x] Talos 1.14 machine configs, generated and validated
- [x] Cilium networking with L2 load balancer IPs
- [x] Argo CD app-of-apps with KSOPS secret decryption
- [x] Longhorn storage
- [x] Prometheus, Grafana, Alertmanager, Loki, Alloy
- [x] Blocky in-cluster DNS ad blocking
- [x] Kyverno (audit mode) + Trivy Operator
- [x] CloudNativePG operator
- [x] CI validation + Renovate
- [ ] Install Talos on hardware and bootstrap the cluster
- [ ] Raspberry Pi 5: Pi-hole, Tailscale, Uptime Kuma
- [ ] Domain, cert-manager, and Cloudflare Tunnel
- [ ] Resume site with live cluster stats
- [ ] Velero backups to Backblaze B2
- [ ] Graduate Kyverno policies to Enforce
- [ ] Go service with signed images and OpenTelemetry tracing
- [ ] Argo Rollouts canary deployments
- [ ] SLOs and error budgets
- [ ] Chaos engineering with Chaos Mesh