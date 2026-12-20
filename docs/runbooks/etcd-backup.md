# Runbook: etcd backup and restore

etcd holds the whole cluster state, including every Secret. Talos snapshots it nightly and ships it to Cloudflare R2.

## How it works

- `kubernetes/infrastructure/talos-backup/` runs `siderolabs/talos-backup` as a CronJob at 10:30 UTC (2:30am Pacific).
- It gets Talos API access through a Talos ServiceAccount limited to the `os:etcd:backup` role. The control planes allow this for the `talos-backup` namespace only (`talos/patches/talos-api-access.yaml`).
- Each snapshot is compressed with zstd and encrypted with the repo's age public key, then uploaded to `homelab-etcd/homelab/`.
- An R2 lifecycle rule deletes snapshots after 7 days.
- A 143 MB snapshot ends up around 7 MB in R2.

First test on 2026-12-13: downloaded, decrypted with the age key, and the size matched the original byte for byte.

## Check it

    kubectl -n talos-backup get cronjob,jobs
    kubectl -n talos-backup logs job/<latest job>

A failed job fires `KubeJobFailed` in Alertmanager.

## Take a snapshot now

    kubectl -n talos-backup create job --from=cronjob/talos-backup backup-now
    kubectl -n talos-backup logs -f job/backup-now
    kubectl -n talos-backup delete job backup-now

## Download and decrypt

rclone talks to R2 with the keys from the SOPS secret, nothing written to disk:

    eval "$(sops -d kubernetes/infrastructure/talos-backup/r2-etcd.sops.yaml | yq -r '.data | to_entries[] | "export \(.key)=\(.value | @base64d)"')"
    export RCLONE_CONFIG_R2_TYPE=s3 RCLONE_CONFIG_R2_PROVIDER=Cloudflare RCLONE_CONFIG_R2_ENV_AUTH=true RCLONE_CONFIG_R2_ENDPOINT="$CUSTOM_S3_ENDPOINT"
    rclone ls r2:homelab-etcd/homelab/
    rclone copyto "r2:homelab-etcd/homelab/<file>.snap.zst.age" /tmp/etcd.snap.zst.age
    unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY CUSTOM_S3_ENDPOINT RCLONE_CONFIG_R2_ENDPOINT
    age -d -i ~/.config/sops/age/keys.txt /tmp/etcd.snap.zst.age | zstd -d > /tmp/etcd.snap

The decrypted file contains every Secret in the cluster. `shred -u` it when you're done.

If orion is gone, the age key is on the USB stick, passphrase-encrypted (`age -d` it first).

## When to restore

Only when etcd quorum is permanently lost, for example two control planes dead for good. If the members are still there and just unreachable, fix the network instead. On 2026-12-13 two members lost their IPs and came back on their own once the IPs were fixed, no restore needed.

## Restore (quorum lost for good)

Follows the Talos disaster recovery docs:

1. Download and decrypt the newest snapshot as above.
2. Make sure etcd isn't running on any control plane. Reset the broken ones:

        talosctl -n <ip> reset --graceful=false --reboot --system-labels-to-wipe=EPHEMERAL

3. Bootstrap one control plane from the snapshot:

        talosctl -n 192.168.10.201 bootstrap --recover-from=/tmp/etcd.snap

4. The other control planes join on their own. Check `talosctl etcd status` and `kubectl get nodes`.
5. Shred the snapshot.
