<div align="center">

<img src="docs/assets/hero.gif" alt="Punch it" width="498">

# Orion

### Homelab Infrastructure

[![Talos](https://img.shields.io/badge/Talos-7c3aed?style=flat-square&logo=linux&logoColor=white&labelColor=0f0d17)](https://www.talos.dev) [![Kubernetes](https://img.shields.io/badge/Kubernetes-7c3aed?style=flat-square&logo=kubernetes&logoColor=white&labelColor=0f0d17)](https://kubernetes.io) [![Argo CD](https://img.shields.io/badge/Argo_CD-GitOps-7c3aed?style=flat-square&logo=argo&logoColor=white&labelColor=0f0d17)](https://argo-cd.readthedocs.io) [![Cilium](https://img.shields.io/badge/Cilium-eBPF-7c3aed?style=flat-square&logo=cilium&logoColor=white&labelColor=0f0d17)](https://cilium.io) [![SOPS](https://img.shields.io/badge/SOPS-age-7c3aed?style=flat-square&labelColor=0f0d17)](https://github.com/getsops/sops)

[![validate](https://github.com/saudk00/homelab/actions/workflows/validate.yaml/badge.svg)](https://github.com/saudk00/homelab/actions/workflows/validate.yaml) [![Renovate](https://img.shields.io/badge/Renovate-enabled-7c3aed?style=flat-square&logo=renovatebot&logoColor=white&labelColor=0f0d17)](https://github.com/saudk00/homelab/issues/50) [![Last commit](https://img.shields.io/github/last-commit/saudk00/homelab?style=flat-square&labelColor=0f0d17&color=7c3aed)](https://github.com/saudk00/homelab/commits/main)

Five Lenovo mini PCs running Talos Linux, managed entirely from Git with Argo CD.<br>
Cilium for networking, Longhorn for storage, Prometheus, Grafana and Loki for monitoring, Kyverno for policy.

The whole cluster can be rebuilt from this repo. Running since November 29, 2026.

**17 apps** deployed from Git · **default-deny** network policies on [10 namespaces](docs/adr/0015-default-deny-network-policies.md) · **86** Prometheus targets<br>
full rebuild from Git [drilled on 2026-12-20](docs/drills/2026-12-20-lab-cutover.md) · etcd and volume [restores tested](docs/runbooks) · every outage has a [postmortem](docs/postmortems)

</div>

---

<p align="center">
  <img src="docs/assets/rack.jpg" alt="The rack from the front: patch panel, switch and five ThinkCentre nodes" width="49%">
  <img src="docs/assets/rack-side.jpg" alt="The rack from the side" width="49%">
</p>

<p align="center"><sub>Five ThinkCentre M910q nodes, a patch panel and a TL-SG108E switch in a DeskPi RackMate T1.</sub></p>

---

## How It Works

Talos is installed once from `talos/`. Everything after that comes through Git: a pull request is validated by CI, squash-merged to a protected `main`, and reconciled onto the cluster by Argo CD. [How a change ships](#how-a-change-ships) shows the full path.

Argo CD runs two ApplicationSets from `kubernetes/bootstrap/`. Each one generates an Application per directory, so a new workload is a new folder.

---

## Architecture

### Network

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/network-dark.svg">
  <img src="docs/diagrams/network-light.svg" alt="Network: internet, Cox gateway, MikroTik hEX, switch, Talos cluster, Blocky and the Tailscale subnet router">
</picture>

<sub>The lab sits behind its own router on a shared house network. Nothing is port-forwarded: the lab-router pod dials out to Tailscale, and the hEX firewall drops the roommates' traffic.</sub>

### How a change ships

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/gitops-flow-dark.svg">
  <img src="docs/diagrams/gitops-flow-light.svg" alt="Change flow: pull request, GitHub Actions, main branch, Argo CD, admission, running apps, Telegram alerts">
</picture>

<sub>A change reaches the cluster only by merging to main. Rollback is a revert PR. Talos machine config is the one thing applied outside Argo CD.</sub>

---

## Running

Screenshots from the live cluster, taken 2026-12-25.

**Argo CD: 17 apps, all Synced and Healthy**

[![Argo CD applications](docs/assets/argocd.png)](docs/assets/argocd.png?raw=1)

**Hubble: Prometheus scraping every namespace, Alloy shipping logs to Loki**

[![Hubble service map of the monitoring namespace](docs/assets/hubble.png)](docs/assets/hubble.png?raw=1)

<sub>This is the traffic the monitoring network policy allows. Everything else is dropped ([ADR 0015](docs/adr/0015-default-deny-network-policies.md)).</sub>

**Grafana: node-1 over six hours**

[![Grafana node dashboard](docs/assets/grafana.png)](docs/assets/grafana.png?raw=1)

---

## Design Principles

- **No SSH anywhere.** Talos is immutable and API-only. Nodes are managed with `talosctl` over mTLS.
- **Git is the source of truth.** Argo CD syncs everything from this repo. Only the bootstrap is applied by hand.
- **Secrets are encrypted in Git** with SOPS + age, decrypted in-cluster by KSOPS. The private key never touches the repo.
- **Highly available by default.** 3 control planes keep etcd quorum through a node failure. Critical apps run multiple replicas spread across nodes.
- **Every change is validated.** CI renders every app and validates it against Kubernetes and CRD schemas before merge.
- **Policy is enforced, not suggested.** Kyverno denies untagged images and missing resources. Pod Security `restricted` is the default for every app namespace.
- **Network access is denied by default.** Each namespace has a Cilium policy listing the only traffic it may send and receive.
- **Backups are tested.** etcd and volumes go off-site nightly, and both restores have been drilled.
- **Incidents get written up.** Every outage has a postmortem with action items that are tracked to done.

---

## Hardware

| Machine | Role | CPU | RAM | Storage |
|---|---|---|---|---|
| node-1 | Control plane | i7-7700T | 16GB DDR4 | 256GB NVMe |
| node-2 | Control plane | i5-7500T | 16GB DDR4 | 256GB NVMe |
| node-3 | Control plane | i5-7500T | 16GB DDR4 | 256GB NVMe |
| node-4 | Worker | i5-7500T | 16GB DDR4 | 256GB NVMe |
| node-5 | Worker | i5-7500T | 16GB DDR4 | 256GB NVMe |
| MikroTik hEX | Router: NAT, firewall and DHCP for the lab subnet | - | - | - |

The cluster totals 20 cores and 80GB of RAM. Nodes are Lenovo ThinkCentre M910q mini PCs in a DeskPi RackMate T1 10" rack, wired to a TL-SG108E gigabit switch. The cluster is administered from a separate workstation with `talosctl`, `kubectl` and talhelper.

---

## Kubernetes Tech Stack

| Category | Components |
|---|---|
| OS | [Talos Linux](https://www.talos.dev) 1.14: immutable, API-managed, no SSH |
| Kubernetes | 1.37, 3 control planes behind a floating VIP |
| GitOps | [Argo CD](https://argo-cd.readthedocs.io) app-of-apps with ApplicationSets; every folder under `kubernetes/` becomes an app |
| Networking | [Cilium](https://cilium.io) (eBPF, kube-proxy replacement, L2 LoadBalancer IPs), default-deny network policies on every namespace except kube-system ([ADR 0015](docs/adr/0015-default-deny-network-policies.md)), Hubble |
| Secrets | [SOPS](https://github.com/getsops/sops) + age, decrypted at sync time by KSOPS |
| Storage | [Longhorn](https://longhorn.io) with 2 replicas per volume, [CloudNativePG](https://cloudnative-pg.io) operator |
| Backups | Longhorn volumes and encrypted etcd snapshots to Cloudflare R2 nightly, restores tested ([runbooks](docs/runbooks)) |
| Observability | [Prometheus](https://prometheus.io) and Alertmanager (Telegram), [Grafana](https://grafana.com), [Loki](https://grafana.com/oss/loki/) with Alloy, metrics-server |
| Policy | [Kyverno](https://kyverno.io) 1.20 ValidatingPolicies in Deny (`disallow-latest-tag`, `require-resources`); Pod Security `restricted` on every namespace except monitoring, longhorn-system and tailscale ([ADR 0012](docs/adr/0012-pod-security-restricted.md), [ADR 0014](docs/adr/0014-tailscale-operator-subnet-router.md)) |
| Security | [Trivy Operator](https://github.com/aquasecurity/trivy-operator) image and config scanning, kubelet serving certs approved in-cluster |
| DNS | [Blocky](https://0xerr0r.github.io/blocky/) ad-blocking DNS, 2 replicas on a LoadBalancer IP |
| Remote access | [Tailscale](https://tailscale.com) operator with an in-cluster subnet router; no ports opened, Blocky as DNS for tailnet devices |
| CI | GitHub Actions: kubeconform, Kyverno CLI and Talos config validation on every PR |
| Dependencies | [Renovate](https://docs.renovatebot.com): charts, images, Talos and Kubernetes versions; majors need approval |

---

## Repository Structure

```
homelab/
├── .github/workflows/          # CI: manifest, policy and Talos validation
├── docs/
│   ├── adr/                    # Architecture decision records
│   ├── assets/                 # Photos and screenshots used in this README
│   ├── diagrams/               # Architecture diagrams (SVG) and their source
│   ├── postmortems/            # Incident write-ups
│   ├── runbooks/               # Upgrades, Longhorn restore, etcd backup
│   ├── bootstrap.md            # Bare metal to GitOps runbook
│   └── network.md              # IP plan and node MACs
├── kubernetes/
│   ├── bootstrap/              # Root app and ApplicationSets
│   ├── infrastructure/         # Platform: Cilium, Argo CD, Longhorn, monitoring, policy, backups
│   └── apps/                   # Workloads: Blocky
├── network/hex/                # MikroTik hEX config export, drift check and restore notes
├── tailscale/                  # Tailnet policy file, tested on pull requests and applied on merge
├── scripts/                    # validate.sh, validate-talos.sh, talos-apply.sh, smoke-test.sh
├── talos/
│   ├── talconfig.yaml          # Cluster definition: nodes, IPs, extensions
│   ├── talsecret.sops.yaml     # Encrypted cluster secrets
│   └── patches/                # Talos machine config patches
├── .sops.yaml                  # Encryption rules (public key only)
└── renovate.json
```

---

## Documentation

- [Bootstrap runbook](docs/bootstrap.md): bare metal to fully GitOps-managed
- [Network](docs/network.md): IP plan, VIP, LoadBalancer pool, node MACs, IPv6
- [Runbooks](docs/runbooks): Talos and Kubernetes upgrades, Longhorn restore, etcd backup and recovery, lab cutover
- [Architecture decisions](docs/adr): why things are the way they are
- [Postmortems](docs/postmortems): what broke, why, and what changed
- [Drills](docs/drills): disaster-recovery tests, with timings

---

## Roadmap

<details>
<summary><b>Done</b> (17 items)</summary>

- [x] Talos on 5 nodes, cluster bootstrapped (2026-11-29)
- [x] Cilium with L2 LoadBalancer IPs, Argo CD app-of-apps with KSOPS
- [x] Longhorn, CloudNativePG operator
- [x] Prometheus, Grafana, Loki, Alloy, etcd monitoring, Alertmanager to Telegram
- [x] metrics-server with real kubelet serving certificates
- [x] Resource requests and limits on every workload, sized from live metrics
- [x] Kyverno policies enforced as ValidatingPolicy
- [x] Pod Security `restricted` enforced per namespace
- [x] Longhorn and etcd backups to Cloudflare R2, with tested restores
- [x] Renovate tracking charts, images, Talos and Kubernetes
- [x] Blocky in-cluster DNS ad blocking
- [x] All nodes upgraded to 16GB RAM
- [x] Backup freshness alerts and a cluster smoke-test script
- [x] Own router and a separate lab subnet, with a full rebuild from Git as a disaster-recovery drill (2026-12-20)
- [x] Tailscale for remote access, with Blocky as DNS for personal devices
- [x] Default-deny network policies with Cilium on every namespace except kube-system
- [x] Router config and Tailscale policy in Git, with a drift check and a test-then-apply workflow

</details>

**Next**
- [ ] Talos 1.15 and Kubernetes 1.38
- [ ] Domain, cert-manager and Cloudflare Tunnel
- [ ] Raspberry Pi 5: outside-in uptime monitoring
- [ ] Go service with signed images and OpenTelemetry tracing
- [ ] Resume site with live cluster stats
- [ ] Argo Rollouts canary deployments, SLOs and error budgets
