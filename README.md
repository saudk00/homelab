# homelab

Production-style Kubernetes platform running on 5 Lenovo M910q mini PCs. Infrastructure is provisioned with Ansible and every workload is deployed via GitOps with Argo CD. Nothing is applied by hand.

## Architecture

```mermaid
flowchart LR
  mac[MacBook] -- Tailscale --> n1[node-1<br/>bastion]
  n1 -- SSH + Ansible --> cp[node-2/3/4<br/>control plane]
  n1 -- SSH + Ansible --> w[node-5<br/>worker]
  gh[GitHub repo] -- Argo CD pulls --> cp
```

| Node | OS | Role |
|---|---|---|
| node-1 | Omarchy (Arch) | Bastion, admin, Ansible control node |
| node-2/3/4 | Ubuntu Server 26.04 | HA control plane (kubeadm, kube-vip) |
| node-5 | Ubuntu Server 26.04 | Worker |

## Stack

- **Provisioning:** Ansible, kubeadm, containerd
- **Networking:** Cilium (CNI, LoadBalancer IPAM, Gateway API)
- **GitOps:** Argo CD, External Secrets
- **Observability:** Prometheus, Grafana, Loki, Tempo, OpenTelemetry
- **Security:** Kyverno, Trivy Operator, Tailscale (zero open ports)
- **Storage:** Longhorn, CloudNativePG, Velero
- **CI:** GitHub Actions (yamllint, ansible-lint)

## Repo layout

```
ansible/       node provisioning (roles, playbooks, inventory)
kubernetes/    GitOps manifests synced by Argo CD
docs/adr/      architecture decision records
```

## Roadmap

- [x] Ansible roles: OS hardening, Kubernetes prerequisites
- [x] CI linting on every PR
- [ ] HA control plane with kubeadm + kube-vip
- [ ] Cilium networking
- [ ] Argo CD bootstrap (app-of-apps)
- [ ] Platform: cert-manager, Longhorn, observability, policy
- [ ] Apps: AdGuard Home, personal site
- [ ] v2: migrate to Talos