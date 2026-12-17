# Project Milestones

| ID | Milestone | Status |
|---|---|---|
| 0 | Cluster baseline and networking | Operational; evidence and post-reboot validation pending |
| 1 | Repository scaffolding and architecture | Complete |
| 2 | kubectl fluency and cluster inspection | Complete |
| 3 | Workloads, Services, scaling and rolling updates | Complete |
| 4 | Persistent storage | Complete |
| 5 | ConfigMaps and Secrets | ConfigMaps validated; TLS Secrets operational; encryption at rest enabled; application Secrets pending |
| 6 | Ingress and private TLS | Complete |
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

The 5Gi PV capacity is an advertised Kubernetes value, not an enforced NFS filesystem quota. The NFS server remains a single point of failure; backup, recovery and high availability are not yet implemented.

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

### Secrets and Outstanding Work

- Intermediate CA Secret operational through cert-manager.
- NGINX frontend TLS Secret operational through Traefik.
- Application-specific Secret consumption and access controls remain pending.

Versioned immutable ConfigMaps, checksum annotations and Kustomize-based generation were studied conceptually but not implemented. Milestone 5 remains partially complete.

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

## Evidence Tracker

| Evidence | Status |
|---|---|
| `screenshots/01-nodes-ready.png` | Captured |
| `screenshots/02-cross-node-curl.png` | Pending |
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
| Cross-node network functionality after worker reboot | Pending validation |
