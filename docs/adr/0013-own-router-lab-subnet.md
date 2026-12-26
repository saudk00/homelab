# 0013: Own router and a separate lab subnet

**Status:** Accepted (2026-12-20)

## Context
The lab shared 192.168.0.0/24 with the rest of the house: the ISP gateway, the house wifi and everyone on it. That had three problems.

- No isolation. Any device on the wifi could reach the Kubernetes API VIP, the node Talos APIs and every LoadBalancer IP. It also ruled out exposing internal UIs (Longhorn, Hubble) even without auth on the LAN.
- No control. DHCP range, DNS and firewall rules lived on a shared device, where a change for the lab is a change for the whole house.
- Address collisions. The lab's static IPs and Cilium L2 pool sat in the same range the gateway hands out to phones and laptops.

## Decision
Put the lab behind its own router, a MikroTik hEX refresh (E50UG), on its own subnet.

- Lab subnet is 192.168.10.0/24. Every address keeps its last octet (VIP .200, nodes .201 to .205, LB pool .240 to .250), so only the third octet changed.
- The hEX WAN port takes an address from the house LAN. The lab is NATed behind it, and the hEX firewall drops everything inbound from the house side. Nothing is port-forwarded on either router.
- The workstation moved into the lab subnet. The switch got a static management address in it.
- The cluster was not re-addressed in place. It was wiped and rebuilt from Git on the new subnet, which doubled as a disaster-recovery drill (see docs/drills/2026-12-20-lab-cutover.md).

## Alternatives considered
| Option | Why not |
|---|---|
| Stay on the house LAN | Solves none of the three problems |
| OPNsense on a dual-NIC mini PC | More capable (IDS, plugins), but several times the price and one more machine to patch. The lab needs routing, NAT, DHCP and a firewall, which the hEX does for about $57 |
| Re-address the running cluster | Node IPs are baked into machine configs, etcd membership and certificates. A rebuild is cleaner, and it tests the backups for real |

## Consequences
- Double NAT. Fine for outbound traffic. Inbound access is planned through Tailscale and a Cloudflare Tunnel, and neither needs a port forward.
- The hEX is a single point of failure for the lab. Its configuration is exported to `network/hex/`, so changes are reviewed and a replacement can be rebuilt from Git.
- The hEX has no wifi. Phones and laptops stay on the house network and will reach the lab over Tailscale.
- IPv6 is not routed into the lab.
- Blocky can now be handed out as DNS by the lab's own DHCP server without touching the house network.
