# 0012: Enforce restricted Pod Security per namespace

**Status:** Accepted (2026-12-13)

## Context
Talos runs the built-in Pod Security admission with enforce `baseline` and warn/audit `restricted` cluster-wide (ADR 0011). Baseline blocks the worst things (privileged pods, host namespaces) but still allows root, privilege escalation and the default capability set. Only `talos-backup` and `kubelet-serving-cert-approver` enforced `restricted`.

A server-side dry run (`kubectl label --dry-run=server ns --all pod-security.kubernetes.io/enforce=restricted`) showed which namespaces already complied and which didn't.

## Decision
Enforce `restricted` on every namespace that can meet it, and keep the rest as documented exceptions.

| Namespace | Level | Why |
|---|---|---|
| argocd, cnpg-system, kyverno | restricted | Already compliant, including Helm hook Jobs |
| blocky and every future app | restricted | Set by the `apps` ApplicationSet via `managedNamespaceMetadata`, so new apps are restricted by default |
| trivy-system | restricted | After hardening the operator, server and scan Job security contexts |
| talos-backup, kubelet-serving-cert-approver | restricted | Already were |
| monitoring | privileged | node-exporter needs host namespaces, hostPort and hostPath; Alloy reads host logs |
| longhorn-system | privileged | Storage driver: privileged containers, host mounts |
| kube-system | exempt | Exempt in the Talos admission config (Cilium, control plane) |

## Rollout
1. Checked Jobs and CronJobs that weren't running at survey time by rendering each app, renaming workloads with a `-psa` suffix and dry-run creating them. Talos warns at `restricted`, so any violation shows up as a warning. All clean, including Kyverno's 4 upgrade hook Jobs.
2. Labeled argocd, cnpg-system and kyverno, and added `managedNamespaceMetadata` to the apps ApplicationSet (PR #86). Proved enforcement with a dry-run busybox pod in `blocky`, which was denied with `violates PodSecurity "restricted:latest"`.
3. Hardened Trivy (PR #87): pod seccomp and `runAsNonRoot` on the operator, `allowPrivilegeEscalation: false` and `drop: [ALL]` on the server, and a pod security context on scan Jobs (UID 65534, RuntimeDefault seccomp). Scans run in `image` mode, which doesn't need root. Infra assessment (node-collector, which reads the host) was already off. Forced a rescan before labeling, and the scan Jobs completed.
4. Labeled trivy-system (this PR).

## Consequences
- 7 namespaces enforce `restricted`. The only privileged namespaces are the two that need host access, and each has a reason here.
- New apps get `restricted` without anyone remembering to add it. An app that needs more must say so explicitly.
- Turning on Trivy infra assessment or `filesystem` scan mode later needs root or host access, and would mean revisiting trivy-system's level.
- Grafana and Loki in monitoring still run without full restricted contexts. That's allowed because the namespace is privileged; tightening them is optional hardening, not a requirement.
