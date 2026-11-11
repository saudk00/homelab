# 0002: Three schedulable control planes

**Status:** Accepted

## Context
Five nodes, 8–16GB RAM each. A single control plane wastes no capacity but is a single point of failure, and every Talos upgrade would take the API offline.

## Decision
Run 3 control planes (node-1, node-2, node-3) with workloads allowed on them, plus 2 dedicated workers. A VIP (192.168.0.200) floats between the control planes.

## Consequences
- etcd keeps quorum through any single node failure.
- Rolling Talos upgrades never take the API down.
- No capacity is wasted: all 5 nodes run workloads. Control plane overhead is about 1–1.5GB per node.
- Two control planes would be worse than one, since etcd needs an odd number for quorum.