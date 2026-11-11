# 0004: Audit-first policy rollout

**Status:** Accepted

## Context
Kyverno policies can block non-compliant resources at admission. Many upstream Helm charts don't meet strict policies, such as missing resource limits, so enforcing immediately would break platform installs.

## Decision
Every Kyverno policy starts in Audit mode. Violations are reviewed with `kubectl get policyreport -A`, fixed, and then each policy graduates to Enforce individually.

## Consequences
- Policies are visible from day one without breaking anything.
- Enforcement is earned per policy, based on real violation data.
- Kyverno runs 3 admission replicas, since an unavailable webhook with Enforce policies would block all deploys.
- Infrastructure ApplicationSets use `prune: false` so a bad commit can't auto-delete the CNI or Argo CD itself.