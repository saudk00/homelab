# Network

The lab has its own subnet behind a MikroTik hEX, separate from the shared house LAN.

| Network | Range | Who is on it |
|---|---|---|
| House LAN | 192.168.0.0/24 | ISP gateway (192.168.0.1), house wifi, roommates |
| Lab | 192.168.10.0/24 | The cluster, the switch, the workstation |

The hEX sits next to the ISP gateway. Port 1 (WAN) takes an address from the house LAN by DHCP, port 2 goes to the workstation, port 3 goes to the rack's patch panel and switch. Nothing is port-forwarded on either router, and the hEX firewall drops everything inbound from the house LAN.

| Lab address | Purpose |
|---|---|
| 192.168.10.1 | MikroTik hEX: gateway, DHCP, firewall |
| 192.168.10.2 | TL-SG108E switch management (static) |
| 192.168.10.3 – .99 | Reserved for static infrastructure |
| 192.168.10.100 – .199 | DHCP pool |
| 192.168.10.200 | Kubernetes API VIP |
| 192.168.10.201 – .205 | node-1 to node-5 (static, set in talconfig) |
| 192.168.10.206 | node-6 (reserved) |
| 192.168.10.210 | Raspberry Pi 5 |
| 192.168.10.240 – .250 | Cilium LB IPAM pool (.241 = Blocky DNS) |

Router requirement: the DHCP pool must stay within .100 to .199. Anything above .199 belongs to the cluster.

DNS: the hEX hands out Blocky (`192.168.10.241`) as the first DNS server and `1.1.1.1` as the second, so DHCP clients in the lab get ad blocking and still resolve names if the cluster is down. The nodes do not use Blocky; their resolvers are set in talconfig, because Blocky runs on them.

Switch requirement: the TL-SG108E ships with management IP 192.168.0.1 and DHCP on. It is set to a static 192.168.10.2 with DHCP disabled. Redo this after any factory reset of the switch.

## Node NICs

Each node has one onboard NIC, `enp0s31f6`. Use the MAC to identify a machine (router DHCP/ARP table, `talosctl get links`) instead of guessing from CPU model.

| Node | IP | MAC |
|---|---|---|
| node-1 | 192.168.10.201 | 6c:4b:90:a1:c4:77 |
| node-2 | 192.168.10.202 | 6c:4b:90:1d:7c:91 |
| node-3 | 192.168.10.203 | 6c:4b:90:a1:48:ae |
| node-4 | 192.168.10.204 | 6c:4b:90:1d:6e:48 |
| node-5 | 192.168.10.205 | 6c:4b:90:1d:86:95 |

Apply machine configs with `scripts/talos-apply.sh <node>`, never by typing a node/file pair. It checks the file and the live hostname match the node, then dry-runs.

## IPv6

IPv6 is not routed into the lab: the hEX hands out IPv4 only, so nodes have no public IPv6 addresses. Re-check with `talosctl get addresses` after any router change.
## Remote access

The Tailscale operator runs in the cluster with a subnet router (`lab-router`) that advertises 192.168.10.0/24 to the tailnet. Devices signed in to the tailnet reach the lab from anywhere through it; nothing is port-forwarded. The route is approved automatically by the tailnet policy (`autoApprovers` for `tag:k8s`).

The tailnet uses Blocky (`192.168.10.241`) as its only DNS server, so phones get ad blocking while Tailscale is on. There is no public fallback on purpose: if the cluster is down, turn Tailscale off on the device. The workstation runs `tailscale set --accept-dns=false` and leaves `--accept-routes` off, because it is already inside the lab subnet.
