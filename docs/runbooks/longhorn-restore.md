# Runbook: Longhorn backup and restore

Backups go to Cloudflare R2 (`homelab-longhorn` bucket). First restore drill done 2026-12-13: Grafana's volume restored from R2 into a new volume, `grafana.db` intact.

## What gets backed up

Only volumes whose PVC has these two labels:

    recurring-job.longhorn.io/source: enabled
    recurring-job-group.longhorn.io/backup: enabled

The `backup-daily` RecurringJob runs at 11:00 UTC (3am Pacific) and keeps 7 backups per volume. Backups are incremental after the first one.

Prometheus and Loki are left out on purpose. Their data is rebuildable and too big for the R2 free tier.

To add a volume, put the two labels on its PVC through the app's Helm values.

## Check backups

    kubectl -n longhorn-system get backuptargets.longhorn.io
    kubectl -n longhorn-system get backups.longhorn.io

The backup target must show `AVAILABLE true`. If it's false, check the `r2-backup` secret and the R2 token in Cloudflare.

## Take a backup now

    kubectl -n longhorn-system create job --from=cronjob/backup-daily backup-now
    kubectl -n longhorn-system get backups.longhorn.io -w
    kubectl -n longhorn-system delete job backup-now

## Restore a backup into a new volume

Get the backup URL:

    kubectl -n longhorn-system get backups.longhorn.io <name> -o jsonpath='{.status.url}'

Create a StorageClass with `fromBackup` set to that URL, then a PVC on it:

    apiVersion: storage.k8s.io/v1
    kind: StorageClass
    metadata:
      name: longhorn-restore
    provisioner: driver.longhorn.io
    reclaimPolicy: Delete
    parameters:
      numberOfReplicas: "1"
      fromBackup: "<backup url>"

The PVC must request the same size as the original volume. Mount it in a pod to check the data, or point the app at the new PVC.

A pod used for checking needs `resources` and a pinned image tag, or Kyverno rejects it.

## Restore in place (replace a broken volume)

1. Scale the app down so the volume detaches.
2. Restore into a new PVC as above.
3. Copy the data across, or change the app to use the new PVC, then scale back up.

## If the whole cluster is gone

Rebuild with `docs/bootstrap.md`. Longhorn comes back with the same backup target from Git and lists the existing backups in R2 after its first poll (30 minutes, or restart longhorn-manager). Then restore each volume as above.
