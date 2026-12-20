# Runbook: Longhorn backup and restore

Backups go to Cloudflare R2 (`homelab-longhorn` bucket). Restore drills: 2026-12-13 (into a new volume) and 2026-12-20 (in place, after a full cluster rebuild).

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
    ---
    apiVersion: v1
    kind: PersistentVolumeClaim
    metadata:
      name: grafana-restore
      namespace: monitoring
    spec:
      accessModes: [ReadWriteOnce]
      storageClassName: longhorn-restore
      resources:
        requests:
          storage: 5Gi

The PVC must request the same size as the original volume. Keep these files outside the repo; they are throwaway.

## Restore in place (Grafana)

Two things rule out the obvious approach. Argo CD's self-heal undoes a scale-down within seconds, and the Grafana image has no shell tools, so the file cannot be swapped from inside its own container. A helper pod does it instead.

1. Restore the backup into the `grafana-restore` PVC as above.
2. Find the node Grafana runs on. The helper must run there, because a ReadWriteOnce volume attaches to one node at a time:

       kubectl -n monitoring get pod -l app.kubernetes.io/name=grafana -o wide

3. Start a helper pod on that node with both volumes mounted. It needs `resources` and a pinned image tag, or Kyverno rejects it:

       apiVersion: v1
       kind: Pod
       metadata:
         name: grafana-swap
         namespace: monitoring
       spec:
         nodeName: <node>
         containers:
           - name: shell
             image: busybox:1.37
             command: ["sleep", "3600"]
             resources:
               requests: {cpu: 10m, memory: 16Mi}
               limits: {memory: 64Mi}
             volumeMounts:
               - {name: restore, mountPath: /restore}
               - {name: live, mountPath: /live}
         volumes:
           - name: restore
             persistentVolumeClaim: {claimName: grafana-restore}
           - name: live
             persistentVolumeClaim: {claimName: kube-prometheus-stack-grafana}

4. Compare both sides, then copy the database next to the live one and rename it over the top. Grafana keeps its old file open until it restarts, so the rename is safe while it runs:

       kubectl -n monitoring exec grafana-swap -- ls -l /restore /live
       kubectl -n monitoring exec grafana-swap -- cp /restore/grafana.db /live/grafana.db.restored
       kubectl -n monitoring exec grafana-swap -- chown 472:472 /live/grafana.db.restored
       kubectl -n monitoring exec grafana-swap -- chmod 640 /live/grafana.db.restored
       kubectl -n monitoring exec grafana-swap -- mv /live/grafana.db.restored /live/grafana.db

5. Delete the helper first so it releases the volume, then restart Grafana:

       kubectl -n monitoring delete pod grafana-swap
       kubectl -n monitoring delete pod -l app.kubernetes.io/name=grafana
       kubectl -n monitoring rollout status deploy/kube-prometheus-stack-grafana

6. Log in and check the dashboards, then clean up:

       kubectl -n monitoring delete pvc grafana-restore
       kubectl delete storageclass longhorn-restore

This works for a single-file SQLite database. For an app that writes many files, stop it properly first.

## If the whole cluster is gone

Rebuild with `docs/bootstrap.md`. Longhorn comes back with the same backup target from Git and lists the existing backups from R2 within a few minutes (2026-12-20: all 7 were there on first look). Then restore each volume in place as above, and trigger a fresh backup so the alerts and the smoke test have one to see.
