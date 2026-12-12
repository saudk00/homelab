# 0010: Cilium L2 announcements instead of MetalLB

**Status:** Accepted · 2026-11-10

## Context
Bare metal has no cloud load balancer, so `type: LoadBalancer` Services need something to assign LAN IPs and answer ARP for them. MetalLB is the usual choice. But Cilium is already the CNI and kube-proxy replacement, and it can do the same job natively.

## Decision
Use Cilium's LB IPAM and L2 announcements:
- A `CiliumLoadBalancerIPPool` covering 192.168.0.240–250.
- A `CiliumL2AnnouncementPolicy` on `en*` interfaces, so one node answers ARP for each Service IP.
- Services pin IPs with the `lbipam.cilium.io/ips` annotation (Blocky = .241).

## Consequences
- One less component to run, upgrade and monitor. Networking stays in one tool.
- Failover is lease-based: if the announcing node dies, another takes over after the lease expires (a few seconds), not instantly.
- L2 only: no BGP. That's fine for a flat home LAN.
- The router's DHCP pool must never hand out .200–.250. That range is reserved for the VIP and LB IPs.