# 0009: SOPS + age + KSOPS for secrets in Git

**Status:** Accepted (2026-11-10)

## Context
GitOps means the cluster has to be rebuildable from Git alone, and that includes secrets: the Talos cluster secrets, the Grafana admin password and the Telegram bot token. Plaintext in Git is out. External secret stores (Vault, a cloud KMS) add infrastructure and a dependency that has to exist before the cluster can bootstrap.

## Decision
- Encrypt secrets in Git with **SOPS**, using a single **age** key.
- `.sops.yaml` encrypts only `data` and `stringData` in Kubernetes secrets, so keys and structure stay reviewable in diffs.
- Argo CD decrypts at render time through **KSOPS**, installed into the repo-server by a hardened init container (non-root, read-only root filesystem, all capabilities dropped).
- The age private key exists only in an in-cluster Secret, on orion, and in an offline passphrase-encrypted backup. It never touches the repo.

## Consequences
- The whole platform, secrets included, rebuilds from Git plus one key.
- That key is a single point of failure, which is why the offline backup exists. If it leaks, every secret in Git history must be rotated.
- No secret-store infrastructure to run.
- Rendered Secrets exist in plaintext in the cluster (etcd), as with any Kubernetes Secret.