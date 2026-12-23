# Project Milestones

| ID | Milestone | Status |
|---|---|---|
| 0 | Cluster baseline and networking | Complete |
| 1 | Repository scaffolding and architecture | Complete |
| 2 | kubectl fluency and cluster inspection | Complete |
| 3 | Workloads, Services, scaling and rolling updates | Complete |
| 4 | Persistent storage | Complete |
| 5 | ConfigMaps and Secrets | Complete |
| 6 | Ingress and private TLS | Complete |
| 7 | Role-Based Access Control | Complete |
| 8 | NetworkPolicy | Complete |
| 9 | Observability | Complete |
| 10 | Backup and restore | Complete |
| 11 | Failure drills | Complete |
| 12 | k3s upgrade and Ansible automation | Complete |
| 13 | Final review and CV packaging | Complete |

## Completion Policy

A milestone is complete when its implementation has been validated, the results documented and the relevant changes committed to Git.

## Milestone 0 Validation

- Four-node ARM64 k3s cluster established.
- Persistent remote kubeconfig configured.
- Flannel VXLAN and inter-node firewall connectivity validated.
- Cross-node Pod communication validated.
- Operational continuity confirmed through routine VM shutdown and startup cycles.
- Subsequent NFS, Service discovery, FastAPI and PostgreSQL integration tests confirmed functional cross-node networking.
- Existing application integration evidence supersedes the standalone cross-node screenshot requirement.

## Milestone 2 Validation

- API discovery, resource inspection, selectors, structured output and ownership relationships validated.
- Operational troubleshooting theory covered; practical failure investigation deferred to Milestone 11.
- Memory upgrade and resource metrics validated on 2026-12-12.
- Cluster inspection procedures documented in [the runbook](runbooks/cluster-inspection.md).

## Milestone 3 Validation

- NGINX frontend Deployment successfully scheduled and maintained at five replicas.
- ClusterIP Service and EndpointSlices validated.
- Service discovery tested from the diagnostic namespace.
- Horizontal scaling validated.
- Self-healing validated by replacing a deleted frontend pod.
- Rolling update to NGINX 1.31.11 completed successfully.
- Deployment rollback to the pinned NGINX stable image completed successfully.

## Milestone 4 Validation

- Dedicated Rocky Linux 10.2 NFS server established at `192.168.0.60`.
- NFSv4.2 over TCP connectivity and mounts validated from all four Kubernetes nodes.
- Export restricted to the four Kubernetes node IP addresses.
- Dedicated `nfs-k3s` identity configured with UID/GID 20000.
- `root_squash` and anonymous UID/GID mapping validated.
- Export directory ownership and `0770` permissions verified.
- SELinux enforcing and firewall restrictions retained.
- Static PersistentVolume `nfs-shared-pv` created with 5Gi advertised capacity.
- PersistentVolumeClaim `nfs-shared-pvc` successfully bound in `lab-storage`.
- ReadWriteMany access validated.
- Workload write and read operations validated.
- Data persistence verified after pod deletion and recreation.
- Shared file access verified from workloads on `k3s-w2` and `k3s-w3`.
- Non-root workload execution using UID/GID 20000 validated.
- Privilege escalation disabled, all capabilities dropped, RuntimeDefault seccomp configured, and automatic ServiceAccount token mounting disabled.

The 5Gi PV capacity is an advertised Kubernetes value, not an enforced NFS filesystem quota. The NFS server remains a single point of failure; encrypted backup and isolated file recovery were subsequently validated in Milestone 10.

Implementation, runtime validation and documentation are complete.

## Milestone 5 Validation

### ConfigMaps

- Namespace-scoped ConfigMap created and validated through the Kubernetes API.
- NGINX syntax validated using a temporary Pod with the same digest-pinned image.
- Explicit key selection and read-only configuration mounting with `0444` permissions configured.
- Automatic ServiceAccount token mounting disabled; NGINX version disclosure suppressed.
- Startup and liveness probes use `/healthz`; readiness retains `/`.
- Controlled rolling update completed with five ready replicas.
- Configuration propagation verified across five replicas on three worker nodes.
- Mounted and active configuration independently verified.
- Single-replica graceful reload activated the new configuration without Pod replacement or container restart.
- Runtime inconsistency demonstrated across healthy replicas.
- Rolling restart restored consistent configuration across all five replicas.
- Trusted HTTPS and application health verified after activation.

### Secrets

- Intermediate CA Secret operational through cert-manager.
- NGINX frontend TLS Secret operational through Traefik.
- Application and administrator credentials separated; application Secret consumed through explicit key references and read-only volume projection.
- Secret rotation validated: environment variables retained the old value while the mounted volume received the new value.

Versioned immutable ConfigMaps, checksum annotations and Kustomize-based generation were studied conceptually but not implemented.

### Secret Encryption at Rest

- Initial encryption status confirmed disabled.
- Pre-migration cold backup created; archive integrity and SHA-256 checksum verified.
- Persistent server configuration set to `secrets-encryption: true`.
- Automated key rotation and reencryption completed using `k3s secrets-encrypt rotate-keys`.
- AES-CBC encryption reported Enabled, rotation stage `reencrypt_finished`, and all server encryption hashes matched.
- All 15 existing Secrets remained accessible through the Kubernetes API.
- NGINX reported five ready replicas; cert-manager and Traefik were running; the TLS certificate remained Ready and the NFS claim Bound.
- Trusted HTTPS returned HTTP/2 200 with `X-Lab-Application: k3s-lab-v2`; `/healthz` returned `healthy`.
- Post-migration cold backup created with the datastore, server token and encryption configuration; archive integrity and checksum verified.
- Following the backup restart, encryption remained enabled and all four nodes reported Ready.

### Application Integration

- ARM64 FastAPI image built, published to GHCR and deployed by immutable digest.
- Two stateless API replicas deployed across separate workers with ConfigMap, Secret and Downward API integration.
- Non-root security contexts, read-only root filesystems, dropped capabilities, RuntimeDefault seccomp and disabled automatic ServiceAccount token mounting configured for API and database workloads.
- Startup, readiness and liveness probes configured; database-aware API readiness validated.
- PostgreSQL StatefulSet and internal Services deployed with a dynamically provisioned 5Gi RWO claim using `local-path-retain`.
- Internal Service DNS and traffic distribution validated (12 and 18 requests across two replicas).
- Record creation returned HTTP 201; retrieval succeeded.
- Trusted HTTPS validated for both `api.lab.test` and `nginx.lab.test`.
- StatefulSet Pod deletion triggered recreation with a new UID and IP, preserving the name, node placement, PVC and PV identities.
- Record ID 1 survived Pod replacement; API readiness recovered and both API containers retained zero restarts.

The persistence test validates Pod replacement, not node-failure recovery or uninterrupted availability.

## Milestone 6 Validation

- Traefik IngressClass and controller validated.
- `nginx.lab.test` routed to the NGINX frontend.
- Private root and intermediate CA certificates created and validated.
- cert-manager ClusterIssuer reported Ready.
- CertificateRequest successfully approved and issued.
- NGINX frontend TLS certificate reported Ready.
- Traefik served the application certificate over HTTPS.
- Root CA installed in the macOS System Keychain.
- HTTPS verification succeeded without disabling certificate verification.

See [Private PKI and Trusted HTTPS](security/private-pki.md) for detailed implementation and validation commands.

## Milestone 7 Validation

- Existing administrator identity, system ServiceAccounts
  and RBAC bindings audited.
- Dedicated ServiceAccounts assigned to FastAPI, NGINX
  and PostgreSQL.
- Automatic ServiceAccount token mounting disabled across
  all application workloads.
- Token absence verified inside all eight application Pods.
- Namespace-scoped observer Role and RoleBinding implemented.
- Observer authorization validation: 22 of 22 checks passed.
- Node monitoring ClusterRole and ClusterRoleBinding implemented.
- Cluster-scoped authorization validation: 8 of 8 checks passed.
- Short-lived ServiceAccount token authentication validated
  using an isolated temporary kubeconfig.
- Actual API requests confirmed permitted application and
  Node access and Forbidden responses for Secrets and
  unrelated namespaces.
- Human operator authenticated using a 24-hour X.509
  client certificate issued through the Kubernetes CSR API.
- Group-based bindings reused existing monitoring permissions.
- Deployment scaling restricted to FastAPI and NGINX
  through resourceNames and the deployments/scale subresource.
- Operator authorization validation: 10 of 10 checks passed.
- FastAPI successfully scaled from two replicas to three
  and restored to two using the restricted operator identity.
- Final application availability: FastAPI 2/2, NGINX 5/5
  and PostgreSQL 1/1.
- Trusted HTTPS and FastAPI database readiness remained
  functional after validation.

RBAC manifests are maintained under manifests/rbac/.
Workload ServiceAccounts are maintained alongside their
respective application manifests.

Authorization results are documented directly rather than
retaining additional repetitive screenshots.

## Milestone 8 Validation

**Status:** Complete

- Audited existing network configuration and policy enforcement.
- Established unrestricted connectivity baseline.
- Implemented namespace-wide default-deny ingress and egress.
- Defined five explicit workload connectivity allowances.
- Validated same-namespace and cross-namespace isolation.
- Validated same-node and cross-node egress restrictions.
- Preserved trusted HTTPS and database connectivity.
- Implemented reusable connectivity validation functions.
- Execution-tested the automated enforced-mode validation suite.
- Confirmed automatic diagnostic resource cleanup.

| Validation category | Passed |
|---|---:|
| Positive controls | 2 |
| Same-namespace connectivity | 3 |
| Cross-namespace ingress | 3 |
| Default-deny egress and DNS | 2 |
| FastAPI selective connectivity | 6 |
| Application HTTPS | 3 |
| **Total** | **19** |

**Result:** 19 passed, 0 failed, 0 errors.

NetworkPolicy manifests are maintained under
`manifests/networkpolicy/`.

Reusable validation tooling:

- `scripts/lib/connectivity.sh`
- `scripts/validate-networkpolicy.sh`

Evidence:

- `35-networkpolicy-connectivity-baseline.png`
- `36-networkpolicy-ingress-enforcement.png`
- `37-networkpolicy-final-validation.png`

## Milestone 9 Validation

**Status:** Complete

- Audited cluster capacity and monitoring prerequisites.
- Evaluated and pinned kube-prometheus-stack chart 96.9.1.
- Deployed the monitoring stack using declarative Helm values.
- Validated Kubernetes, node and monitoring component metrics.
- Confirmed persistent storage and historical metric retention
  after Prometheus Pod replacement.
- Configured Grafana dashboards and trusted HTTPS.
- Covered infrastructure and workload monitoring using PromQL.
- Implemented a reusable custom PrometheusRule.
- Validated controlled scheduling failure and alert delivery.
- Restored workload availability and confirmed alert resolution.
- Reviewed ServiceAccounts, projected credentials and network exposure.
- Verified persistent Node Exporter firewall rules.
- Completed final cluster and monitoring health validation.

| Validation | Result |
|---|---:|
| Ready nodes | 4/4 |
| Healthy monitoring Pods | 9/9 |
| Bound monitoring PVCs | 3/3 |
| Healthy scrape targets | 25/25 |
| Rule groups | 31 |
| Healthy alerting rules | 139/139 |
| Healthy recording rules | 86/86 |
| Ready application replicas | 8/8 |

Monitoring configuration is maintained under
`manifests/monitoring/`.

Evidence:

- `38-prometheus-scrape-target-validation.png`
- `39-prometheus-reconciliation-and-data-persistence.png`
- `40-grafana-kubernetes-cluster-overview.png`
- `41-grafana-namespace-workload-monitoring.png`
- `42-kubernetes-workload-failure-alert.png`
- `43-kubernetes-workload-recovery-and-alert-resolution.png`

## Milestone 10 Validation

See the [Disaster Recovery Runbook](runbooks/disaster-recovery.md) for the implementation procedure.

**Status:** Complete

- Defined layered backup strategy and recovery objectives.
- Audited datastore, encryption state and persistent volumes.
- Created and verified consistent control-plane cold backups.
- Implemented age encryption and protected backup transfers.
- Established a restricted remote backup repository.
- Validated encrypted backup copies on the workstation.
- Backed up and verified all five persistent volumes.
- Validated isolated NFS and Grafana archive extraction.
- Restored workload availability following coordinated backups.
- Remediated duplicate SSH host identities across cluster nodes.
- Implemented dedicated backup SSH authentication.
- Implemented and execution-tested systemd backup automation.
- Recovered Kubernetes control-plane state on a separate RHEL VM.
- Validated network isolation and original resource recovery.
- Removed temporary sensitive recovery files.

| Validation | Result |
|---|---:|
| Persistent volume backups verified | 5/5 |
| Automated control-plane backup executions | 2 successful |
| Recovered namespaces | 9 |
| Recovered node records | 4 |
| Recovered application controllers | 3 |
| Recovered PVs | 5 |
| Recovered PVCs | 5 |
| Recovered application Secrets | 4 |

Reusable backup tooling:

- scripts/backup/backup-control-plane.sh
- scripts/backup/backup-volume.sh
- scripts/backup/backup-cluster.sh
- scripts/backup/verify-backups.sh
- scripts/backup/systemd/k3s-backup.service
- scripts/backup/systemd/k3s-backup.timer

The recovery exercise validates control-plane restoration and
selected filesystem recovery, not full workload failover.

Evidence:

- `44-control-plane-backup-and-recovery.png`
- `45-encrypted-backup-transfer-and-decryption-validation.png`
- `46-nfs-volume-backup-and-recovery-validation.png`
- `47-persistent-volume-backup-validation.png`
- `48-automated-control-plane-backup.png`
- `49-isolated-control-plane-recovery.png`

## Milestone 11 Validation

- [x] Established cluster and workload health baseline.
- [x] Validated planned worker maintenance.
- [x] Diagnosed topology spread scheduling constraints.
- [x] Validated unplanned worker failure and replica recovery.
- [x] Demonstrated control-plane and data-plane independence.
- [x] Validated local PV scheduling constraints and persistence.
- [x] Completed NFS backend failure and recovery experiment.
- [x] Restored cluster operation and removed diagnostic workloads.

Worker failure testing recorded 661 successful HTTP requests
out of 667 samples, with six connection timeouts and a mean
successful request latency of 17.46 ms.

Control-plane failure testing demonstrated continued direct
cross-worker Pod communication while API and external HTTPS
access were unavailable.

The experiments establish recovery behavior and architectural
limitations rather than production high availability.

### Validation evidence

- [Strict topology spread scheduling failure](../screenshots/50-topology-spread-scheduling-failure.png)
- [Replica recovery after scheduling policy adjustment](../screenshots/51-topology-spread-recovery-validation.png)
- [Unplanned worker failure and replica recovery](../screenshots/52-unplanned-worker-failure-and-recovery.png)
- [Control-plane outage and worker data-plane continuity](../screenshots/53-control-plane-failure-data-plane-survival.png)
- [Local persistent volume scheduling constraint](../screenshots/54-local-pv-node-affinity-scheduling-failure.png)
- [NFS backend failure and workload impact](../screenshots/55-nfs-backend-failure-and-workload-impact.png)

## Milestone 12 Validation

- [x] Dedicated Ansible project and inventory.
- [x] Dedicated automation identity and privileged access.
- [x] Bootstrap idempotency validation.
- [x] Infrastructure preflight validation.
- [x] Declarative configuration management.
- [x] Checksum-verified upgrade artifact preparation.
- [x] Encrypted backup gate.
- [x] Sequential K3s patch upgrade.
- [x] Post-upgrade cluster and workload validation.
- [x] Upgrade idempotency validation.

Upgrade: `v1.37.3+k3s1` to `v1.37.4+k3s1`.

See the [Ansible operational guide](../ansible/README.md).

### Validation evidence

- [Automation bootstrap idempotency](../screenshots/56-ansible-bootstrap-idempotency.png)
- [Infrastructure preflight validation](../screenshots/57-ansible-infrastructure-preflight.png)
- [Configuration management idempotency](../screenshots/58-ansible-configuration-idempotency.png)
- [Controlled K3s patch upgrade](../screenshots/59-ansible-controlled-k3s-upgrade.png)
- [Post-upgrade cluster health](../screenshots/60-post-upgrade-cluster-validation.png)
- [Upgrade idempotency](../screenshots/61-ansible-upgrade-idempotency.png)

## Milestone 13 Validation

- [x] Reviewed infrastructure automation and upgrade safeguards.
- [x] Corrected K3s release version comparison.
- [x] Strengthened sensitive artifact exclusions.
- [x] Restructured README for portfolio presentation.
- [x] Updated logical infrastructure architecture diagram.
- [x] Validated relative documentation links.
- [x] Reviewed repository metadata and discoverability.
- [x] Completed final infrastructure health validation.
- [x] Prepared CV-ready engineering outcomes.

The project demonstrates the operational lifecycle of a
self-managed Kubernetes environment, including deployment,
security, storage, observability, resilience, disaster
recovery and automated maintenance.

The documented architectural limitations remain intentional.
Production high availability and additional infrastructure
components are outside the completed project scope.

## Evidence Tracker

| Evidence | Status |
|---|---|
| `screenshots/01-nodes-ready.png` | Captured |
| `screenshots/02-cross-node-curl.png` | Superseded by application integration evidence (31–33) |
| `screenshots/03-resource-baseline.png` | Captured |
| `screenshots/04-nginx-deployment.png` | Captured |
| `screenshots/05-service-discovery.png` | Captured |
| `screenshots/06-horizontal-scaling.png` | Captured |
| `screenshots/07-kubernetes-self-healing.png` | Captured |
| `screenshots/08-rolling-update.png` | Captured |
| `screenshots/09-deployment-rollback.png` | Captured |
| `screenshots/10-ingress-traefik-access.png` | Captured |
| `screenshots/11-cert-manager-installed.png` | Captured |
| `screenshots/12-root-ca-created.png` | Captured |
| `screenshots/13-intermediate-ca-created.png` | Captured |
| `screenshots/14-cert-manager-clusterissuer.png` | Captured |
| `screenshots/15-private-tls-certificate-issued.png` | Captured |
| `screenshots/16-traefik-private-tls-ingress.png` | Captured |
| `screenshots/17-trusted-https-verification.png` | Captured |
| `screenshots/18-nfs-pv-pvc-bound.png` | Captured |
| `screenshots/19-nfs-root-squash-ownership.png` | Captured |
| `screenshots/20-nfs-persistence-and-cross-node-access.png` | Captured |
| `screenshots/21-nginx-configmap-rollout.png` | Captured |
| `screenshots/22-configmap-propagation-and-runtime-state.png` | Captured |
| `screenshots/23-nginx-graceful-reload.png` | Captured |
| `screenshots/24-configmap-rolling-restart.png` | Captured |
| `screenshots/25-secrets-encryption-baseline.png` | Captured |
| `screenshots/26-k3s-pre-encryption-backup.png` | Captured |
| `screenshots/27-secrets-encryption-initialization.png` | Captured |
| `screenshots/28-secrets-encryption-enabled.png` | Captured |
| `screenshots/29-application-secret-created.png` | Captured |
| `screenshots/30-secret-rotation-and-propagation.png` | Captured |
| `screenshots/31-fastapi-service-and-database-integration.png` | Captured |
| `screenshots/32-fastapi-https-ingress-validation.png` | Captured |
| `screenshots/33-statefulset-reconciliation-and-data-persistence.png` | Captured |
| `screenshots/34-dedicated-workload-serviceaccounts.png` | Captured |
| `screenshots/35-networkpolicy-connectivity-baseline.png` | Captured |
| `screenshots/36-networkpolicy-ingress-enforcement.png` | Captured |
| `screenshots/37-networkpolicy-final-validation.png` | Captured |
| `screenshots/38-prometheus-scrape-target-validation.png` | Captured |
| `screenshots/39-prometheus-reconciliation-and-data-persistence.png` | Captured |
| `screenshots/40-grafana-kubernetes-cluster-overview.png` | Captured |
| `screenshots/41-grafana-namespace-workload-monitoring.png` | Captured |
| `screenshots/42-kubernetes-workload-failure-alert.png` | Captured |
| `screenshots/43-kubernetes-workload-recovery-and-alert-resolution.png` | Captured |
| `screenshots/44-control-plane-backup-and-recovery.png` | Captured |
| `screenshots/45-encrypted-backup-transfer-and-decryption-validation.png` | Captured |
| `screenshots/46-nfs-volume-backup-and-recovery-validation.png` | Captured |
| `screenshots/47-persistent-volume-backup-validation.png` | Captured |
| `screenshots/48-automated-control-plane-backup.png` | Captured |
| `screenshots/49-isolated-control-plane-recovery.png` | Captured |
| Cross-node network functionality after VM restart | Validated through routine operation |
| 50 | `50-topology-spread-scheduling-failure.png` | Strict topology spread scheduling failure |
| 51 | `51-topology-spread-recovery-validation.png` | Replica recovery after scheduling policy adjustment |
| 52 | `52-unplanned-worker-failure-and-recovery.png` | Unplanned worker failure and replica recovery |
| 53 | `53-control-plane-failure-data-plane-survival.png` | Control-plane outage and worker data-plane continuity |
| 54 | `54-local-pv-node-affinity-scheduling-failure.png` | Local persistent volume scheduling constraint |
| 55 | `55-nfs-backend-failure-and-workload-impact.png` | NFS backend failure and workload impact |
| 56 | `56-ansible-bootstrap-idempotency.png` | Automation bootstrap idempotency |
| 57 | `57-ansible-infrastructure-preflight.png` | Infrastructure preflight validation |
| 58 | `58-ansible-configuration-idempotency.png` | Configuration management idempotency |
| 59 | `59-ansible-controlled-k3s-upgrade.png` | Controlled K3s patch upgrade |
| 60 | `60-post-upgrade-cluster-validation.png` | Post-upgrade cluster health |
| 61 | `61-ansible-upgrade-idempotency.png` | Upgrade idempotency |
