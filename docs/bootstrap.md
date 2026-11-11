# Bootstrap runbook

Bring the cluster from bare Talos to fully GitOps-managed.

## Prerequisites
- Talos installed on all nodes, etcd bootstrapped, `kubectl get nodes` works
- Nodes will show `NotReady` until Cilium is installed. That's expected.
- Age private key at `~/.config/sops/age/keys.txt`

## Steps

1. Install Cilium (CNI)
   ```bash
   kubectl kustomize --enable-helm kubernetes/infrastructure/cilium | kubectl apply --server-side -f -
   ```

2. Install Argo CD
   ```bash
   kubectl kustomize --enable-helm kubernetes/infrastructure/argocd | kubectl apply --server-side -f -
   ```
   Verify Argo's kustomize (bundled via KSOPS) is at least as new as local (5.8.3+):
   ```bash
   kubectl -n argocd exec deploy/argocd-repo-server -- kustomize version
   ```

3. Give Argo CD the age key so it can decrypt SOPS secrets.
   This is the only secret that is not stored in Git.
   ```bash
   kubectl create secret generic sops-age -n argocd --from-file=keys.txt=$HOME/.config/sops/age/keys.txt
   ```

4. Give Argo CD read access to this repo
   ```bash
   sops -d kubernetes/bootstrap/argocd-repo.sops.yaml | kubectl apply -f -
   ```

5. Hand control to Git
   ```bash
   kubectl apply -f kubernetes/bootstrap/root.yaml
   ```

From here, Argo CD adopts Cilium and itself, then deploys everything under
`kubernetes/infrastructure/` and `kubernetes/apps/`.