# Postmortem: control plane outage from applying node-1's config to node-2 and node-3

- Date: 2026-12-13
- Severity: high (Kubernetes API down ~11 minutes, no data loss)
- Status: resolved

## Summary
While rolling out a Talos patch, node-1's machine config was applied to node-2 and node-3 by mistake (`-f homelab-node-1.yaml` with `-n 192.168.0.202` and `.203`). Talos applied it live without a reboot, so both nodes took node-1's static IP and hostname. Three machines claimed 192.168.0.201, etcd dropped to one reachable member and lost quorum, and the Kubernetes API went down. Fixed by unplugging nodes so only one answered on .201 at a time, confirming which machine it was by CPU model, and applying its correct config.

## Impact
- Kubernetes API unavailable about 10:00 to 10:11.
- Running pods kept running. No changes could be made through the API.
- CNPG operator, metrics-server and kube-state-metrics crash-looped after losing their leases and needed a manual restart.
- Longhorn volumes on node-1 and node-3 went degraded while those nodes were unplugged, then rebuilt.
- No data loss.

## Timeline (PT)
- 09:59: Talos patch PR #74 merged. node-1 config applied to node-1 correctly. The dry run was only done on node-1.
- 10:00: Same node-1 config applied to .202 and .203. Both return "Applied configuration without a reboot".
- 10:01: Follow-up commands to .202 and .203 fail with "no route to host". Problem noticed.
- 10:02: node-1 and node-3 unplugged from the switch, leaving one machine on .201.
- 10:04: First Telegram alerts: etcdNoLeader, etcdInsufficientMembers (1), etcdHighNumberOfFailedGRPCRequests.
- 10:03 to 10:05: Machine on .201 confirmed as an i5-7500T (node-1 is the only i7), so node-2. node-2 config applied, back on .202 as node-2.
- 10:06 to 10:08: node-3 plugged back in, confirmed i5, config applied, back on .203 as node-3.
- 10:09: node-1 plugged back in, confirmed i7. etcd healthy on all three members, node-3 leader.
- 10:11: VIP on node-3. Stale ARP entry on orion flushed, kubectl works again.
- 10:14: Crash-looping pods restarted. All 15 Argo apps Healthy, all volumes healthy.
- 10:16: One Telegram notification dropped: "message length exceeds Telegram limits".
- 10:17: Last alert resolved.

## Root cause
Machine configs are per node and include the static IP and hostname. The command was typed by hand and the file name didn't match the target IP. Talos has no check that a config belongs to the node it's applied to, and network changes apply live.

The mistake would have been caught by a dry run on node-2: it would have shown the address and hostname changing. Only node-1 was dry-run.

## What went well
- Noticed within a minute from the failing commands.
- No destructive recovery. etcd data was never at risk, and no reset, bootstrap or snapshot restore was needed. Members rejoined once their IPs were back.
- Isolating machines by unplugging them, then identifying each one by CPU model, made it safe to target the right machine on a shared IP.
- Alerts fired and resolved on their own.

## What went poorly
- No dry run on every node.
- Hand-typed node/file pairs.
- About 15 Telegram messages for one root cause, and one dropped for being too long, so alerts went missing mid-incident.
- Identifying machines relied on node-1 having a different CPU. Two identical nodes would have been harder.
- Controllers stayed in CrashLoopBackOff after the API came back and needed a manual restart.

## Action items
- [x] Apply configs one node at a time with a dry run each, and check the file name matches the IP (talos-upgrade runbook)
- [x] Shorter Alertmanager Telegram template so messages fit the limit (PR #78)
- [x] Alertmanager inhibit rules: etcdInsufficientMembers silences the per-member etcd alerts (PR #78)
- [x] Script `talhelper gencommand apply` so node/file pairs are never typed by hand, with a dry run per node first (`scripts/talos-apply.sh`)
- [x] Record each node's MAC address in docs/network.md so machines can be identified without relying on CPU model
