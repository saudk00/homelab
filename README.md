# homelab

Production-grade Kubernetes platform on bare metal. Built on Talos Linux, managed entirely through GitOps, with a highly available control plane, replicated storage, full observability, enforced admission policy, and vulnerability scanning.

Every node, every app, and every config lives in this repo. If every machine died tomorrow, the whole platform can be rebuilt from Git.

> **Status:** live since 2026-11-29 · 5 nodes · ~100 pods · 14 Argo CD apps · every change shipped through PR + CI

## Architecture

### Network

```mermaid
%%{init: {'theme': 'dark'}}%%
flowchart TB
    internet(["Internet<br/>GitHub · Telegram · DoH · registries"])
    gw["Cox gateway · 192.168.0.1<br/>NAT · no port forwards<br/>inbound IPv6 blocked"]
    sw["TL-SG108E<br/>8-port gigabit switch"]
    orion["orion · admin workstation<br/>kubectl · talosctl · sops · helm"]
    clients["LAN clients<br/>phones · laptops · TVs"]

    subgraph CL["Talos cluster · Talos 1.14 · Kubernetes 1.37"]
        direction TB
        vip{{"API VIP · 192.168.0.200:6443<br/>floats across control planes"}}
        subgraph CP["Control plane · HA, schedulable"]
            direction LR
            n1["node-1 · .201<br/>i7-7700T · 16GB<br/>etcd · API server"]
            n2["node-2 · .202<br/>i5-7500T · 8GB<br/>etcd · API server"]
            n3["node-3 · .203<br/>i5-7500T · 8GB<br/>etcd · API server"]
        end
        subgraph WK["Workers"]
            direction LR
            n4["node-4 · .204<br/>i5-7500T · 8GB"]
            n5["node-5 · .205<br/>i5-7500T · 8GB"]
        end
        lb["LoadBalancer pool · .240–.250<br/>Cilium L2 announcements"]
        blocky["Blocky DNS · .241"]
    end

    internet <--> gw
    gw --- sw
    sw --- orion
    sw --- clients
    sw --- CP
    sw --- WK
    orion -- "kubectl" --> vip
    vip --> CP
    lb --> blocky
    clients -. "planned: router DNS" .-> blocky

    classDef ext fill:#161b22,stroke:#8b949e,color:#f0f6fc
    classDef netgear fill:#334155,stroke:#94a3b8,color:#f1f5f9
    classDef workstation fill:#312e81,stroke:#818cf8,color:#e0e7ff
    classDef cp fill:#1e3a8a,stroke:#60a5fa,color:#dbeafe
    classDef worker fill:#14532d,stroke:#4ade80,color:#dcfce7
    classDef vipc fill:#78350f,stroke:#fbbf24,color:#fef3c7
    classDef cilium fill:#4c1d95,stroke:#c084fc,color:#f3e8ff
    classDef app fill:#831843,stroke:#f472b6,color:#fce7f3

    class internet ext
    class gw,sw,clients netgear
    class orion workstation
    class n1,n2,n3 cp
    class n4,n5 worker
    class vip vipc
    class lb cilium
    class blocky app

    style CL fill:#0f172a,stroke:#818cf8,stroke-width:2px,color:#c7d2fe
    style CP fill:#172554,stroke:#3b82f6,color:#bfdbfe
    style WK fill:#052e16,stroke:#22c55e,color:#bbf7d0
```

### Platform

```mermaid
%%{init: {'theme': 'dark'}}%%
flowchart TB
    subgraph GITOPS["GitOps"]
        direction LR
        gh["GitHub · main"] --> argo["Argo CD<br/>app-of-apps"]
        argo --- appsets["ApplicationSets<br/>infrastructure/* · apps/*"]
        argo --- ksops["KSOPS<br/>decrypts SOPS + age"]
    end

    subgraph ADM["Admission + security"]
        direction LR
        k1["disallow-latest-tag<br/>Enforce"]
        k2["require-resources<br/>Enforce"]
        k3["pod-security<br/>Audit"]
        trivy["Trivy Operator<br/>image + config scans"]
    end

    subgraph NET["Networking"]
        direction LR
        cil["Cilium<br/>eBPF · no kube-proxy"]
        l2["L2 announcements<br/>LB IPs .240–.250"]
        hub["Hubble<br/>flow visibility"]
    end

    subgraph STO["Storage"]
        direction LR
        lh["Longhorn<br/>2 replicas per volume"]
        cnpg["CloudNativePG<br/>Postgres operator"]
    end

    subgraph APPS["Apps"]
        direction LR
        blocky["Blocky DNS · .241<br/>2 replicas · PDB"]
        planned["labstat · Homepage<br/>planned"]
    end

    GITOPS --> ADM --> NET --> STO --> APPS

    classDef github fill:#161b22,stroke:#8b949e,color:#f0f6fc
    classDef gitops fill:#7c2d12,stroke:#fb923c,color:#ffedd5
    classDef enforce fill:#7f1d1d,stroke:#f87171,color:#fee2e2
    classDef audit fill:#713f12,stroke:#facc15,color:#fef9c3
    classDef cilium fill:#4c1d95,stroke:#c084fc,color:#f3e8ff
    classDef storage fill:#78350f,stroke:#fbbf24,color:#fef3c7
    classDef app fill:#831843,stroke:#f472b6,color:#fce7f3
    classDef planned fill:#0d1117,stroke:#6b7280,stroke-dasharray:5 5,color:#9ca3af

    class gh github
    class argo,appsets,ksops gitops
    class k1,k2,trivy enforce
    class k3 audit
    class cil,l2,hub cilium
    class lh,cnpg storage
    class blocky app
    class planned planned

    style GITOPS fill:#1c0f05,stroke:#fb923c,stroke-width:2px,color:#fed7aa
    style ADM fill:#1c0808,stroke:#f87171,stroke-width:2px,color:#fecaca
    style NET fill:#160a26,stroke:#c084fc,stroke-width:2px,color:#e9d5ff
    style STO fill:#1c1404,stroke:#fbbf24,stroke-width:2px,color:#fde68a
    style APPS fill:#1c0611,stroke:#f472b6,stroke-width:2px,color:#fbcfe8
```

### Observability

```mermaid
%%{init: {'theme': 'dark'}}%%
flowchart TB
    subgraph SRC["Sources"]
        direction LR
        pods["Pod logs<br/>every container"]
        ne["node-exporter<br/>all 5 nodes"]
        ksm["kube-state-metrics"]
        etcd["etcd · :2381<br/>static scrape"]
        sm["ServiceMonitors<br/>Blocky · Trivy · CNPG"]
    end

    alloy["Alloy · DaemonSet"]
    loki["Loki · 7-day logs"]
    prom["Prometheus · 15-day metrics"]
    graf["Grafana<br/>dashboards + log search"]
    am["Alertmanager"]
    tg["Telegram · astro-bot"]

    pods --> alloy --> loki --> graf
    ne --> prom
    ksm --> prom
    etcd --> prom
    sm --> prom
    prom --> graf
    prom --> am --> tg

    classDef src fill:#1e293b,stroke:#94a3b8,color:#e2e8f0
    classDef logs fill:#164e63,stroke:#22d3ee,color:#cffafe
    classDef metrics fill:#064e3b,stroke:#34d399,color:#d1fae5
    classDef viz fill:#7c2d12,stroke:#fb923c,color:#ffedd5
    classDef alert fill:#7f1d1d,stroke:#f87171,color:#fee2e2
    classDef telegram fill:#0c4a6e,stroke:#38bdf8,color:#e0f2fe

    class pods,ne,ksm,etcd,sm src
    class alloy,loki logs
    class prom metrics
    class graf viz
    class am alert
    class tg telegram

    style SRC fill:#0f172a,stroke:#64748b,stroke-width:2px,color:#cbd5e1
```

### How a change ships

```mermaid
%%{init: {'theme': 'dark'}}%%
flowchart TB
    edit["1 · Branch + edit on orion<br/>./scripts/validate.sh"] --> pr["2 · Pull request"]
    pr --> ci["3 · GitHub Actions CI<br/>render every app + kubeconform"]
    ci --> merge["4 · Squash merge to main"]
    merge --> argo["5 · Argo CD syncs<br/>Helm + Kustomize + SOPS"]
    argo --> kyv{"6 · Kyverno admission"}
    kyv -- "pass" --> run["7 · Running<br/>Cilium network · Longhorn disk"]
    kyv -- "fail" --> rej["Rejected<br/>fix and re-PR"]
    run --> mon["8 · Watched by<br/>Prometheus + Loki"]

    classDef ws fill:#312e81,stroke:#818cf8,color:#e0e7ff
    classDef github fill:#161b22,stroke:#8b949e,color:#f0f6fc
    classDef gitops fill:#7c2d12,stroke:#fb923c,color:#ffedd5
    classDef policy fill:#7f1d1d,stroke:#f87171,color:#fee2e2
    classDef ok fill:#14532d,stroke:#4ade80,color:#dcfce7
    classDef bad fill:#991b1b,stroke:#f87171,color:#ffffff
    classDef observ fill:#064e3b,stroke:#34d399,color:#d1fae5

    class edit ws
    class pr,ci,merge github
    class argo gitops
    class kyv policy
    class run ok
    class rej bad
    class mon observ
```

### Detailed diagram

Everything on one page, including planned pieces. **Click it to open full size and zoom in.**

[![Detailed architecture](docs/architecture.drawio.svg)](docs/architecture.drawio.svg)

Editable in draw.io or VS Code with the Draw.io Integration extension.

## Design principles

- **No SSH anywhere.** Talos is immutable and API-only. Nodes are managed with `talosctl` over mTLS.
- **Git is the source of truth.** Argo CD syncs everything from this repo. Only the bootstrap is applied by hand.
- **Secrets are encrypted in Git** with SOPS + age, decrypted in-cluster by KSOPS. The private key never touches the repo.
- **Highly available by default.** 3 control planes keep etcd quorum through a node failure. Critical apps run multiple replicas spread across nodes.
- **Every change is validated.** CI renders every app and validates it against Kubernetes and CRD schemas before merge.
- **Policy before enforcement.** Kyverno policies start in Audit, get fixed to zero violations, then graduate to Enforce.
- **Sized from real data.** Every container has requests and limits sized from live `kubectl top` metrics, and the cluster refuses anything without them.

## Hardware

| Machine | Role | CPU | RAM | Storage |
|---|---|---|---|---|
| node-1 | Control plane | i7-7700T | 16GB DDR4 | 256GB NVMe |
| node-2 | Control plane | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-3 | Control plane | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-4 | Worker | i5-7500T | 8GB DDR4 | 256GB NVMe |
| node-5 | Worker | i5-7500T | 8GB DDR4 | 256GB NVMe |
| orion | Admin workstation | Ryzen 9 · RTX 5080 | 128GB DDR5 | 4TB NVMe |
| Raspberry Pi 5 | Edge: VPN, uptime *(planned)* | Cortex-A76 | — | — |

Cluster nodes are Lenovo ThinkCentre M910q mini PCs in a DeskPi RackMate T1 10" rack, wired to a TL-SG108E gigabit switch.

## Platform stack

| Layer | Tool | Status |
|---|---|---|
| OS | Talos Linux 1.14 | Immutable, API-managed, no SSH |
| Kubernetes | 1.37 | 3 control planes behind a floating VIP |
| Networking | Cilium + Hubble | eBPF, kube-proxy replacement, L2 LoadBalancer IPs |
| GitOps | Argo CD + ApplicationSets | Every folder under `kubernetes/` becomes an app |
| Secrets | SOPS + age + KSOPS | Encrypted in Git, decrypted at sync time |
| Storage | Longhorn | 2 replicas per volume across nodes |
| Database | CloudNativePG | Operator installed, ready for workloads |
| Metrics | Prometheus + metrics-server | 15-day retention, `kubectl top`, etcd scraped directly |
| Alerting | Alertmanager → Telegram | Pages a phone, resolves automatically |
| Dashboards | Grafana | Metrics and logs in one place |
| Logs | Loki + Alloy | 7-day cluster-wide log aggregation |
| Policy | Kyverno | `disallow-latest-tag` + `require-resources` enforced, pod security in audit |
| Vulnerabilities | Trivy Operator | Continuous image and config scanning |
| Certificates | kubelet-serving-cert-approver | Real kubelet TLS, no `--kubelet-insecure-tls` |
| DNS / ad blocking | Blocky | 2 replicas on a LAN LoadBalancer IP |
| CI | GitHub Actions + kubeconform | Every app rendered and validated on every PR |
| Dependencies | Renovate | Config in repo, app install pending |

## Repository structure

```
homelab/
├── .github/workflows/          # CI: manifest validation
├── docs/
│   ├── adr/                    # Architecture decision records
│   ├── postmortems/            # Incident write-ups
│   ├── architecture.drawio.svg # Editable architecture diagram
│   ├── bootstrap.md            # Bare metal to GitOps runbook
│   └── network.md              # IP plan
├── kubernetes/
│   ├── bootstrap/              # Root app, ApplicationSets, repo credentials
│   ├── infrastructure/         # Platform: Cilium, Argo CD, Longhorn, monitoring, policy
│   └── apps/                   # Workloads: Blocky
├── scripts/validate.sh         # Renders and validates every app (local + CI)
├── talos/
│   ├── talconfig.yaml          # Cluster definition: nodes, IPs, extensions
│   ├── talsecret.sops.yaml     # Encrypted cluster secrets
│   └── patches/                # Talos machine config patches
├── .sops.yaml                  # Encryption rules (public key only)
└── renovate.json
```

## Docs

- [Bootstrap runbook](docs/bootstrap.md): bare metal to fully GitOps-managed
- [Network](docs/network.md): IP plan, VIP, LoadBalancer pool, IPv6
- [Architecture decisions](docs/adr): why things are the way they are
- [Postmortems](docs/postmortems): what broke, why, and what changed

## Roadmap

**Done**
- [x] SOPS + age encryption, CI validation on every PR
- [x] Talos installed on 5 nodes, cluster bootstrapped (2026-11-29)
- [x] Cilium with L2 LoadBalancer IPs, Argo CD app-of-apps with KSOPS
- [x] Longhorn, CloudNativePG operator
- [x] Prometheus, Grafana, Loki, Alloy, etcd monitoring
- [x] Alertmanager → Telegram
- [x] metrics-server with real kubelet serving certificates
- [x] Resource requests and limits on every workload, sized from live metrics
- [x] Kyverno `disallow-latest-tag` and `require-resources` enforced
- [x] Blocky in-cluster DNS ad blocking

**Next**
- [ ] ServiceMonitors for every platform component
- [ ] Renovate app installed, Talos and Kubernetes versions tracked
- [ ] Pod security and default-deny NetworkPolicies enforced
- [ ] Longhorn + etcd backups to Backblaze B2, with a tested restore
- [ ] Raspberry Pi 5: Tailscale, Uptime Kuma
- [ ] Domain, cert-manager, and Cloudflare Tunnel
- [ ] Go service with signed images and OpenTelemetry tracing
- [ ] Resume site with live cluster stats
- [ ] Argo Rollouts canary deployments, SLOs and error budgets
- [ ] Chaos engineering with Chaos Mesh