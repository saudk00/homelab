# Runbook: Talos upgrade

First used for v1.14.5 to v1.14.8 on 2026-12-12 (PR #65). Took about 25 minutes for 5 nodes, no downtime.

## Before you start

Everything has to be healthy before touching a node:

    kubectl get nodes -o wide
    talosctl -n 192.168.10.201,192.168.10.202,192.168.10.203 etcd status
    kubectl -n longhorn-system get volumes.longhorn.io
    talosctl -n 192.168.10.201 health

All nodes Ready, all 3 etcd members on the same raft index, every volume healthy.

Take an etcd snapshot:

    talosctl -n 192.168.10.201 etcd snapshot ~/etcd-before-talos-<version>.db

## Bump the version

Renovate tracks Talos in `talos/talconfig.yaml` and in the CI workflow. Tick the Talos item on the Dependency Dashboard (issue #50), check the PR only changes those two lines, wait for both CI jobs, merge.

## Generate the commands

    git pull
    cd talos
    talhelper genconfig
    talhelper gencommand upgrade

talhelper may warn that the new version "might not be compatible". For a patch release that's fine, CI already validated the configs with the new talosctl.

There is no `--preserve` flag anymore. Data is kept by default.

Check the node still uses the same Image Factory schematic as the commands:

    talosctl -n 192.168.10.205 get extensions

The `schematic` row must match the ID in the installer image. If it doesn't, stop. The upgrade would add or drop extensions, and Longhorn needs iscsi-tools.

## Upgrade order

One node at a time. Workers first, the VIP holder last:

1. node-5 (192.168.10.205), canary
2. node-4 (192.168.10.204)
3. node-1 (192.168.10.201)
4. node-3 (192.168.10.203)
5. node-2 (192.168.10.202)

Check which node holds the VIP and which is etcd leader first, they can move around. The VIP:

    talosctl -n 192.168.10.201,192.168.10.202,192.168.10.203 get addresses | grep 192.168.10.200

Before upgrading the etcd leader, hand leadership off so the election doesn't happen during the reboot:

    talosctl -n <leader ip> etcd forfeit-leadership

Run the upgrade for one node from the gencommand output. It drains, reboots, waits for the node and uncordons it.

## After each node

    talosctl -n <ip> version | grep Tag
    kubectl get nodes -o wide
    talosctl -n 192.168.10.201,192.168.10.202,192.168.10.203 etcd status
    talosctl -n <ip> get extensions
    watch -n 10 kubectl -n longhorn-system get volumes.longhorn.io

Don't start the next node until every Longhorn volume is healthy again. Volumes have 2 replicas, so while a node is down some volumes only have one copy. Upgrading a second node before the rebuild finishes can take a volume offline.

`version` prints two Tags. The first is the local talosctl, the second is the node.

## Things that are normal

- 1 to 3 volumes go degraded after each node and rebuild in a few minutes.
- etcd members show different patch versions until all control planes are done.
- kubectl stalls for a few seconds when the VIP moves.
- Extension versions like intel-ucode change even with the same schematic. They come with the Talos release.
- Running the same upgrade command twice just reinstalls and reboots the node again.

## If a node doesn't come back

Talos boots the previous version if the new one fails (A/B boot). Check:

    talosctl -n <ip> dmesg
    talosctl -n <ip> services

To roll back by hand:

    talosctl -n <ip> rollback

Worst case for etcd, restore from the snapshot with `talosctl bootstrap --recover-from`.

## After all nodes

    talosctl -n 192.168.10.201 health
    kubectl get applications -n argocd

Update the local talosctl to the same version.

# Kubernetes upgrade

First used for v1.37.1 to v1.37.4 on 2026-12-12 (PR #67). About 10 minutes, no reboots, no downtime.

Do the Talos upgrade first if both are pending. Talos checks that the new Kubernetes version is supported before it starts.

## Steps

Same pre-flight as above, plus a snapshot:

    talosctl -n 192.168.10.201 etcd snapshot ~/etcd-before-k8s-<version>.db

Tick the Kubernetes item on the Dependency Dashboard. The PR changes `kubernetesVersion` in `talos/talconfig.yaml` and the `kubeVersion` pin in every kustomization. Merge it after CI. The talconfig change matters: if it stays on the old version, the next `talhelper genconfig` and `apply-config` would downgrade the cluster.

    git pull
    cd talos
    talhelper genconfig
    talhelper gencommand upgrade-k8s

Run the printed command with `--dry-run` first. It lists every change, including any diff to the bootstrap manifests (CoreDNS etc.). Then run it for real. `--nodes` is only where talosctl connects, the upgrade covers every node.

It updates kube-apiserver, kube-controller-manager and kube-scheduler on each control plane one at a time, then the kubelet on every node. Pods keep running. "config version mismatch" and "pod is not ready" while it waits are normal.

## Verify

    kubectl get nodes
    kubectl version
    kubectl -n kube-system get pods -l tier=control-plane
    kubectl -n kube-system rollout status deploy/coredns
    kubectl -n kube-system get ds kube-proxy
    kubectl top nodes
    kubectl -n longhorn-system get volumes.longhorn.io
    talosctl -n 192.168.10.201 health
    kubectl get applications -n argocd

kube-proxy should be NotFound, Cilium replaces it. `kubectl top` working means metrics-server still trusts the kubelet certs.