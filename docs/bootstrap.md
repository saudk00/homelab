# Bootstrap runbook

Bring the cluster from bare metal to fully GitOps-managed.

## 0. Prerequisites

- On orion: `talosctl`, `talhelper`, `kubectl`, `kustomize`, `sops`, `helm`
- Age private key at `~/.config/sops/age/keys.txt`
- Router DHCP pool ends at `.199` (see [network.md](network.md))
- Run every command from the repo root

```bash
export TALOSCONFIG=$PWD/talos/clusterconfig/talosconfig
```

## 1. Generate and validate machine configs

```bash
cd talos
talhelper genconfig
for n in 1 2 3 4 5; do talosctl validate --mode metal --config clusterconfig/homelab-node-$n.yaml; done
talhelper genurl iso
cd ..
```

Download the ISO from the printed URL and flash it to a USB stick.

## 2. Install Talos on each node

Boot the node from USB. It enters maintenance mode and shows a temporary DHCP IP on screen.

```bash
talosctl apply-config --insecure -n <temp-ip> -f talos/clusterconfig/homelab-node-1.yaml
```

The node installs to disk, reboots, and comes back on its static IP. Repeat for node-2 through node-5 with their own files.

## 3. Bootstrap the cluster

Run once, on node-1 only:

```bash
talosctl bootstrap -n 192.168.0.201
talosctl kubeconfig -n 192.168.0.200
kubectl get nodes
```

Nodes show `NotReady` until Cilium is installed. That's expected.

## 4. Install Cilium

```bash
kubectl kustomize --enable-helm kubernetes/infrastructure/cilium | kubectl apply --server-side -f -
kubectl get nodes -w
```

Wait until all 5 nodes are `Ready`. Confirm the Cilium CRD versions match `kubernetes/infrastructure/cilium-config`:

```bash
kubectl api-resources | grep -i cilium
```

## 5. Install Argo CD

```bash
kubectl kustomize --enable-helm kubernetes/infrastructure/argocd | kubectl apply --server-side -f -
```

## 6. Give Argo CD the age key

This is the only secret not stored in Git.

```bash
kubectl create secret generic sops-age -n argocd --from-file=keys.txt=$HOME/.config/sops/age/keys.txt
```

Verify Argo's kustomize (bundled via KSOPS) is at least as new as local (5.8.3+):

```bash
kubectl -n argocd exec deploy/argocd-repo-server -- kustomize version
```

## 7. Give Argo CD read access to this repo

```bash
sops -d kubernetes/bootstrap/argocd-repo.sops.yaml | kubectl apply -f -
```

## 8. Hand control to Git

```bash
kubectl apply -f kubernetes/bootstrap/root.yaml
kubectl get applications -n argocd -w
```

Argo CD adopts Cilium and itself, then deploys everything under `kubernetes/infrastructure/` and `kubernetes/apps/`. Sync retries handle ordering between apps.

## 9. Verify

```bash
talosctl health -n 192.168.0.201
kubectl get pods -A | grep -v Running
kubectl get policyreport -A
```