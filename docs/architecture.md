# Cluster Architecture

## Overview

This project implements a self-managed, four-node Kubernetes lab using k3s. It is designed to demonstrate practical infrastructure engineering, container orchestration, networking, security, observability and operational troubleshooting.

## Infrastructure Inventory

| Node | Role | Internal IP | vCPUs | Assigned RAM | PodCIDR |
|---|---|---|---:|---:|---|
| k3s-cp | Control plane | 192.168.0.71 | 5 | 6 GB | 10.42.0.0/24 |
| k3s-w1 | Worker | 192.168.0.72 | 5 | 6 GB | 10.42.1.0/24 |
| k3s-w2 | Worker | 192.168.0.73 | 5 | 6 GB | 10.42.2.0/24 |
| k3s-w3 | Worker | 192.168.0.74 | 5 | 6 GB | 10.42.3.0/24 |

Each node reports 5721644Ki of memory capacity and allocatable memory (approximately 5.46 GiB). Total reported capacity is 20 vCPUs and 21.83 GiB of memory, including 15 vCPUs and 16.37 GiB on workers.

## Resource Baseline

Measured on 2026-12-12 after the memory upgrade, before application deployment.

| Node | CPU usage | Memory usage | CPU requests | Memory requests |
|---|---:|---:|---:|---:|
| k3s-cp | 141m | 1565Mi | 200m | 140Mi |
| k3s-w1 | 20m | 595Mi | 0 | 0 |
| k3s-w2 | 31m | 618Mi | 0 | 0 |
| k3s-w3 | 21m | 619Mi | 0 | 0 |

Total sampled node usage: 213m CPU and 3397Mi memory. Running system pods consumed 24m CPU and 430Mi memory in a separate sample. These are point-in-time observations, not peak usage or scheduling guarantees.

The macOS host has 36 GiB physical memory and reported zero swap usage at the time of inspection. Host pressure should be reassessed as workloads grow.

## Lab Operating Practices

VMs are intentionally powered down between lab sessions. The operator attributes historical container restarts to these shutdowns; journal correlation was not performed. Pod IPs may change after startup. Continuous availability is not an objective of this lab.

See [Cluster Inspection Runbook](runbooks/cluster-inspection.md) for validation procedures.

## Technology Stack

| Component | Technology |
|---|---|
| Kubernetes distribution | k3s |
| Kubernetes version | v1.37.4+k3s1 |
| Operating system | CentOS Stream 10 |
| CPU architecture | ARM64 |
| Container runtime | containerd |
| Datastore | SQLite |
| Secret encryption at rest | AES-CBC |
| Container networking | Flannel VXLAN |
| DNS | CoreDNS |
| Ingress controller | Traefik |
| Application configuration | Kubernetes ConfigMap |
| LoadBalancer implementation | ServiceLB |
| Default storage provisioner | local-path |
| Shared storage | Static NFS PersistentVolume |
| NFS server | Rocky Linux 10.2 VM |
| NFS protocol | NFSv4.2 over TCP |
| Host firewall | firewalld |
| Administration workstation | macOS |

## Current Cluster Topology

```mermaid
flowchart TD
    MAC["Mac: kubectl, Git, SSH"]

    subgraph Cluster["k3s Cluster"]
        CP["k3s-cp<br/>192.168.0.71<br/>API Server, Scheduler, Controllers"]
        DB[("SQLite")]

        W1["k3s-w1<br/>192.168.0.72"]
        W2["k3s-w2<br/>192.168.0.73"]
        W3["k3s-w3<br/>192.168.0.74"]

        CP --- DB
        W1 --> CP
        W2 --> CP
        W3 --> CP

        CP <-.-> W1
        CP <-.-> W2
        CP <-.-> W3
        W1 <-.-> W2
        W2 <-.-> W3
        W1 <-.-> W3
    end

    MAC -->|"HTTPS TCP 6443"| CP
```

Solid worker connections represent control-plane communication. Dotted connections represent the Flannel VXLAN overlay between cluster nodes.

## NFS Storage Architecture

A dedicated Rocky Linux 10.2 virtual machine provides shared NFS storage independently of the Kubernetes cluster.

| Component | Configuration |
|---|---|
| Server hostname | rocky-server |
| Server IP | 192.168.0.60 |
| Export path | /srv/nfs/k3s-lab |
| Protocol used by clients | NFSv4.2 over TCP |
| Export directory owner | nfs-k3s (UID/GID 20000) |
| Directory permissions | 0770 |
| Anonymous identity | UID/GID 20000 |
| Export root handling | root_squash |
| SELinux | Enforcing |
| Authorized NFS clients | 192.168.0.71, .72, .73, .74 |

### Kubernetes Storage Resources

| Resource | Configuration |
|---|---|
| PersistentVolume | nfs-shared-pv |
| PersistentVolumeClaim | nfs-shared-pvc |
| Namespace | lab-storage |
| Capacity advertised | 5Gi |
| Access mode | ReadWriteMany |
| Reclaim policy | Retain |
| StorageClass | Empty; static provisioning |

### Storage Data Flow

```mermaid
flowchart TD
    subgraph NFS["Dedicated NFS server"]
        SERVER["rocky-server<br/>192.168.0.60"]
        EXPORT["/srv/nfs/k3s-lab<br/>NFSv4.2 over TCP"]
        SERVER --> EXPORT
    end

    subgraph K8S["Four-node k3s cluster"]
        PV["PersistentVolume<br/>nfs-shared-pv"]
        PVC["PersistentVolumeClaim<br/>nfs-shared-pvc"]
        POD2["Workload on k3s-w2"]
        POD3["Workload on k3s-w3"]
        PV --> PVC
        PVC --> POD2
        PVC --> POD3
    end

    EXPORT -->|"NFS mount"| PV
```

The PersistentVolume statically references the NFS export. The PersistentVolumeClaim binds to that volume, allowing workloads on different Kubernetes nodes to access the same filesystem. The `local-path` provisioner remains available for node-local storage and is separate from this NFS implementation.

### NFS Access Controls

- NFS exports are restricted to the four Kubernetes node IP addresses.
- The server firewall restricts NFS TCP port 2049 to those node addresses.
- `root_squash` maps client root requests to the configured anonymous UID/GID 20000.
- The export directory is owned by the dedicated `nfs-k3s` account and group.
- Directory permissions are restricted to owner and group (`0770`).
- SELinux remains enforcing.
- The validated storage workload runs as UID/GID 20000.
- The workload disables privilege escalation, drops all Linux capabilities, uses RuntimeDefault seccomp, and disables automatic ServiceAccount token mounting.

Root-squashed clients share the configured anonymous identity; this is not per-pod authentication or isolation. Non-root clients retain their numeric identities and are subject to normal server-side filesystem permissions.

### Storage Validation

The implementation was validated through:

- NFSv4.2 mounts from all four Kubernetes nodes.
- Successful PV/PVC binding.
- Successful workload read/write operations.
- Data persistence after pod deletion and recreation.
- Shared file access from workloads on `k3s-w2` and `k3s-w3`.
- Root-squash identity mapping and server-side ownership verification.
- Non-root workload execution and file creation using UID/GID 20000.

The 5Gi PersistentVolume capacity is an advertised Kubernetes value, not an enforced NFS filesystem quota. The NFS server remains a single point of failure. Backup, recovery, replication, and high availability are not currently implemented.

## Network Addressing

| Network | CIDR |
|---|---|
| Node underlay | 192.168.0.0/24 |
| Pod network | 10.42.0.0/16 |
| Service network | 10.43.0.0/16 |

## Deployed Application Architecture

The following application infrastructure has been deployed and validated:

- NGINX frontend Deployment in the `lab-app` namespace, configured for five replicas.
- Externalized NGINX configuration using a read-only ConfigMap volume with explicit key selection.
- ClusterIP Service named `nginx-frontend` for internal service discovery.
- Traefik Ingress routing `nginx.lab.test` to the frontend Service.
- k3s ServiceLB providing node-level entry points for HTTP and HTTPS.
- cert-manager issuing application certificates through the private CA hierarchy.
- Private root and intermediate certificate authorities.
- TLS termination at Traefik, with HTTP forwarding to the NGINX Service.
- Diagnostic workloads used to validate service discovery and connectivity.

### Application Traffic Flow

```mermaid
flowchart LR
    CLIENT["Client / macOS"]
    NODE["K3s Node IP:443"]
    SLB["k3s ServiceLB"]
    TRAEFIK["Traefik Ingress Controller"]
    INGRESS["Ingress Rule: nginx.lab.test"]
    SERVICE["nginx-frontend ClusterIP Service"]
    PODS["NGINX Frontend Pods (5 replicas)"]

    CLIENT -->|"HTTPS"| NODE
    NODE --> SLB
    SLB --> TRAEFIK
    TRAEFIK --> INGRESS
    INGRESS --> SERVICE
    SERVICE --> PODS
    TRAEFIK --> APIROUTE["api.lab.test"]
    APIROUTE --> APISVC["fastapi Service"]
    APISVC --> API["FastAPI Pods (2)"]
    API --> DBSVC["postgresql Service"]
    DBSVC --> DB["PostgreSQL StatefulSet (1)"]
    DB --> PVC["RWO PVC"]
```

TLS terminates at Traefik. The backend connection from Traefik to the frontend Service uses HTTP within the cluster.

See [Private PKI and Trusted HTTPS](security/private-pki.md) for the certificate hierarchy, issuance workflow, trust configuration and validation procedures.

## Application Configuration Architecture

The NGINX frontend separates application configuration from its digest-pinned image using a namespace-scoped ConfigMap.

| Component | Configuration |
|---|---|
| Namespace | `lab-app` |
| ConfigMap | `nginx-frontend-config` |
| Key | `default.conf` |
| Pod volume | `nginx-config` |
| Mount path | `/etc/nginx/conf.d` |
| File permissions | `0444` |
| Mount access | Read-only |
| Consumers | Five NGINX replicas |

### Configuration Data Flow

```mermaid
flowchart TD
    GIT["Version-controlled ConfigMap manifest"] -->|kubectl apply| API["Kubernetes API Server"]
    API --> CM["ConfigMap: nginx-frontend-config"]
    CM --> K1["kubelet: k3s-w1"]
    CM --> K2["kubelet: k3s-w2"]
    CM --> K3["kubelet: k3s-w3"]
    K1 -->|Read-only projection| P1["NGINX Pods"]
    K2 -->|Read-only projection| P2["NGINX Pods"]
    K3 -->|Read-only projection| P3["NGINX Pods"]
```

The kubelet projects the selected key into each Pod's volume. Mounting over `/etc/nginx/conf.d` hides the image-provided directory contents for the lifetime of the mount. Explicit key selection restricts projection to `default.conf`. A directory mount rather than `subPath` permits eventual configuration updates.

### Configuration Lifecycle and Activation

Desired configuration in the Kubernetes API, projected configuration in the container filesystem, and active configuration in NGINX process memory are distinct states. Updating the ConfigMap eventually updates the projected files, but NGINX must reload or restart to activate the changes.

| Mechanism | Behaviour |
|---|---|
| Graceful NGINX reload | Activates configuration without Pod replacement or container restart |
| Kubernetes rolling restart | Changes a Pod template annotation and initiates controlled Pod replacement |

The single-replica reload demonstrated runtime inconsistency despite identical mounted files and healthy Pods. A rolling restart restored consistent behaviour across all five replicas. Post-rollout HTTPS and health checks passed; uninterrupted availability during rollout was not measured.

### Health Checks and Least Privilege

Startup and liveness probes use `/healthz`; readiness uses `/`. Automatic ServiceAccount token mounting is disabled because NGINX does not require API access. Configuration is read-only and NGINX version disclosure is suppressed. These controls do not constitute complete workload hardening.

### Configuration Management Limitations

Deployment revisions reference the same mutable ConfigMap and do not preserve its historical contents. Rolling back a Deployment cannot independently restore an earlier configuration version. Versioned immutable ConfigMaps and Kustomize-generated references were studied conceptually but not implemented.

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

## Security

The cluster uses firewalld for host-level traffic filtering. Kubernetes administrator credentials and CA private keys are excluded from version control.

The private PKI implementation includes:

- An encrypted root CA private key maintained locally.
- An intermediate CA used for certificate signing.
- cert-manager integration through a Kubernetes CA Secret.
- Automated issuance and renewal of the NGINX frontend certificate.
- Traefik TLS termination.
- Installation of the public root CA certificate in the macOS System Keychain.

The intermediate CA private key and application TLS private key are held in Kubernetes Secrets and must be protected through appropriate access controls.

The NFS storage backend applies separate network and filesystem access controls. Only the four Kubernetes node addresses are authorized by the export and firewall configuration. Client root is restricted through `root_squash`, with anonymous UID/GID 20000. The dedicated export directory uses `0770` permissions, and SELinux remains enforcing. The validated storage test workload runs as a non-root identity with unnecessary privileges and automatic ServiceAccount token mounting disabled.

The NGINX frontend uses a read-only configuration volume with explicit key selection, disables automatic ServiceAccount token mounting and suppresses version disclosure. Secret encryption at rest is enabled using AES-CBC.

NetworkPolicy is implemented. Production-grade CA recovery procedures remain outstanding.

## Identity and Access Control Architecture

Kubernetes authentication and authorization are separated
through dedicated ServiceAccounts, short-lived tokens,
X.509 client certificates and declarative RBAC policies.

| Identity | Authentication | Authorization |
|---|---|---|
| system:admin | X.509 client certificate | Cluster administration |
| app-observer | Short-lived ServiceAccount token | Application and Node monitoring |
| lab-operator | X.509 client certificate | Monitoring and restricted Deployment scaling |
| fastapi | No automatically mounted API token | No custom RBAC grants |
| nginx-frontend | No automatically mounted API token | No custom RBAC grants |
| postgresql | No automatically mounted API token | No custom RBAC grants |

### Permission Architecture

- The app-observer Role grants read-only access to selected
  workload resources, logs, Services, EndpointSlices and
  Events within lab-app.
- The node-observer ClusterRole grants get, list and watch
  permissions on Nodes.
- Separate RoleBindings and ClusterRoleBindings reuse these
  permissions for the lab-operators group.
- The operator-scale Role restricts scaling permissions
  to the deployments/scale subresource of FastAPI and NGINX.
- Application workloads do not require direct Kubernetes API
  access. Referenced Secrets and ConfigMaps are supplied by
  Kubernetes through the kubelet.

### Credential Management

ServiceAccount authentication was validated using the
TokenRequest API and a temporary isolated kubeconfig.
No permanent ServiceAccount token Secrets were introduced.

Human authentication was validated using a Kubernetes
CertificateSigningRequest with the kube-apiserver-client
signer. The issued certificate had a 24-hour lifetime.

Administrator and operator credentials are maintained
separately outside the repository.

### Security Boundaries

RBAC permissions are additive. Namespace-scoped bindings
do not grant unrestricted cluster-wide access.

Scaling permissions can affect application availability
and resource consumption. Log access can expose sensitive
application information.

RBAC protects Kubernetes API operations; it does not
enforce application network isolation or application-level
authentication. NetworkPolicy provides complementary network-level isolation.

## Network Security Architecture

The application namespace is isolated using seven Kubernetes
NetworkPolicy resources.

Flannel VXLAN provides Pod networking across nodes. The
embedded K3s network policy controller enforces the
declared ingress and egress restrictions.

### Traffic flow

```mermaid
flowchart TD
    Client[HTTPS Client]

    subgraph System[kube-system]
        Traefik[Traefik]
        DNS[CoreDNS]
    end

    subgraph App[lab-app - Default Deny]
        NGINX[NGINX - 5 replicas]
        API[FastAPI - 2 replicas]
        DB[PostgreSQL - 1 replica]
    end

    Client -->|HTTPS 443| Traefik
    Traefik -->|TCP 80| NGINX
    Traefik -->|TCP 8000| API
    API -->|TCP 5432| DB
    API -->|UDP/TCP 53| DNS
```

### Policy inventory

| Policy | Direction | Purpose |
|---|---|---|
| default-deny-ingress | Ingress | Isolate all application Pods |
| default-deny-egress | Egress | Restrict outgoing connections |
| allow-traefik-to-nginx | Ingress | Permit frontend traffic |
| allow-traefik-to-fastapi | Ingress | Permit API traffic |
| allow-fastapi-to-postgresql | Ingress | Permit database connections |
| allow-fastapi-egress-to-postgresql | Egress | Permit API database access |
| allow-fastapi-dns | Egress | Permit API DNS resolution |

### Enforcement model

- Policies are additive.
- Namespace and Pod selectors in the same peer entry
  must both match.
- Both source egress and destination ingress must permit
  a connection when isolated in those directions.
- Return traffic for permitted connections is implicitly allowed.
- Named ingress ports resolve against destination Pod ports.
- NetworkPolicy complements RBAC rather than replacing it.

### Validation

The unrestricted baseline established connectivity from
diagnostic Pods in both application and diagnostic namespaces.

After ingress isolation, all six previously reachable
unauthorized application connections failed while authorized
HTTPS and database traffic remained functional.

Egress validation demonstrated restrictions across same-node
and cross-node connections. Both FastAPI replicas retained
database connectivity while unauthorized connections failed.

The automated enforced-mode validation completed 19 checks
with zero failures and zero errors, followed by successful
diagnostic Pod cleanup.

### Security boundaries

NetworkPolicy provides L3/L4 workload isolation, subject
to Kubernetes networking semantics and node-traffic exceptions.
It does not provide application authentication, encryption
or comprehensive protection against compromised nodes.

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

### Migration and Recovery Points

1. Confirmed that Secret encryption was initially disabled.
2. Stopped k3s and created a protected cold backup of the server state and configuration; restarted the service and verified archive integrity and SHA-256 checksum.
3. Ran `k3s secrets-encrypt enable`, configured `secrets-encryption: true` in `/etc/rancher/k3s/config.yaml`, and restarted k3s.
4. Ran `k3s secrets-encrypt rotate-keys`; the command reported successful key rotation and completed reencryption.
5. Verified encryption status, matching hashes, existing Secret accessibility and application health.
6. Created a second cold backup and verified its archive integrity, checksum and inclusion of the SQLite database, server token and encryption configuration. Restarted k3s and confirmed encryption remained enabled and all four nodes were Ready.

The initial status check before the configuration restart reported a missing node annotation. A subsequent legacy `rotate` invocation was rejected at the `start` stage; the automated `rotate-keys` workflow completed successfully.

Recovery archives are stored in root-only directories under `/root/k3s-backups/`, with archive permissions `0600`. The pre-encryption backup may contain plaintext Secret records; the post-encryption backup includes sensitive encryption key material. Neither archive belongs in Git. These server backups do not include the external NFS filesystem. Historical datastore records and backups may retain earlier plaintext data.

See [k3s Secret Encryption](https://docs.k3s.io/cli/secrets-encrypt) and [Backup and Restore](https://docs.k3s.io/datastore/backup-restore).

## Observability Architecture

The monitoring stack is deployed using kube-prometheus-stack chart
96.9.1 in the `monitoring` namespace. Prometheus Operator manages
Prometheus, Alertmanager and monitoring custom resources.

### Metrics collection and alerting

```text
Kubernetes API -----> kube-state-metrics ----+
Kubelet / cAdvisor -------------------------+
Node Exporter ------------------------------+--> Prometheus
CoreDNS / API server -----------------------+        |
Monitoring component metrics ---------------+        |
                                                     +--> Grafana
                                                     |
                                                     +--> Alertmanager
```

Prometheus discovers scrape targets through Kubernetes resources
and Operator-managed configuration. Node Exporter runs as a
DaemonSet across all four nodes using host networking.

Metrics Server remains installed for Kubernetes resource metrics
and `kubectl top`.

Monitoring is adapted to the single-server k3s SQLite architecture.
Scraping of etcd, kube-proxy, kube-scheduler and
kube-controller-manager is disabled, together with their
corresponding component-specific rules.

### Monitoring storage

| Component | PVC capacity | Access mode | StorageClass |
|---|---:|---|---|
| Prometheus | 10Gi | RWO | local-path-retain |
| Grafana | 2Gi | RWO | local-path-retain |
| Alertmanager | 1Gi | RWO | local-path-retain |

Prometheus uses seven-day time retention and an 8GiB size
retention threshold. The threshold is not a filesystem quota.

Prometheus is scheduled on worker nodes. Its StatefulSet was
validated through Pod replacement, preservation of PVC and PV
identity, and retrieval of historical metrics collected before
replacement.

Grafana uses a Recreate deployment strategy with persistent
node-local storage.

### Grafana access

```text
Administrator
    |
    | Trusted HTTPS
    v
Traefik Ingress
    |
    | Internal HTTP
    v
Grafana ClusterIP Service / Pod
    |
    v
Prometheus
```

Grafana is available at `https://grafana.lab.test` using a
cert-manager Certificate issued by the existing private CA.

Prometheus and Alertmanager remain accessible through internal
Services and administrative port-forwarding.

### Declarative alerting

The custom PrometheusRule `k3s-lab-workload-alerts` monitors
unavailable Deployment replicas in `lab-app` and `lab-diagnostics`.

The rule evaluates every 15 seconds and fires after the condition
persists for one minute.

An isolated Deployment was subjected to an impossible node
selector, producing a sustained difference between desired and
available replicas. Prometheus detected the failure and
Alertmanager received the warning alert.

Removing the scheduling constraint allowed Kubernetes to restore
the workload and the alert to resolve.

The temporary test Deployment was removed after validation.

### Monitoring security

- Dedicated component ServiceAccounts and chart-managed RBAC.
- Projected, rotating ServiceAccount credentials for Prometheus.
- No legacy ServiceAccount token Secrets in the monitoring namespace.
- Grafana administrator credentials supplied through an existing Secret.
- No monitoring NodePort or LoadBalancer Services.
- Grafana exposed through the existing trusted HTTPS ingress.
- Node Exporter TCP 9100 permitted from the trusted lab LAN
  (`192.168.0.0/24`) through persistent firewalld rich rules.

The monitoring namespace does not currently implement dedicated
NetworkPolicies. ClusterIP exposure is not equivalent to network
isolation, and the Node Exporter firewall allowance includes the
entire lab LAN.

### Final operational validation

| Validation | Result |
|---|---:|
| Ready nodes | 4/4 |
| Healthy monitoring Pods | 9/9 |
| Bound monitoring PVCs | 3/3 |
| Healthy scrape targets | 25/25 |
| Rule groups | 31 |
| Alerting rules | 139 |
| Recording rules | 86 |
| Unhealthy rules | 0 |
| Ready application replicas | 8/8 |

At final validation, monitoring Pods consumed approximately
1170Mi of memory and 96m of CPU. These measurements represent
an observed workload snapshot rather than a capacity benchmark.

## Backup and Disaster Recovery Architecture

### Recovery strategy

| Recovery layer | Protection mechanism |
|---|---|
| Desired Kubernetes configuration | Version-controlled manifests and Helm values |
| Kubernetes cluster state | Consistent SQLite cold backup |
| Cluster identity | Server token, PKI and encryption configuration |
| Persistent workload data | Encrypted filesystem archives |
| Infrastructure configuration | Configuration backups and operational documentation |

Recovery objectives:

- Target recovery point objective (RPO): 24 hours.
- Target recovery time objective (RTO): 2 hours.
- Target retention: seven successful daily control-plane recovery points.

These objectives are planning targets, not measured guarantees.

### Backup data flow

```mermaid
flowchart LR
    CP["k3s-cp: SQLite and cluster identity"]
    PV["NFS and node-local volumes"]
    REPO["Rocky Linux backup repository"]
    MAC["macOS encrypted backup copies"]
    KEY["Workstation age identity"]
    REC["Isolated RHEL recovery VM"]

    CP -->|"Cold backup, age encryption, SSH"| REPO
    PV -->|"Coordinated encrypted archives"| REPO
    REPO -->|"Encrypted copies"| MAC
    KEY -->|"Decryption"| MAC
    MAC -->|"Temporary restored state"| REC
```

### Control-plane backup

The k3s service is stopped before archiving the SQLite datastore,
server identity and configuration. The backup script includes
failure-handling logic to restart the service.

Archives preserve numeric ownership, permissions, ACLs,
extended attributes and SELinux metadata.

Backup automation uses:

| Component | Configuration |
|---|---|
| Local staging | /root/k3s-backups |
| Remote repository | /srv/backups/k3s-lab/control-plane |
| Installed scripts | /usr/local/sbin/ |
| Scheduler | k3s-backup.timer |
| Schedule | Daily at 03:00 UTC |
| Missed schedules | Persistent systemd timer |
| Concurrency protection | flock |
| Archive encryption | age |
| Integrity verification | SHA-256 |
| Completion marker | .verified |

The automation verifies the encrypted remote archive before
removing the newly created plaintext archive. It also checks
k3s service availability and node readiness.

### Backup security

The backup repository is root-owned, permission-restricted
and located outside the exported NFS filesystem.

The age private identity is retained on the administration
workstation. Backup hosts receive only the public recipient.

A dedicated SSH authentication key, strict host-key verification,
source restrictions and forwarding restrictions protect backup
transfers. Remote root command execution remains unrestricted.

Backup archives, private identities, kubeconfigs and credentials
must remain outside version control.

### Persistent volume protection

| Volume | Source | Advertised capacity |
|---|---|---:|
| Shared NFS | Rocky Linux server | 5Gi |
| PostgreSQL | k3s-w1 | 5Gi |
| Prometheus | k3s-w1 | 10Gi |
| Grafana | k3s-w3 | 2Gi |
| Alertmanager | k3s-cp | 1Gi |

All five volume archives were encrypted, transferred and verified.
Workload shutdown was coordinated before backing up active
node-local volumes, followed by workload restoration.

NFS recovery validated file contents, ownership, permissions
and SELinux contexts. Grafana archive extraction and restored
directory metadata were also validated.

### Isolated control-plane recovery

See the [Disaster Recovery Runbook](runbooks/disaster-recovery.md) for the operational procedure.

A separate ARM64 RHEL VM was used to recover the encrypted
control-plane backup with the matching k3s binary.

The recovery process used:

- A Linux network namespace without external network connectivity.
- An isolated dummy interface with address 192.0.2.10/32.
- Loopback API access and a non-loopback advertise address.
- A private mount namespace presenting restored files at the
  original /var/lib/rancher/k3s path.
- Agentless k3s operation without joining live workers.
- Restored server identity and Secret encryption configuration.

The VM's administrative SSH connectivity remained available.

| Recovered resource | Count |
|---|---:|
| Namespaces | 9 |
| Node records | 4 |
| Application controllers | 3 |
| PersistentVolumes | 5 |
| PersistentVolumeClaims | 5 |
| Application Secrets | 4 |

The recovered API returned the original application resources,
storage bindings and Secret objects. Recovered node and workload
status fields are historical datastore state, not evidence of
running workloads in the recovery environment.

The temporary recovery process and sensitive restored files
were removed after validation.

### Recovery boundaries

Control-plane backups are automated; persistent volume backups
remain manually coordinated. Retention requires manual management.
The backup repository shares a server with the NFS source.
Off-site protection, offline key custody and full application
disaster recovery require further validation.

## Resilience and Failure Behavior

### Planned maintenance

Worker maintenance was validated using cordon, drain and uncordon.
Existing workloads were evacuated through the Kubernetes eviction
mechanism.

Strict NGINX topology spread constraints prevented replacement Pods
from scheduling during reduced worker capacity. Changing
whenUnsatisfiable from DoNotSchedule to ScheduleAnyway preserved
the placement preference while allowing replica recovery.

### Unplanned worker failure

A worker VM outage demonstrated node health detection, NoExecute
taints, Pod tolerations and controller-driven replacement.

The affected NGINX Pods had 300-second tolerations for not-ready
and unreachable node taints. Replacement replicas were scheduled
on surviving workers.

| Measurement | Observed result |
|---|---|
| Observation window | 23 minutes 10 seconds |
| HTTP requests | 667 |
| Successful requests | 661 |
| Connection timeouts | 6 |
| Sampled success rate | 99.10% |
| Mean successful latency | 17.46 ms |

Service recovery and replica recovery are separate events.
The sampled results do not establish continuous availability
or a production SLA.

### Control-plane failure

Powering off the single control-plane VM made the Kubernetes API
and external HTTPS endpoint unavailable.

Direct CRI access through crictl demonstrated continued
cross-worker Pod communication during the outage. Ten consecutive
internal HTTP probes succeeded across the observed transition.

Existing runtime and networking state can continue operating
without continuous API server connectivity.

This experiment validated direct Pod communication, not complete
application availability or DNS continuity.

### Storage failure

A disposable local-path workload demonstrated that a bound PVC
does not guarantee Pod schedulability. Persistent volume node
affinity constrained the replacement Pod to its original worker.
Restoring scheduling eligibility allowed workload recovery with
persistent data intact.

An NFS service interruption and recovery experiment demonstrated
the dependency of network-backed workloads on external storage.

### Availability boundaries

- The single control plane remains a management-plane failure domain.
- SQLite does not provide a replicated control-plane datastore.
- Single-replica ingress and fixed external addressing limit availability.
- Node-local persistent volumes cannot automatically relocate their data.
- The dedicated NFS server is a separate but non-redundant storage backend.
- Soft topology spread preferences improve scheduling flexibility but
  do not guarantee balanced placement.
- FastAPI retains strict topology spread constraints.
- Backups provide recoverability rather than continuous availability.

Production improvements would include redundant control-plane nodes,
a quorum-based datastore, distributed ingress and DNS, a highly
available external entry point and redundant storage.

## Infrastructure Automation Architecture

Ansible executes from the macOS administration workstation
using a dedicated SSH identity and inventory group variables.

Infrastructure responsibilities are separated into common,
Kubernetes node, NFS server, preflight and upgrade roles.

The automation uses declarative configuration management,
conditional handlers and explicit validation gates.

Upgrade execution stages:

1. Infrastructure preflight.
2. Release compatibility and artifact integrity verification.
3. Fresh encrypted control-plane backup.
4. Control-plane binary replacement and validation.
5. Sequential worker upgrades with cordon and uncordon.
6. Cluster version convergence and final health validation.

The upgrade preserves existing K3s configuration and systemd
service definitions.

The automation account has broad sudo privileges.
Automatic rollback and initial cluster provisioning are
outside the current implementation scope.

Routine preflight treats historical backup failures as advisory
because lab VMs are intentionally powered off when not in use.
Disruptive maintenance requires a fresh successful backup.

## Known Limitations

- The cluster has a single control plane and is not highly available.
- SQLite is used instead of a distributed datastore.
- The default local-path provisioner remains node-local. Shared NFS storage depends on the availability of the dedicated NFS server.
- NFS backup and isolated file recovery are validated; high availability remains unimplemented.
- The advertised NFS PersistentVolume capacity is not enforced as a filesystem quota.
- Application-level security controls remain outstanding.
- Monitoring uses single replicas and node-local persistent storage without high availability.
- Monitoring network isolation and external alert receivers remain outside the current implementation scope.
- Cross-node networking and operational continuity validated through repeated VM shutdown/startup cycles and subsequent application integration tests.
- Reported allocatable memory equals capacity; no effective memory deduction is reflected.
- Six of eight running system pods were classified as BestEffort at baseline.

## References

- https://docs.k3s.io/
- https://docs.k3s.io/datastore
- https://docs.k3s.io/networking
- https://kubernetes.io/docs/
