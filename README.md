# homelab

My home Kubernetes cluster: five Lenovo mini PCs running Talos Linux, managed with Argo CD. Cilium for networking, Longhorn for storage, Prometheus, Grafana and Loki for monitoring, Kyverno for policy.

Everything that runs on the cluster is defined in this repo, so the whole thing can be rebuilt from Git.

Running since November 29, 2026.

## Architecture

### Network

![network](docs/diagrams/network.png)

<sub>Source: [docs/diagrams/network.mmd](docs/diagrams/network.mmd)</sub>

### Platform

![platform](docs/diagrams/platform.png)

<sub>Source: [docs/diagrams/platform.mmd](docs/diagrams/platform.mmd)</sub>

### Observability

![observability](docs/diagrams/observability.png)

<sub>Source: [docs/diagrams/observability.mmd](docs/diagrams/observability.mmd)</sub>

### How a change ships

![change-flow](docs/diagrams/change-flow.png)

<sub>Source: [docs/diagrams/change-flow.mmd](docs/diagrams/change-flow.mmd)</sub>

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
| orion | Admin workstation | Ryzen 9, RTX 5080 | 128GB DDR5 | 4TB NVMe |
| Raspberry Pi 5 | Edge: VPN, uptime *(planned)* | Cortex-A76 | - | - |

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
| Alerting | Alertmanager to Telegram | Pages a phone, resolves automatically |
| Dashboards | Grafana | Metrics and logs in one place |
| Logs | Loki + Alloy | 7-day cluster-wide log aggregation |
| Policy | Kyverno 1.20, Talos PSA | `disallow-latest-tag` + `require-resources` as ValidatingPolicy (Deny); Pod Security `restricted` enforced on every namespace except monitoring and longhorn-system ([ADR 0012](docs/adr/0012-pod-security-restricted.md)) |
| Vulnerabilities | Trivy Operator | Continuous image and config scanning |
| Certificates | kubelet-serving-cert-approver | Real kubelet TLS, no `--kubelet-insecure-tls` |
| DNS / ad blocking | Blocky | 2 replicas on a LAN LoadBalancer IP |
| CI | GitHub Actions + kubeconform | Every app rendered and validated on every PR |
| Dependencies | Renovate | Config in repo, app install pending |

## Repository structure

```
homelab/
├── .github/workflows/          # CI: manifest, policy and Talos validation
├── docs/
│   ├── adr/                    # Architecture decision records
│   ├── diagrams/               # Mermaid sources + rendered PNGs
│   ├── postmortems/            # Incident write-ups
│   ├── runbooks/               # Talos and Kubernetes upgrades
│   ├── architecture.drawio.svg # Editable architecture diagram
│   ├── bootstrap.md            # Bare metal to GitOps runbook
│   └── network.md              # IP plan
├── kubernetes/
│   ├── bootstrap/              # Root app and ApplicationSets
│   ├── infrastructure/         # Platform: Cilium, Argo CD, Longhorn, monitoring, policy
│   └── apps/                   # Workloads: Blocky
├── scripts/                    # validate.sh, validate-talos.sh, talos-apply.sh, render-diagrams.sh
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
- [x] Alertmanager to Telegram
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
