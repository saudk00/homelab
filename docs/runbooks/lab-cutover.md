# Runbook: move the lab behind the hEX (full rebuild)

**Status:** done on 2026-12-20. See the [drill write-up](../drills/2026-12-20-lab-cutover.md) for timings and what went differently.

One-time cutover from the shared house LAN (192.168.0.0/24) to the lab subnet (192.168.10.0/24). The cluster is wiped and rebuilt from Git, so this doubles as a disaster-recovery drill. Plan for 3 to 4 hours.

**What survives:** everything in Git, the Talos cluster secrets (`talsecret.sops.yaml`), Grafana's volume (restored from R2).
**What is lost on purpose:** Prometheus metrics and Loki logs. They are not backed up and refill on their own.

Do the steps in order. Do not run `talhelper genconfig` before step 5.

## 1. Pre-flight (cluster still up, old network)

```bash
cd ~/homelab && git checkout main && git pull
scripts/smoke-test.sh
ls -l ~/.config/sops/age/keys.txt
```

The smoke test must end with `0 failed`, and the age key must exist. Without that key the rebuild cannot decrypt anything.

Take fresh backups and wait for both to finish:

```bash
kubectl -n longhorn-system create job --from=cronjob/backup-daily backup-cutover
kubectl -n talos-backup create job --from=cronjob/talos-backup etcd-cutover
kubectl -n longhorn-system get backups.longhorn.io
kubectl -n talos-backup get jobs
```

The newest Longhorn backup must show `Completed` and the etcd job `Complete`. The etcd snapshot is a safety net only; the rebuild starts with a fresh etcd.

## 2. Move the switch's management IP

In a browser, open `http://192.168.0.2` (the TL-SG108E). Under System > IP Setting set IP `192.168.10.2`, mask `255.255.255.0`, gateway `192.168.10.1`, DHCP off. Apply and save. The page stops answering on the old address. Before moving on, confirm the change took: `ping -c 2 192.168.0.2` must get no reply. On 2026-12-20 the first Apply did not stick and nothing caught it until step 4.

## 3. Wipe the nodes

This is the point of no return. Workers first, then control planes. Each node wipes its state and data, then powers off.

```bash
export TALOSCONFIG=$PWD/talos/clusterconfig/talosconfig
for n in 5 4 3 2 1; do
  talosctl -n 192.168.0.20$n -e 192.168.0.20$n reset --graceful=false --wait=false --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL
done
```

Wait until all five power lights are off. Talos itself stays installed on each disk.

## 4. Move the cable

Unplug the rack's cable from the ISP gateway and plug it into **hEX port 3**. Check the switch answers at `http://192.168.10.2`.

## 5. Merge the re-IP and generate configs

```bash
gh pr ready 103
gh pr merge 103 --squash --delete-branch
git checkout main && git pull
cd talos && talhelper genconfig && cd ..
export TALOSCONFIG=$PWD/talos/clusterconfig/talosconfig
grep -c '192.168.10' talos/clusterconfig/homelab-node-1.yaml
```

The count must be above zero.

## 6. Bring the nodes back, one at a time

Power on **only node-1**. It boots into maintenance mode and takes a DHCP address from the hEX. Find it in the hEX under IP > DHCP Server > Leases, and check the MAC against [network.md](../network.md) before applying anything.

```bash
talosctl -n <dhcp-ip> get links --insecure
talosctl apply-config --insecure -n <dhcp-ip> -f talos/clusterconfig/homelab-node-1.yaml
```

Repeat for node-2 to node-5, one at a time, each with its own file. The MAC check is what prevents a repeat of the 2026-12-13 incident.

```bash
for n in 1 2 3 4 5; do ping -c 1 -W 2 192.168.10.20$n >/dev/null && echo "node-$n up"; done
```

## 7. Bootstrap and hand over to Git

Follow [bootstrap.md](../bootstrap.md) from step 3 (bootstrap) through step 9 (verify). Summary:

```bash
talosctl bootstrap -n 192.168.10.201 -e 192.168.10.201
talosctl kubeconfig -n 192.168.10.201 -e 192.168.10.201
kubectl kustomize --enable-helm kubernetes/infrastructure/cilium | kubectl apply --server-side -f -
kubectl get nodes -w
kubectl kustomize --enable-helm kubernetes/infrastructure/argocd | kubectl apply --server-side -f -
kubectl create secret generic sops-age -n argocd --from-file=keys.txt=$HOME/.config/sops/age/keys.txt
kubectl apply -f kubernetes/bootstrap/root.yaml
kubectl get applications -n argocd -w
```

Expect about 10 to 15 minutes before every app is Synced and Healthy.

## 8. Restore Grafana's volume

Follow "Restore in place" in [longhorn-restore.md](longhorn-restore.md). Longhorn lists the existing backups from R2 once its backup target shows `AVAILABLE true`.

## 9. Verify

```bash
scripts/smoke-test.sh
talosctl health -n 192.168.10.201 -e 192.168.10.201
```

A rebuilt cluster has never run a backup, so trigger both jobs as in step 1 and wait for them before the smoke test. `0 failed` closes the cutover.

## 10. Afterwards

- Point the hEX's DHCP DNS at Blocky (`192.168.10.241`) with `1.1.1.1` as fallback.
- Write ADR 0013 (own router, separate subnet) and a short drill write-up: how long it took, what broke.
- Delete the old `192.168.0.x` reservation notes on the ISP gateway, if any.

## If it goes wrong

- **A node never shows up in the hEX leases:** power-cycle it. If it still does not appear, connect a monitor; Talos prints its address on screen.
- **Wrong config applied to a node:** wipe it again with `talosctl -n <ip> reset --graceful=false --wait=false --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL`, power it on, and redo step 6 for that node.
- **Need to abort after step 3:** there is no rollback to the old cluster. Move the cable back to the ISP gateway only if the hEX itself has failed, then rebuild on the old subnet from `main` before PR 103 merges.
- **The cable was moved before steps 2 and 3:** the nodes and switch still have 192.168.0.x addresses but now sit on the lab side. Give the workstation a second address with `sudo ip addr add 192.168.0.50/24 dev <iface>`, do steps 2 and 3, then remove it with `sudo ip addr del 192.168.0.50/24 dev <iface>`.
