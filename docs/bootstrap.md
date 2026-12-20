# Bootstrap runbook

Bring the cluster from bare metal to fully GitOps-managed.

## 0. Prerequisites

- On orion: `talosctl`, `talhelper`, `kubectl`, `kustomize`, `sops`, `helm`
- Age private key at `~/.config/sops/age/keys.txt`
- Router DHCP pool is `.100` to `.199` (see [network.md](network.md))
- Switch management IP is `192.168.10.2`, not the factory `192.168.0.1` (see [network.md](network.md))
- Secure Boot disabled in each node's BIOS (Security > Secure Boot)
- Run every command from the repo root

```bash
export TALOSCONFIG=$PWD/talos/clusterconfig/talosconfig
```

## 1. Generate and validate machine configs

```bash
cd talos
talhelper genconfig
for n in 1 2 3 4 5; do talosctl validate --mode metal --config clusterconfig/homelab-node-$n.yaml; done
talhelper genurl image
cd ..
```

All five nodes share one schematic. Download the ISO from the printed URL and flash it to a USB stick.

## 2. Install Talos on each node

Boot the node from USB (F12 for the boot menu). It enters maintenance mode and shows a temporary DHCP IP on screen. Confirm the install disk, then apply:

```bash
talosctl -n <temp-ip> get disks --insecure
talosctl apply-config --insecure -n <temp-ip> -f talos/clusterconfig/homelab-node-1.yaml
```

Pull the USB stick as soon as the command returns. The node installs to disk, reboots, and comes back on its static IP. Control planes then sit at `booting` (waiting for etcd), workers at `running`:

```bash
talosctl -n 192.168.10.201 -e 192.168.10.201 get machinestatus
```

Repeat for node-2 through node-5 with their own files.

## 3. Bootstrap the cluster

Run once, on node-1 only. The VIP does not exist until etcd is up, so target node-1 directly:

```bash
talosctl bootstrap -n 192.168.10.201 -e 192.168.10.201
talosctl kubeconfig -n 192.168.10.201 -e 192.168.10.201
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

`argocd-repo-server` stays in `Init` until the `sops-age` secret from step 6 exists.

## 6. Give Argo CD the age key

This is the only secret not stored in Git.

```bash
kubectl create secret generic sops-age -n argocd --from-file=keys.txt=$HOME/.config/sops/age/keys.txt
kubectl -n argocd rollout status deploy/argocd-repo-server
```

Verify Argo's built-in kustomize is at least as new as local (5.8.3+) and that KSOPS is on the PATH:

```bash
kubectl -n argocd exec deploy/argocd-repo-server -- kustomize version
kubectl -n argocd exec deploy/argocd-repo-server -- which ksops
```

## 7. Repo access

Nothing to do. The repo is public, so Argo CD reads it over HTTPS with no credentials.

## 8. Hand control to Git

```bash
kubectl apply -f kubernetes/bootstrap/root.yaml
kubectl get applications -n argocd -w
```

Argo CD adopts Cilium and itself, then deploys everything under `kubernetes/infrastructure/` and `kubernetes/apps/`. Sync retries handle ordering between apps. Most apps wait on the `monitoring` app for its CRDs, so expect about 10 minutes of `OutOfSync`.

From here on, changes go through Git. Argo CD polls every few minutes; to sync sooner:

```bash
kubectl -n argocd annotate app <name> argocd.argoproj.io/refresh=normal --overwrite
```

## 9. Verify

```bash
talosctl health -n 192.168.10.201 -e 192.168.10.201
kubectl get applications -n argocd
kubectl get pods -A | grep -v -E "Running|Completed"
kubectl get svc -A | grep LoadBalancer
kubectl get policyreport -A
```

## Troubleshooting

- **Node has LAN but no internet (DNS timeouts):** check for a second device answering for the gateway with `sudo arping -I <iface> -c 6 192.168.10.1`. Two MACs means an IP conflict.
- **`e1000e ... Detected Hardware Unit Hang` in dmesg:** the I219-LM NIC needs segmentation offload off. Handled by `talos/patches/ethernet-offload.yaml`.
- **USB won't boot, "Secure Boot Violation":** disable Secure Boot in the BIOS.
- **App shows `Unknown` with a manifest generation error:** read the message with `kubectl -n argocd get app <name> -o jsonpath='{.status.conditions[*].message}'`, fix it in Git, then hard refresh the app.
- **Apps stuck `OutOfSync` on `monitoring.coreos.com/v1`:** they are waiting for the monitoring app to install its CRDs. Fix monitoring first.
- **`no matches for kind "ServiceMonitor"` or `"PrometheusRule"` when applying Cilium or Argo CD by hand:** expected on a fresh cluster. Those CRDs come with the monitoring app, and Argo CD creates the objects once it is installed.
