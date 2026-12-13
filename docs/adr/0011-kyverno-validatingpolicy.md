# 0011: Kyverno ValidatingPolicy, Talos PSA for pod security

**Status:** Accepted (2026-12-13)

## Context
Kyverno 1.20 stops executing ClusterPolicy. Its chart refuses to upgrade while legacy policies exist. Renovate was holding Kyverno at 1.19 for that reason.

The cluster had three ClusterPolicies: `disallow-latest-tag` and `require-resources` in Enforce, and `pod-security-restricted` in Audit. Talos already runs the built-in Pod Security admission (enforce baseline, warn and audit restricted), so the third one duplicated it.

## Decision
- Rewrite the two enforced policies as `policies.kyverno.io/v1` ValidatingPolicy with CEL and `validationActions: [Deny]`. Autogen covers Deployments, StatefulSets, DaemonSets, Jobs and CronJobs the same way it did before.
- Drop `pod-security-restricted` and leave pod security to Talos PSA. Namespaces that can meet `restricted` label themselves to enforce it (`talos-backup` does).
- Exclude `longhorn-system` from the resources policy with a matchCondition on `request.namespace`, so the Kyverno CLI in CI can evaluate it without namespace labels.
- The tag check is stricter than the old `*:*` pattern: only the part after the last `/` counts, so `registry:5000/app` is no longer treated as tagged. A digest counts as pinned.

## Rollout
1. Added the ValidatingPolicies next to the ClusterPolicies (PR #80). CI pass counts went up and stayed at zero failures. Tested with server-side dry runs and `kyverno apply`.
2. Removed the ClusterPolicies from Git and deleted them by hand, since infra apps run with prune off (PR #81). Re-ran the dry runs: denials now come from the `vpol-` webhooks alone.
3. Lifted the Renovate hold (PR #82), then upgraded the chart to 3.10.0 and the CI CLI to v1.20.0 together (PR #83). The chart's legacy-policy check Job passed, and the admission controllers rolled one at a time.

Enforcement never stopped during the migration.

## Consequences
- Kyverno can follow Renovate again.
- Policies are CEL, the same language as Kubernetes ValidatingAdmissionPolicy.
- Pod security depends on Talos PSA settings. Moving more namespaces to enforce `restricted` is tracked separately (Trivy needs securityContext first).
- Images now come from `reg.kyverno.io`.
