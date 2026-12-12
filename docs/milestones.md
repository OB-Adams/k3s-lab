# Project Milestones

| ID | Milestone | Status |
|---|---|---|
| 0 | Cluster baseline and networking | Operational; evidence pending |
| 1 | Repository scaffolding and architecture | Complete |
| 2 | kubectl fluency and cluster inspection | Complete |
| 3 | Workloads, Services and rolling updates | Planned |
| 4 | Persistent storage | Planned |
| 5 | ConfigMaps and Secrets | Planned |
| 6 | Ingress and TLS | Planned |
| 7 | Role-Based Access Control | Planned |
| 8 | NetworkPolicy | Planned |
| 9 | Observability | Planned |
| 10 | Backup and restore | Planned |
| 11 | Failure drills | Planned |
| 12 | k3s upgrade and Ansible automation | Planned |
| 13 | Final review and CV packaging | Planned |

## Completion Policy

A milestone is complete when its implementation has been validated, the results documented and the relevant changes committed to Git.

## Milestone 2 Validation

- API discovery, resource inspection, selectors, structured output and ownership relationships validated.
- Operational troubleshooting theory covered; practical failure investigation deferred to Milestone 11.
- Memory upgrade and resource metrics validated on 2026-12-12.
- Cluster inspection procedures documented in [the runbook](runbooks/cluster-inspection.md).

## Evidence Tracker

| Evidence | Status |
|---|---|
| `screenshots/01-nodes-ready.png` | Captured; review before staging |
| `screenshots/02-cross-node-curl.png` | Pending |
| `screenshots/03-resource-baseline.png` | Captured; review before staging |
| Cross-node network functionality after worker reboot | Pending validation |
