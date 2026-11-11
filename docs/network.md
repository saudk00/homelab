# Network

| Address | Purpose |
|---|---|
| 192.168.0.1 | Router / gateway |
| 192.168.0.2 – .199 | DHCP pool |
| 192.168.0.200 | Kubernetes API VIP |
| 192.168.0.201 – .205 | node-1 to node-5 (static, set in talconfig) |
| 192.168.0.206 | node-6 (reserved) |
| 192.168.0.210 | Raspberry Pi 5 |
| 192.168.0.240 – .250 | Cilium LB IPAM pool (.241 = Blocky DNS) |

Router requirement: the DHCP pool must end at .199 or lower.