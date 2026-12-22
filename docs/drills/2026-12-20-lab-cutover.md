# Drill: full cluster rebuild during the lab cutover (2026-12-20)

The move to the lab subnet (ADR 0013) was done by wiping all five nodes and rebuilding from Git, following docs/runbooks/lab-cutover.md. That made it a real disaster-recovery test: nothing survived except Git, the age key and the backups in R2.

## Result
| Measure | Value |
|---|---|
| Wipe to all 16 Argo CD apps Synced and Healthy | about 45 minutes |
| Wipe to restore verified and smoke test 11/11 | about 1 hour 20 minutes |
| Whole cutover including pre-flight | about 1 hour 40 minutes (planned: 3 to 4 hours) |
| Data restored | Grafana's volume, from a backup taken 20 minutes before the wipe |
| Data lost | Prometheus metrics and Loki logs, on purpose (not backed up) |

## Timeline (Pacific time)
| Time | Event |
|---|---|
| 11:51 | Pre-flight: smoke test 11/11, age key present |
| 11:54 | Fresh Longhorn backup and etcd snapshot complete |
| 12:11 | Rack cable moved to the hEX (too early, see below) |
| 12:15 | All five nodes wiped (STATE and EPHEMERAL) and powered off |
| 12:18 | Switch management IP moved to 192.168.10.2 (second attempt) |
| 12:21 | Re-IP PR merged, machine configs regenerated |
| 12:27 | node-1 configured and on its static address |
| 12:41 | All five nodes configured, each MAC checked first |
| 12:45 | etcd bootstrapped, API up, 5 nodes NotReady |
| 12:47 | Cilium installed, 5 nodes Ready |
| 12:56 | Argo CD has all 16 apps Synced and Healthy |
| 13:00 | Rebuilt Longhorn lists all 7 existing backups from R2 |
| 13:13 | Grafana database swapped in from the restored volume |
| 13:32 | Smoke test 11/11, talosctl health OK |

## What worked
- Everything came back from Git with four manual commands after the nodes were configured: bootstrap, Cilium, Argo CD plus the age key, and the root app.
- The age key was the only secret needed from outside the repo.
- Longhorn found its backups in R2 without any help, because the backup target is in Git.
- The MAC check before every apply-config. No node got another node's config, which is what happened on 2026-12-13.
- The smoke test gave a clear before and after.

## What went differently from the runbook
1. **The rack cable was moved before the switch IP change and the wipe.** The nodes and switch were then on the hEX side but still had 192.168.0.x addresses. Fixed by giving the workstation a temporary second address in the old subnet, which reaches them directly at layer 2. Now in the runbook as a fallback.
2. **The switch IP change did not apply the first time,** and nothing checked it. Found only when 192.168.10.2 did not answer. The runbook now has a check.
3. **The Grafana restore steps were too vague.** The runbook said "restore each volume as above". In practice Argo CD's self-heal undoes a scale-down, and the Grafana image has no shell tools, so the file cannot be swapped from inside its own container. A helper pod on the same node did it. The restore runbook now has the exact steps.
4. **The first smoke test failed on backups,** because a rebuilt cluster has never run one. The manual backup jobs now come before the smoke test.
5. **The first Cilium and Argo CD applies print "no matches for kind ServiceMonitor".** Harmless, since Argo CD creates them once the monitoring CRDs exist, but alarming mid-rebuild. Noted in the bootstrap runbook.

## Follow-ups
- [x] Runbook fixes for the five points above (this PR)
- [x] Hand out Blocky as DNS from the hEX's DHCP server (2026-12-21)
- [ ] Get the hEX configuration into Git
- [ ] Repeat the drill after the next big change, and compare times
