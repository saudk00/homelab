# Network

| Address | Purpose |
|---|---|
| 192.168.0.1 | Router / gateway |
| 192.168.0.2 | TL-SG108E switch management (static) |
| 192.168.0.3 – .9 | Reserved for static infrastructure |
| 192.168.0.10 – .199 | DHCP pool |
| 192.168.0.200 | Kubernetes API VIP |
| 192.168.0.201 – .205 | node-1 to node-5 (static, set in talconfig) |
| 192.168.0.206 | node-6 (reserved) |
| 192.168.0.210 | Raspberry Pi 5 |
| 192.168.0.240 – .250 | Cilium LB IPAM pool (.241 = Blocky DNS) |

Router requirement: the DHCP pool must stay within .10 to .199. Anything above .199 belongs to the cluster.

Switch requirement: the TL-SG108E ships with management IP 192.168.0.1 and DHCP on, which collides with the gateway. It is set to a static 192.168.0.2 with DHCP disabled. Redo this after any factory reset of the switch.