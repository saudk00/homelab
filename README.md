# homelab

Production-grade Kubernetes platform on bare metal. Built on Talos Linux, managed entirely through GitOps, with a highly available control plane, replicated storage, full observability, enforced admission policy, and vulnerability scanning.

Every node, every app, and every config lives in this repo. If every machine died tomorrow, the whole platform can be rebuilt from Git.

> **Status:** live since 2026-11-29 · 5 nodes · ~100 pods · 14 Argo CD apps · every change shipped through PR + CI

## Architecture

```mermaid
flowchart TB
    subgraph EXT["Internet"]
        direction LR
        gh["GitHub<br/>saudk00/homelab<br/>CI: kubeconform"]
        tg["Telegram<br/>astro-bot alerts"]
        doh["DoH upstreams"]
        b2["Backblaze B2<br/>off-site backups"]
        cf["Cloudflare Tunnel<br/>+ cert-manager"]
    end

    subgraph LAN["Home LAN · 192.168.0.0/24 · no port forwards"]
        gw["Cox gateway .1<br/>NAT · inbound IPv6 blocked"]
        sw["TL-SG108E switch"]
        orion["orion · workstation<br/>kubectl · talosctl · sops"]
        pi["Raspberry Pi 5 .210<br/>Tailscale · Uptime Kuma"]

        subgraph CL["Talos 1.14 · Kubernetes 1.37 · API VIP .200"]
            subgraph CP["Control plane · HA, schedulable"]
                direction LR
                n1["node-1 .201<br/>i7-7700T · 16GB"]
                n2["node-2 .202<br/>i5-7500T · 8GB"]
                n3["node-3 .203<br/>i5-7500T · 8GB"]
            end
            subgraph WK["Workers"]
                direction LR
                n4["node-4 .204<br/>i5-7500T · 8GB"]
                n5["node-5 .205<br/>i5-7500T · 8GB"]
            end
            subgraph PLAT["Platform"]
                direction LR
                argo["Argo CD<br/>app-of-apps · KSOPS"]
                kyv["Kyverno · Trivy<br/>admission · scans"]
                cil["Cilium<br/>eBPF · LB .240–.250"]
                lh["Longhorn<br/>2 replicas"]
                obs["Prometheus · Grafana<br/>Loki · Alloy"]
            end
            blocky["Blocky DNS .241<br/>ad blocking · 2 replicas"]
        end
    end

    gw --- sw
    sw --- orion
    sw --- CL
    orion -- "git push · PR" --> gh
    gh -- "Argo CD pulls main" --> argo
    orion -- "kubectl · talosctl" --> CP
    obs -- "alerts" --> tg
    blocky -- "DoH" --> doh
    lh -. "planned" .-> b2
    cf -. "planned" .-> CL
    pi -. "planned" .-> CL

    classDef github fill:#24292f,stroke:#24292f,color:#ffffff
    classDef telegram fill:#229ed9,stroke:#1a7fb0,color:#ffffff
    classDef dns fill:#99f6e4,stroke:#0d9488,color:#134e4a
    classDef netgear fill:#cbd5e1,stroke:#475569,color:#0f172a
    classDef workstation fill:#c7d2fe,stroke:#4f46e5,color:#312e81
    classDef cp fill:#93c5fd,stroke:#1d4ed8,color:#1e3a8a
    classDef worker fill:#86efac,stroke:#15803d,color:#14532d
    classDef gitops fill:#fdba74,stroke:#ea580c,color:#7c2d12
    classDef policy fill:#fca5a5,stroke:#dc2626,color:#7f1d1d
    classDef cilium fill:#d8b4fe,stroke:#9333ea,color:#3b0764
    classDef storage fill:#fcd34d,stroke:#d97706,color:#78350f
    classDef observ fill:#6ee7b7,stroke:#059669,color:#064e3b
    classDef app fill:#f9a8d4,stroke:#db2777,color:#831843
    classDef planned fill:#f8fafc,stroke:#94a3b8,stroke-dasharray:5 5,color:#64748b

    class gh github
    class tg telegram
    class doh dns
    class gw,sw netgear
    class orion workstation
    class n1,n2,n3 cp
    class n4,n5 worker
    class argo gitops
    class kyv policy
    class cil cilium
    class lh storage
    class obs observ
    class blocky app
    class b2,cf,pi planned

    style EXT fill:#e0f2fe,stroke:#0284c7,stroke-width:2px,color:#0c4a6e
    style LAN fill:#f1f5f9,stroke:#64748b,stroke-width:2px,color:#0f172a
    style CL fill:#eef2ff,stroke:#4f46e5,stroke-width:2px,color:#312e81
    style CP fill:#dbeafe,stroke:#3b82f6,color:#1e3a8a
    style WK fill:#dcfce7,stroke:#22c55e,color:#14532d
    style PLAT fill:#faf5ff,stroke:#a855f7,color:#581c87

    linkStyle 3 stroke:#24292f,stroke-width:2px
    linkStyle 4 stroke:#ea580c,stroke-width:2px
    linkStyle 5 stroke:#4f46e5,stroke-width:2px
    linkStyle 6 stroke:#229ed9,stroke-width:2px
    linkStyle 7 stroke:#0d9488,stroke-width:2px
```

Solid = running · dashed = planned

### Detailed diagram

![Detailed architecture](docs/architecture.drawio.svg)

Editable in draw.io or VS Code with the Draw.io Integration extension.

### How a change ships

```mermaid
flowchart LR
    edit["Branch + edit<br/>on orion"] --> pr["Pull request"]
    pr --> ci["CI<br/>render + kubeconform"]
    ci --> merge["Squash merge<br/>to main"]
    merge --> argo["Argo CD<br/>Helm + Kustomize + SOPS"]
    argo --> kyv{"Kyverno<br/>admission"}
    kyv -- "pass" --> run["Running"]
    kyv -- "fail" --> rej["Rejected"]
    run --> mon["Prometheus + Loki"]
    mon --> tg["Telegram alert"]

    classDef ws fill:#c7d2fe,stroke:#4f46e5,color:#312e81
    classDef github fill:#24292f,stroke:#24292f,color:#ffffff
    classDef gitops fill:#fdba74,stroke:#ea580c,color:#7c2d12
    classDef policy fill:#fca5a5,stroke:#dc2626,color:#7f1d1d
    classDef ok fill:#86efac,stroke:#15803d,color:#14532d
    classDef bad fill:#dc2626,stroke:#7f1d1d,color:#ffffff
    classDef observ fill:#6ee7b7,stroke:#059669,color:#064e3b
    classDef telegram fill:#229ed9,stroke:#1a7fb0,color:#ffffff

    class edit ws
    class pr,ci,merge github
    class argo gitops
    class kyv policy
    class run ok
    class rej bad
    class mon observ
    class tg telegram

    linkStyle 6 stroke:#15803d,stroke-width:2px
    linkStyle 7 stroke:#dc2626,stroke-width:2px
```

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