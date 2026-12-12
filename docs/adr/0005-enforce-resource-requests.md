# 0005: Enforce resource requests and limits

**Status:** Accepted · 2026-12-12

## Context
No workload had resource requests, so the scheduler was placing pods blind. node-2 (8GB) sat at 63% memory with nothing accounted for, and one runaway pod could starve a node.

## Decision
Every container gets CPU and memory requests plus a memory limit, sized from live `kubectl top` data: request ≈ usage + 25%, limit ≈ 2× request. No CPU limits, because throttling hurts more than it protects at this scale. Kyverno `require-resources` is set to Enforce.

## Exceptions
- `longhorn-system`: Longhorn creates its own CSI and engine pods with no chart setting for resources. A LimitRange injects default requests only, with no default limits, because an OOM-killed instance-manager takes volumes down.
- `kube-system` and `kyverno`: skipped by Kyverno's default resourceFilters. Talos sets requests on the static control-plane pods.

## Consequences
- The scheduler sees real capacity.
- Any new chart must set resources or it is rejected at admission.
- Helm hook Jobs don't exist between syncs, so check rendered charts, not just live pods.