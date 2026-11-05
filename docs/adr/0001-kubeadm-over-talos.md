# ADR 0001: Use kubeadm on Ubuntu instead of Talos (for v1)

**Status:** Accepted
**Date:** 2026-11-05

## Context

The cluster needs a Kubernetes distribution. Options considered: k3s, kubeadm on Ubuntu, and Talos Linux. Nodes are managed from a single bastion (node-1) using SSH and Ansible.

## Decision

Use **kubeadm on Ubuntu Server 26.04**, provisioned with Ansible.

## Rationale

- kubeadm exposes the real control plane (etcd, certificates, static pods), building deep operational knowledge aligned with CKA
- Fits the bastion model: SSH + Ansible from node-1
- k3s rejected: abstracts away too much of upstream Kubernetes for a learning platform
- Talos rejected for now: no SSH, steeper learning curve before fundamentals are solid

## Consequences

- More moving parts to maintain: OS patching, package holds, kubeadm upgrades
- Planned v2: migrate to Talos once v1 is stable. Because all workloads are deployed via GitOps, the migration should be a rebuild plus Argo CD resync