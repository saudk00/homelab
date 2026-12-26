# 0014: Tailscale operator with an in-cluster subnet router

**Status:** Accepted (2026-12-21)

## Context
After ADR 0013 the lab sits behind its own router and firewall, with nothing port-forwarded. That left no way in from outside, and the hEX has no wifi, so a phone could not reach the lab or use Blocky even at home.

## Decision
Run the Tailscale Kubernetes operator in the cluster and let it deploy a subnet router.

- A `Connector` named `lab-router` advertises 192.168.10.0/24 to the tailnet. Devices signed in to the tailnet reach the whole lab through it.
- The operator authenticates with an OAuth client scoped to Devices/Core, Keys/Auth Keys and General/Services, tagged `tag:k8s-operator`. The credentials are a SOPS-encrypted Secret (`operator-oauth`), like every other secret in the repo.
- The tailnet policy auto-approves the lab route for `tag:k8s`, so a rebuilt cluster needs no manual approval.
- The tailnet's only DNS server is Blocky (192.168.10.241), which gives phones ad blocking anywhere.
- A `ProxyClass` sets resource requests and limits on the router pod. Without it, Kyverno's `require-resources` policy rejects the pod the operator creates.

Tested from a phone on cellular: the hEX admin page loaded, and an ad domain failed to resolve.

## Pod Security exception
The `tailscale` namespace enforces `privileged`. The router pod runs privileged containers to create a tunnel device and enable packet forwarding. This is the third exception to ADR 0012, after `monitoring` and `longhorn-system`.

## Alternatives considered
| Option | Why not |
|---|---|
| Tailscale on the workstation as the subnet router | Only works while the workstation is on, and is not in Git |
| A Raspberry Pi as the subnet router | Another machine to maintain; still planned as an out-of-band way in if the cluster is down |
| Port forwarding or a public VPN endpoint | Two NATs to traverse, and an open port on a shared house network |

## Consequences
- Remote access depends on the cluster. If it is down, there is no way in until the Pi exists.
- No public DNS fallback on the tailnet, on purpose: a second server would let ad domains through. If the cluster is down, switch Tailscale off on the device.
- The workstation sets `--accept-dns=false` and leaves `--accept-routes` off, because it is already inside the lab subnet.
- The tailnet policy file is in Git at `tailscale/policy.hujson`: a pull request tests it and a merge to main applies it. The DNS settings still live in the Tailscale admin console.
- One router replica. A node failure interrupts access until the pod is rescheduled.
- A full cluster rebuild registers new devices. The old `lab-router` and `tailscale-operator` entries have to be removed from the admin console.
