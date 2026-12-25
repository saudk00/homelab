# 0015: Default-deny network policies with Cilium

**Status:** Accepted (2026-12-25)

## Context
Kubernetes allows every pod to reach every other pod and the internet unless a policy says otherwise. Pod Security (ADR 0012) and Kyverno (ADR 0011) control what a pod may be, not what it may talk to. A compromised pod could reach etcd metrics, Longhorn, Argo CD or anything on the internet.

## Decision
Every namespace except `kube-system` has a `CiliumNetworkPolicy` that selects all its pods and lists the only traffic allowed. Anything not listed is dropped.

| Namespace | Allowed in | Allowed out |
|---|---|---|
| blocky | DNS on 5353, metrics on 4000 | 443 to the internet, 53 to 1.1.1.1 |
| kubelet-serving-cert-approver | probes on 8080 | Kubernetes API |
| talos-backup | nothing | DNS, Talos API, 443 to `*.r2.cloudflarestorage.com` only |
| cnpg-system | webhook on 9443, metrics on 8080 | Kubernetes API |
| trivy-system | probes, metrics, scan pods to the server | Kubernetes API, DNS, 443 to the internet |
| kyverno | webhook on 9443, metrics on 8000 | Kubernetes API |
| tailscale | ICMP unreachable only | lab network, nodes, internet, DNS |
| argocd | covered by the chart's NetworkPolicies | Kubernetes API, DNS, 443 to the internet, its own repo-server and Redis |
| longhorn-system | its own namespace, the local node, webhook on 9502 | its own namespace, Kubernetes API, DNS, 443 to the internet |
| monitoring | its own namespace, the local node, webhook on 10250 | its own namespace, Kubernetes API, DNS. Prometheus: anything inside the cluster. Alertmanager and Grafana: 443 to the internet |

Each policy lives next to the app it protects, as `networkpolicy.yaml`.

## How each policy was built
1. Record real traffic with Hubble for several minutes, triggering the rare flows on purpose (a backup, a scan, a sync).
2. Write the policy from what was observed. A rule that matched no traffic was removed.
3. Apply it by hand from the branch, restart the workload, and run a functional test: a backup, a new volume, a Telegram alert, the smoke test.
4. Merge, and let Argo CD take ownership.

Applying by hand first means a bad policy is removed with one command, and Argo CD cannot put it back.

## Judgment calls
- **`kube-system` has no policy.** A mistake there takes down pod networking and DNS for the whole cluster.
- **Longhorn and monitoring are open inside their own namespace.** Longhorn assigns data ports dynamically, and a wrong port takes a volume offline.
- **Prometheus may reach anything in the cluster.** It scrapes about 20 ports across every namespace, and listing them would break each time an app is added.
- **talos-backup is limited by hostname, Longhorn is not.** The backup pod holds a full etcd snapshot, so it may only reach R2. Hostname rules route DNS through Cilium's proxy, which storage should not depend on.
- **The Tailscale router is open outbound to the lab.** Forwarding client traffic is its job. It cannot reach pods in other namespaces.

## Found along the way
Loki was sending anonymous usage reports to Grafana Labs about once a second after being blocked. Reporting was turned off instead of opening the port.

## Alternatives considered
| Option | Why not |
|---|---|
| Kubernetes `NetworkPolicy` | Cannot match on node, API server or hostname, which most of these rules need |
| One cluster-wide default-deny policy | Breaks every namespace at once, with no way to test one at a time |
| Cilium policy audit mode | Restarts the Cilium agents; recording with Hubble gave the same information without a change |

## Consequences
- A new app needs a `networkpolicy.yaml`, and a new metrics port needs a rule for Prometheus, or the scrape fails and `TargetDown` fires.
- A new namespace is open until it gets a policy. Nothing enforces that yet.
- Hubble keeps about 75 seconds of history here, so drops are checked with the `hubble_drop_total` metric in Prometheus.
- The first database created with CloudNativePG will need a rule letting the operator reach the instance pods on 8000.
