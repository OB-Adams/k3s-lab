# k3s-lab

A practical, self-managed Kubernetes infrastructure lab built with k3s on four ARM64 virtual machines. The project demonstrates cluster administration, workload orchestration, service discovery, application configuration management, Secret encryption at rest, ingress traffic management, private certificate authority operations, trusted HTTPS, and shared persistent storage.

The repository is maintained as an evidence-based infrastructure engineering portfolio: implementation is performed incrementally, validated against the running cluster, documented, and committed to Git.

## Project Objectives

- Build and operate a multi-node k3s cluster.
- Understand Kubernetes resources, scheduling, networking, and service discovery.
- Deploy and operate application workloads using declarative manifests.
- Validate scaling, self-healing, rolling updates, and rollback.
- Manage application configuration independently of container images using Kubernetes ConfigMaps.
- Protect Kubernetes Secrets at rest using AES-CBC encryption.
- Expose an internal application through Traefik Ingress.
- Implement private CA-backed TLS with cert-manager.
- Implement shared persistent storage using NFS-backed PersistentVolumes and PersistentVolumeClaims.
- Maintain reproducible documentation, operational procedures, and implementation evidence.

## Infrastructure

| Node | Role | Internal IP | Architecture | Pod CIDR |
|---|---|---|---|---|
| `k3s-cp` | Control plane | `192.168.0.71` | ARM64 | `10.42.0.0/24` |
| `k3s-w1` | Worker | `192.168.0.72` | ARM64 | `10.42.1.0/24` |
| `k3s-w2` | Worker | `192.168.0.73` | ARM64 | `10.42.2.0/24` |
| `k3s-w3` | Worker | `192.168.0.74` | ARM64 | `10.42.3.0/24` |

| Component | Configuration |
|---|---|
| Kubernetes distribution | k3s |
| Kubernetes version observed | `v1.37.4+k3s1` |
| Operating system | CentOS Stream 10 |
| Architecture | ARM64 |
| Container runtime | containerd |
| Datastore | SQLite |
| Secret encryption at rest | AES-CBC |
| Pod networking | Flannel VXLAN |
| Cluster DNS | CoreDNS |
| Ingress controller | Traefik |
| LoadBalancer implementation | k3s ServiceLB |
| Default storage provisioner | local-path |
| Shared persistent storage | Static NFS PersistentVolume (NFSv4.2) |
| Host firewall | firewalld |
| Administration workstation | macOS |

The cluster uses a single control plane and is a learning environment rather than a highly available production cluster. Virtual machines are intentionally powered down between lab sessions.

## Cluster Topology

```mermaid
flowchart TD
    MAC["macOS workstation<br/>kubectl, Git, SSH"]
    subgraph CLUSTER["Four-node k3s cluster"]
        CP["k3s-cp<br/>192.168.0.71<br/>Control plane"]
        W1["k3s-w1<br/>192.168.0.72"]
        W2["k3s-w2<br/>192.168.0.73"]
        W3["k3s-w3<br/>192.168.0.74"]
        DB[("SQLite datastore")]
        CP --- DB
        W1 --> CP
        W2 --> CP
        W3 --> CP
        W1 <-.-> W2
        W2 <-.-> W3
        W1 <-.-> W3
    end
    MAC -->|"Kubernetes API :6443"| CP
```

The node underlay network is `192.168.0.0/24`. The pod network is `10.42.0.0/16`, and the service network is `10.43.0.0/16`.

## Deployed Application Stack

The `lab-app` namespace hosts an NGINX frontend, a FastAPI API and a PostgreSQL database.

| Component | Technology / Resource | Purpose | Status |
|---|---|---|---|
| Frontend | NGINX Deployment | Web serving | Deployed; five replicas validated |
| API | FastAPI Deployment | Stateless application workload | Two replicas validated |
| Database | PostgreSQL StatefulSet | Persistent application data | One replica; reconciliation validated |
| Configuration management | Kubernetes ConfigMap | Externalized NGINX configuration | Validated |
| Internal access | ClusterIP Service | Stable service address and discovery | Validated |
| Endpoint tracking | EndpointSlices | Tracks ready frontend endpoints | Validated |
| Ingress | Traefik | HTTP/HTTPS host-based routing | Validated |
| Load balancing | k3s ServiceLB | Node-level entry points for Traefik | Validated |
| Certificate management | cert-manager | Certificate issuance and renewal | Operational |
| Private PKI | OpenSSL root and intermediate CA | Internal certificate trust hierarchy | Implemented |
| Diagnostics | BusyBox diagnostic pod | DNS and HTTP connectivity tests | Validated |

The frontend and API are reachable through their ClusterIP Services and trusted HTTPS hostnames `nginx.lab.test` and `api.lab.test`. PostgreSQL is accessed internally through its client Service.

### Application traffic flow

```mermaid
flowchart LR
    CLIENT["Client / macOS"]
    NODE["K3s node IP :443"]
    SLB["k3s ServiceLB"]
    TRAEFIK["Traefik"]
    ROUTE["Ingress rule<br/>nginx.lab.test"]
    SERVICE["nginx-frontend<br/>ClusterIP Service"]
    PODS["NGINX pods<br/>5 replicas"]

    CLIENT -->|"HTTPS"| NODE
    NODE --> SLB
    SLB --> TRAEFIK
    TRAEFIK --> ROUTE
    ROUTE --> SERVICE
    SERVICE --> PODS
    TRAEFIK --> APIROUTE["api.lab.test"]
    APIROUTE --> APISVC["fastapi Service"]
    APISVC --> API["FastAPI Pods (2)"]
    API --> DBSVC["postgresql Service"]
    DBSVC --> DB["PostgreSQL StatefulSet (1)"]
    DB --> PVC["RWO PVC"]
```

TLS terminates at Traefik. Traefik forwards HTTP traffic to the NGINX Service inside the cluster.

## Application Configuration Management

The NGINX frontend uses a mutable ConfigMap to manage application configuration independently of its digest-pinned container image.

| Component | Configuration |
|---|---|
| ConfigMap | `nginx-frontend-config` |
| Namespace | `lab-app` |
| Configuration key | `default.conf` |
| Mount directory | `/etc/nginx/conf.d` |
| Volume access | Read-only |
| File permissions | `0444` |
| Activation | Graceful reload or rolling restart |

### Configuration validation

- NGINX syntax validated using a temporary Pod with the same digest-pinned image.
- Configuration integrated through a controlled rolling update.
- Configuration updates propagated to all five replicas across three worker nodes without Pod replacement.
- A single-replica graceful reload demonstrated the distinction between projected and active configuration without container restart.
- A Kubernetes rolling restart restored consistent configuration across all five replicas.
- Trusted HTTPS and the health endpoint remained functional after rollout.

### Security and operational controls

- Read-only configuration volume with explicit key selection.
- Automatic ServiceAccount token mounting disabled for the frontend.
- NGINX version disclosure suppressed using `server_tokens off`.
- Startup and liveness probes use `/healthz`; readiness retains `/`.

Mutable ConfigMap updates do not automatically trigger a Deployment rollout or NGINX reload. Deployment rollback does not restore earlier contents of the same ConfigMap. Versioned immutable ConfigMaps and automated activation remain future enhancements. Application-specific Secrets are validated as described below.

## Application Secret Management and Integration

The `lab-app` namespace hosts five NGINX replicas, two FastAPI replicas and a single PostgreSQL StatefulSet replica. FastAPI uses a digest-pinned ARM64 image published to GHCR, with source under `apps/fastapi/`.

- ConfigMap `fastapi-config` supplies database host, port and name; the Downward API supplies Pod and node identity.
- Separate administrator and application Secrets provide database credentials. FastAPI mounts only the application Secret, read-only, with explicit key selection.
- Secret rotation was validated using temporary workloads: environment variables retained the original credential while the mounted Secret volume eventually received the new value. Updating a Kubernetes Secret does not itself rotate an existing database role password.
- FastAPI and PostgreSQL run as non-root users with read-only root filesystems, privilege escalation disabled, all capabilities dropped, RuntimeDefault seccomp and automatic ServiceAccount token mounting disabled.
- FastAPI uses process-level startup/liveness probes and database-aware readiness. Its two replicas were scheduled on different workers.
- PostgreSQL uses a governing headless Service, a client ClusterIP Service and a 5Gi RWO claim provisioned through `local-path-retain` (WaitForFirstConsumer, Retain). The volume is node-local; advertised capacity is not an enforced quota.
- Traefik serves `api.lab.test` and `nginx.lab.test` using separate certificates issued by `k3s-lab-ca-issuer`. Both HTTPS routes were verified without bypassing certificate verification.

### Runtime validation

On 2026-12-17/18, internal Service requests reached both FastAPI replicas (12 and 18 of 30 requests). Database readiness, record creation (HTTP 201) and retrieval succeeded. Deleting `postgresql-0` triggered automatic recreation with the same name, a different UID and IP, and unchanged PVC and PV identities on `k3s-w1`. Record ID 1 survived, application readiness recovered and both FastAPI containers retained zero restarts.

The test demonstrates Pod reconciliation and data persistence, not uninterrupted availability or node-failure recovery. The database is single-replica, its storage is node-bound, and the API has no application-level authentication. RBAC and NetworkPolicy are implemented. Credentials and private keys remain outside Git.

## Role-Based Access Control

The cluster implements least-privilege access through dedicated
workload identities, namespace-scoped permissions and restricted
human operator access.

- FastAPI, NGINX and PostgreSQL use dedicated ServiceAccounts
  without custom API permission grants.
- Automatic token mounting is disabled and token absence was
  verified inside all eight application Pods.
- The application observer uses short-lived ServiceAccount
  tokens for read-only application and Node monitoring.
- Human operator access uses a separate X.509 client certificate
  and group-based RBAC.
- Operators can scale only the FastAPI and NGINX Deployments
  without permission to modify their Pod templates.
- Secret access, Pod execution, RBAC modification and access
  to unrelated namespaces are restricted for observer and
  operator identities.

Validation included 30 observer authorization checks, 10
operator authorization checks, authenticated API requests,
and successful FastAPI scaling from two to three replicas
and back to two.

Credentials and private keys remain outside version control.

## NetworkPolicy and Microsegmentation

The application namespace (`lab-app`) uses default-deny ingress
and egress policies with explicit workload-level allowances.

K3s provides NetworkPolicy enforcement through its embedded
kube-router network policy controller, while Flannel VXLAN
provides inter-node Pod networking.

### Permitted application traffic

| Source | Destination | Protocol / Pod port |
|---|---|---|
| Traefik | NGINX | TCP 80 |
| Traefik | FastAPI | TCP 8000 |
| FastAPI | PostgreSQL | TCP 5432 |
| FastAPI | CoreDNS | UDP/TCP 53 |

Policies use namespace and Pod label selectors to identify
permitted peers. Response traffic for allowed connections
is implicitly permitted.

### Automated connectivity validation

Seven declarative NetworkPolicies are maintained under
`manifests/networkpolicy/`.

The reusable validation suite discovers resource addresses
dynamically, creates restricted temporary diagnostic Pods,
tests expected connectivity and removes its test resources
on exit.

Run from the repository root using an authorized kubeconfig:

```bash
./scripts/validate-networkpolicy.sh enforced
```

The enforced configuration passed all 19 connectivity checks
with zero failures and zero errors.

Validation covered same-namespace and cross-namespace
isolation, default-deny egress, selective FastAPI connectivity,
trusted HTTPS and application endpoint availability.

The script also provides `baseline` and `ingress` modes.
These modes do not modify existing policies.

### Validation evidence

- [Connectivity baseline](screenshots/35-networkpolicy-connectivity-baseline.png)
- [Ingress enforcement](screenshots/36-networkpolicy-ingress-enforcement.png)
- [Automated final validation](screenshots/37-networkpolicy-final-validation.png)

## Secret Encryption at Rest

On 2026-12-16, the existing single-server k3s cluster was migrated from unencrypted Secret storage to AES-CBC encryption at rest. The Kubernetes API server encrypts Secret payloads before persistence through Kine to SQLite and decrypts them for authorized API requests.

| Component | Configuration |
|---|---|
| Encryption provider | AES-CBC |
| Server configuration | `/etc/rancher/k3s/config.yaml` |
| Persistent setting | `secrets-encryption: true` |
| Datastore | SQLite via Kine |
| Encryption status | Enabled |
| Rotation stage | `reencrypt_finished` |
| Server encryption hashes | All hashes match |

The migration was protected by a cold backup and followed by automated key rotation and reencryption. Encryption remained enabled after service restarts. All 15 existing Secrets remained accessible, all four nodes reported Ready, and the NGINX frontend, certificate management, trusted HTTPS and NFS claim remained operational.

Encryption at rest complements access controls; it does not prevent authorized API clients from reading Secrets or protect against compromise of the server and its encryption keys. Backups and encryption key material must remain protected and outside Git.

## Persistent Storage

The cluster uses two storage approaches:

- `local-path` remains available for dynamically provisioned node-local storage; `local-path-retain` provisions the PostgreSQL RWO volume with Retain reclaim policy.
- A statically provisioned NFS PersistentVolume provides shared storage across Kubernetes nodes.

### NFS storage architecture

A dedicated Rocky Linux 10.2 VM (`rocky-server`, `192.168.0.60`) provides NFSv4.2 storage independently of the Kubernetes nodes.

| Component | Configuration |
|---|---|
| NFS server | `192.168.0.60` (`rocky-server`) |
| Export | `/srv/nfs/k3s-lab` |
| Protocol used by clients | NFSv4.2 over TCP |
| PersistentVolume | `nfs-shared-pv` |
| PersistentVolumeClaim | `nfs-shared-pvc` |
| Namespace | `lab-storage` |
| Capacity advertised to Kubernetes | 5Gi |
| Access mode | ReadWriteMany |
| Reclaim policy | Retain |
| Provisioning | Static |
| StorageClass | Empty; no dynamic provisioner is selected |

The PersistentVolume references the NFS export directly. The PersistentVolumeClaim binds to that volume, and workloads mount the claim through their pod specifications. The empty StorageClass is intentional for this statically provisioned volume.

### Storage validation

The implementation was validated through:

- Successful NFSv4.2 mounts from all four Kubernetes nodes.
- Successful PersistentVolume and PersistentVolumeClaim binding.
- Successful workload reads and writes.
- Data surviving deletion and recreation of a pod.
- Shared file access from workloads running on `k3s-w2` and `k3s-w3`.
- Verification of server-side file ownership.
- Successful non-root workload execution using UID/GID 20000.

### NFS security and least privilege

The NFS export is restricted to the four Kubernetes node IP addresses through NFS export rules. The server firewall allows NFS TCP port 2049 from those node addresses.

Additional controls include:

- `root_squash` prevents client root from retaining root privileges on the NFS server.
- `anonuid=20000` and `anongid=20000` map root-squashed requests to a dedicated storage identity.
- The export directory is owned by `nfs-k3s:nfs-k3s` (UID/GID 20000) with permissions `0770`.
- SELinux remains enforcing.
- The storage test workload runs as a non-root user with UID/GID 20000.
- Privilege escalation is disabled and all Linux capabilities are dropped.
- RuntimeDefault seccomp is enabled.
- Automatic ServiceAccount token mounting is disabled for the storage test workload.

Root-squashed requests share the configured anonymous identity. This does not provide individual pod authentication or isolation. Non-root clients retain their numeric identities and are subject to normal server-side filesystem permissions.

### Storage limitations

The 5Gi capacity is advertised to Kubernetes; it is not an enforced NFS filesystem quota. Actual capacity and any quota enforcement remain responsibilities of the NFS server and its filesystem configuration.

The NFS server is a separate single-server dependency. Its failure or unavailability affects workloads requiring this storage. Encrypted NFS backups and isolated file recovery are validated. High availability, replication and automated volume backups remain outside the current implementation.

The `Retain` reclaim policy preserves the backing storage when the PersistentVolume is released. It does not replace an independent backup strategy.

## Private PKI and Trusted HTTPS

The internal application uses a private certificate authority hierarchy:

```text
K3s Lab Root CA
    |
    | signs
    v
K3s Lab Intermediate CA
    |
    | issues through cert-manager
    v
nginx.lab.test certificate
    |
    | stored in Kubernetes TLS Secret
    v
Traefik HTTPS Ingress
```

The root CA certificate is installed in the macOS System Keychain as a trust anchor. cert-manager uses a `ClusterIssuer` backed by the intermediate CA Secret to issue the frontend certificate. Traefik presents that certificate for HTTPS connections to `nginx.lab.test`.

The implementation was validated by checking the certificate chain with OpenSSL and making an HTTPS request without disabling certificate verification.

Detailed setup, certificate handling, validation commands, and limitations are documented in [Private PKI and Trusted HTTPS](docs/security/private-pki.md).

**Security boundary:** private CA keys, Kubernetes credentials, and TLS private keys must not be committed. The public CA certificates and OpenSSL configuration files are suitable for repository documentation and reproducibility. The private CA is for this internal lab and is not a substitute for a production PKI design, protected key custody, backup, revocation, and recovery procedures.

## Observability and Monitoring

The cluster runs a Helm-managed kube-prometheus-stack deployment
(chart 96.9.1) in the dedicated `monitoring` namespace.

| Component | Responsibility |
|---|---|
| Prometheus Operator | Declarative monitoring configuration and reconciliation |
| Prometheus | Metrics collection, storage and rule evaluation |
| Grafana | Kubernetes and infrastructure dashboards |
| Alertmanager | Alert receipt, grouping and routing |
| kube-state-metrics | Kubernetes resource-state metrics |
| Node Exporter | Host-level CPU, memory, filesystem and network metrics |

### Implementation and validation

- Version-pinned Helm deployment with declarative values.
- Kubernetes API discovery and 25 healthy scrape targets.
- Persistent storage for Prometheus, Grafana and Alertmanager.
- Historical metrics retained after Prometheus Pod replacement.
- Trusted Grafana HTTPS at `https://grafana.lab.test`.
- PromQL exercises covering infrastructure and workload metrics.
- Custom PrometheusRule discovery and automatic reconciliation.
- Controlled scheduling failure, alert delivery and workload recovery.
- Dedicated ServiceAccounts and projected Prometheus credentials.
- Source-restricted, persistent Node Exporter firewall rules.

Final validation confirmed four Ready nodes, nine healthy monitoring
Pods, three Bound PVCs and 225 healthy Prometheus rules.

Monitoring manifests and Helm values are maintained under
[`manifests/monitoring/`](manifests/monitoring/).

See [Cluster Architecture](docs/architecture.md) for implementation
details and [Project Milestones](docs/milestones.md) for validation evidence.

## Backup and Disaster Recovery

The lab implements layered recovery covering declarative
configuration, Kubernetes control-plane state, cluster identity
and persistent workload data.

- Consistent SQLite cold backups with automatic service restart.
- Protection of server tokens, certificates and encryption keys.
- Public-key backup encryption using age.
- SHA-256 integrity verification before and after transfer.
- Dedicated backup repository on the Rocky Linux storage server.
- Encrypted backup copies retained on the administration workstation.
- Dedicated SSH backup identity with source and forwarding restrictions.
- Encrypted backups of all five persistent volumes.
- Isolated NFS and Grafana file recovery validation.
- Automated daily control-plane backups using a systemd timer.
- Successful control-plane recovery on a separate RHEL VM using
  Linux network and mount namespaces.

Recovery validation confirmed nine namespaces, four node records,
three application controllers, five PVs, five PVCs and four
application Secrets.

Backup scripts and systemd definitions are maintained under
[`scripts/backup/`](scripts/backup/).

The recovery exercise validates control-plane restoration and
selected volume extraction, rather than full workload failover.

## Resilience and Failure Testing

Controlled failure experiments validated Kubernetes scheduling,
reconciliation, workload persistence and infrastructure dependencies.

- Planned worker maintenance using cordon, drain and uncordon.
- Unplanned worker failure and automatic replica recovery.
- Control-plane failure with continued cross-worker Pod communication.
- Local persistent volume scheduling constraints and data persistence.
- External NFS storage failure and recovery.

The worker failure experiment recorded 661 successful HTTP requests
out of 667 sampled requests (99.10%), with six connection timeouts.

NGINX topology spread constraints were changed from strict enforcement
to preferred placement to prioritize replica availability during
reduced worker capacity.

The experiments distinguish Kubernetes self-healing from end-to-end
high availability.

## Infrastructure Automation and Lifecycle Management

A dedicated Ansible project manages the four Kubernetes nodes
and the NFS storage server.

- Dedicated automation identity with SSH host verification.
- Reusable infrastructure and Kubernetes preflight validation.
- Declarative host configuration and idempotent execution.
- Checksum-verified ARM64 upgrade artifacts.
- Encrypted backup gate before disruptive maintenance.
- Sequential control-plane and worker upgrades.
- Post-upgrade workload and infrastructure validation.

The cluster was upgraded from `v1.37.3+k3s1` to
`v1.37.4+k3s1`, followed by idempotency validation.

See the [Ansible operational guide](ansible/README.md).

## Repository Structure

```text
k3s-lab/
├── README.md
├── .gitignore
├── docs/
│   ├── architecture.md
│   ├── milestones.md
│   ├── troubleshooting.md
│   ├── runbooks/
│   │   ├── cluster-inspection.md
│   │   └── disaster-recovery.md
│   └── security/
│       └── private-pki.md
├── apps/
│   └── fastapi/
├── manifests/
│   ├── 00-namespaces/
│   ├── cert-manager/
│   ├── database/
│   ├── fastapi/
│   ├── frontend/
│   ├── ingress/
│   ├── monitoring/
│   ├── networkpolicy/
│   ├── rbac/
│   └── storage/
├── pki/
│   ├── root/
│   │   ├── certs/
│   │   └── openssl-root.cnf
│   └── intermediate/
│       ├── certs/
│       ├── csr/
│       └── openssl-intermediate.cnf
├── scripts/
│   ├── backup/
│   ├── lib/
│   └── validate-networkpolicy.sh
└── screenshots/
```

Private-key directories and generated sensitive files are intentionally omitted from this illustrative tree and excluded from version control.

## Project Roadmap

| Milestone | Description | Status |
|---|---|---|
| 0 | Cluster baseline and networking | Complete |
| 1 | Repository scaffolding and architecture | Complete |
| 2 | kubectl fluency and cluster inspection | Complete |
| 3 | Workloads, Services, scaling, self-healing and rolling updates | Complete |
| 4 | Persistent storage | Complete |
| 5 | ConfigMaps and Secrets | Complete |
| 6 | Ingress and private TLS | Complete |
| 7 | Role-Based Access Control | Complete |
| 8 | NetworkPolicy | Complete |
| 9 | Observability | Complete |
| 10 | Backup and restore | Complete |
| 11 | Failure drills | Complete |
| 12 | k3s upgrades and Ansible automation | Complete |
| 13 | Final review and portfolio packaging | Planned |

Detailed progress and validation evidence are maintained in the [Milestone Tracker](docs/milestones.md).

## Engineering Principles

- Declarative infrastructure configuration.
- Version-controlled manifests and documentation.
- Least-privilege access.
- Secure credential and private-key handling.
- Incremental implementation and validation.
- Evidence-based troubleshooting.
- Manual implementation before automation.
- Reproducible operational procedures.
- Conventional Commits for change tracking.

## Cluster Access and Validation

An authorized kubeconfig and a working cluster connection are required.

```bash
kubectl config current-context
kubectl get nodes -o wide
kubectl get pods -A
kubectl get namespaces
```

Kubernetes administrator credentials and local kubeconfig files are excluded from version control. Do not copy credentials or private keys into the repository.

## Known Limitations

This is a production-inspired learning environment, not a production deployment.

- The single control-plane node is a single point of failure.
- SQLite does not provide a distributed, highly available datastore.
- `local-path` storage is node-local; the NFS backend provides shared storage but depends on a single server.
- NFS backup and isolated file recovery are validated; NFS remains a single-server dependency.
- The advertised 5Gi NFS PersistentVolume capacity is not an enforced filesystem quota.
- Mutable ConfigMap changes require explicit application reload or workload replacement; Deployment rollback does not restore previous ConfigMap contents.
- PostgreSQL is single-replica with node-local storage; the API is intended for trusted lab access and has no application-level authentication.
- Monitoring components use single replicas and node-local persistent storage; monitoring is not highly available.
- Alert delivery is validated through Alertmanager; external notification receivers are outside the current lab scope.
- NetworkPolicy provides L3/L4 isolation, not application-level authentication.
- Cross-node networking and operational continuity validated through repeated VM shutdown/startup cycles and subsequent application integration tests.
- The private CA does not yet have a production-grade key custody, revocation, backup, and recovery process.

Backup recovery objectives are targets rather than measured
service guarantees. Persistent volume backups require manual
coordination, and retention is not automatically enforced.
The backup repository and NFS service share a server; workstation
copies improve separation but do not establish off-site protection.

## Documentation

- [Cluster Architecture](docs/architecture.md)
- [Project Milestones](docs/milestones.md)
- [Troubleshooting Log](docs/troubleshooting.md)
- [Cluster Inspection Runbook](docs/runbooks/cluster-inspection.md)
- [Disaster Recovery Runbook](docs/runbooks/disaster-recovery.md)
- [Private PKI and Trusted HTTPS](docs/security/private-pki.md)

## Evidence

Implementation screenshots are maintained in the [screenshots directory](screenshots/). The milestone tracker identifies captured evidence and outstanding validation items.

## References

- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [k3s Documentation](https://docs.k3s.io/)
- [cert-manager Documentation](https://cert-manager.io/docs/)
- [Traefik Documentation](https://doc.traefik.io/traefik/)
- [OpenSSL Documentation](https://docs.openssl.org/)
- [Ansible Documentation](https://docs.ansible.com/)
- [Prometheus Documentation](https://prometheus.io/docs/)
- [Grafana Documentation](https://grafana.com/docs/)

## License

This project is licensed under the [Apache License, Version 2.0](LICENSE). See the `LICENSE` file for the complete terms.

## Project Status

Actively under development as a practical infrastructure engineering and Kubernetes operations portfolio project.
