# Kubernetes Infrastructure Lab

A self-managed, four-node ARM64 Kubernetes cluster built with
K3s to demonstrate infrastructure engineering, Kubernetes
administration, security, observability, disaster recovery,
and automated lifecycle management.

The project covers the complete operational lifecycle of a
Kubernetes environment, from initial infrastructure configuration
to controlled upgrades and failure recovery.

## Project Overview

| Component | Implementation |
|---|---|
| Kubernetes | K3s v1.37.4+k3s1 |
| Infrastructure | One control plane, three workers, dedicated storage server |
| Operating systems | CentOS Stream 10, Rocky Linux 10.2 |
| Architecture | ARM64 |
| Kubernetes node resources | 5 vCPUs and 6 GiB RAM per node |
| Container runtime | containerd |
| Datastore | SQLite via Kine |
| Networking | Flannel VXLAN, CoreDNS, NetworkPolicy |
| Ingress | Traefik, ServiceLB, cert-manager |
| Storage | Local persistent volumes, NFSv4.2 RWX |
| Observability | Prometheus, Grafana, Alertmanager |
| Automation | Ansible, Bash, systemd |
| Recovery | Encrypted backups, isolated restoration |

## Architecture

```mermaid
flowchart TB
    ADMIN["macOS administration workstation<br/>kubectl · Ansible · Git · SSH"]

    subgraph K3S["Four-node ARM64 K3s cluster"]
        CP["Control plane<br/>API server · SQLite"]
        W1["Worker 1"]
        W2["Worker 2"]
        W3["Worker 3"]

        CP --- W1
        CP --- W2
        CP --- W3

        NET["Flannel VXLAN · CoreDNS · NetworkPolicy"]
        W1 --- NET
        W2 --- NET
        W3 --- NET

        INGRESS["Traefik · cert-manager · Private TLS"]
        APPS["NGINX · FastAPI · PostgreSQL"]
        MON["Prometheus · Grafana · Alertmanager"]
        LOCAL[("Node-local persistent volumes")]

        INGRESS --> APPS
        NET --- APPS
        MON -.-> APPS
        MON -.-> NET
        APPS --> LOCAL
        MON --> LOCAL
    end

    subgraph STORAGE["Dedicated Rocky Linux server"]
        NFS[("NFSv4.2 shared storage")]
        BACKUP[("Encrypted backup repository")]
    end

    ADMIN -->|"Kubernetes API"| CP
    ADMIN -->|"Trusted HTTPS"| INGRESS
    ADMIN -.->|"Ansible / SSH"| CP
    ADMIN -.-> W1
    ADMIN -.-> W2
    ADMIN -.-> W3
    ADMIN -.->|"Ansible / SSH"| STORAGE
    NET -->|"NFS client access"| NFS
    CP -->|"Encrypted backups"| BACKUP
    BACKUP -.->|"Independent encrypted copy"| ADMIN
```

The cluster uses a single control plane and a dedicated NFS
server. It is a production-inspired learning environment,
not a highly available production deployment.

See [Cluster Architecture](docs/architecture.md) for network
addressing, resource allocation and implementation details.

## Engineering Capabilities

### Kubernetes Administration

- Multi-node cluster configuration and cross-node Pod networking.
- Declarative Deployments, StatefulSets and Services.
- Scaling, self-healing, rolling updates and rollback.
- Resource requests, limits, health probes and topology spread.
- ConfigMap and Secret lifecycle management.
- Planned node maintenance and controlled failure testing.

### Networking and Security

- Traefik ingress with private CA-backed TLS.
- cert-manager certificate management.
- Default-deny ingress and egress NetworkPolicies.
- Dedicated ServiceAccounts and restricted operator permissions.
- AES-CBC encryption of Kubernetes Secrets at rest.
- Non-root workloads and restricted container security contexts.
- Persistent host firewall configuration and SELinux enforcement.

### Persistent Storage

- Static NFS-backed ReadWriteMany PV/PVC.
- Cross-node shared storage and persistence validation.
- Node-local ReadWriteOnce volumes with Retain reclaim policy.
- Restricted NFS exports, root squashing and dedicated storage identity.
- Validation of local volume scheduling constraints and NFS failure behavior.

### Observability

- Declarative Helm deployment of kube-prometheus-stack.
- Infrastructure and Kubernetes resource metrics.
- PromQL queries, dashboards and custom alerting rules.
- Persistent monitoring data and trusted Grafana HTTPS.
- Alert firing and resolution through controlled workload failures.

### Backup and Disaster Recovery

- Consistent control-plane cold backups.
- Public-key encryption using age and SHA-256 integrity verification.
- Automated control-plane backups using systemd.
- Encrypted backups of five persistent volumes.
- Isolated control-plane restoration using Linux namespaces.
- Selected persistent volume file recovery validation.

### Infrastructure Automation

- Dedicated Ansible inventory and automation identity.
- Reusable infrastructure preflight checks.
- Declarative host configuration and idempotent execution.
- Checksum-verified K3s upgrade artifacts.
- Fresh encrypted backup gate before upgrades.
- Sequential control-plane and worker upgrades.
- Post-upgrade validation and idempotency testing.

## Validation Results

| Engineering exercise | Observed result |
|---|---|
| Cluster operation | Four Kubernetes nodes Ready |
| Application orchestration | Five NGINX, two FastAPI and one PostgreSQL replica |
| NetworkPolicy enforcement | 19 checks passed, zero failures |
| RBAC validation | 30 observer and 10 operator authorization checks |
| Monitoring | 25 healthy scrape targets and 225 healthy rules |
| Persistent storage | Cross-node RWX access and Pod recreation persistence |
| Backup and recovery | Five encrypted PV backups and isolated control-plane restoration |
| Worker failure experiment | 661 of 667 sampled HTTP requests succeeded (99.10%) |
| Control-plane failure | Existing direct cross-worker Pod communication continued |
| Kubernetes upgrade | v1.37.3+k3s1 to v1.37.4+k3s1 |
| Automation | Configuration and upgrade idempotency validated |

These results represent controlled lab experiments, not production
availability guarantees or service-level objectives.

Detailed validation records and screenshots are maintained in the
[Milestone Tracker](docs/milestones.md).

## Application Workloads

The application stack provides realistic workloads for validating
Kubernetes orchestration, networking, security and persistence.

| Workload | Kubernetes resource | Replicas |
|---|---|---|
| NGINX | Deployment | 5 |
| FastAPI | Deployment | 2 |
| PostgreSQL | StatefulSet | 1 |

NGINX and FastAPI are exposed through trusted HTTPS. PostgreSQL
remains internally accessible through a Kubernetes Service.

The application is a validation vehicle; Kubernetes infrastructure
and operations are the primary focus of this project.

## Repository Structure

| Directory | Purpose |
|---|---|
| [manifests/](manifests/) | Declarative Kubernetes resources |
| [ansible/](ansible/) | Infrastructure and lifecycle automation |
| [apps/](apps/) | Application source code |
| [scripts/](scripts/) | Connectivity validation and backup automation |
| [pki/](pki/) | Public PKI artifacts and configuration |
| [docs/](docs/) | Architecture, milestones and operational documentation |
| [screenshots/](screenshots/) | Implementation and validation evidence |

## Operational Documentation

| Document | Description |
|---|---|
| [Cluster Architecture](docs/architecture.md) | Infrastructure design and technical implementation |
| [Project Milestones](docs/milestones.md) | Implementation history and validation evidence |
| [Troubleshooting Log](docs/troubleshooting.md) | Diagnosed incidents and corrective actions |
| [Ansible Operational Guide](ansible/README.md) | Configuration management and upgrade workflows |
| [Cluster Inspection Runbook](docs/runbooks/cluster-inspection.md) | Cluster administration and inspection |
| [Disaster Recovery Runbook](docs/runbooks/disaster-recovery.md) | Backup verification and recovery procedures |
| [Private PKI Guide](docs/security/private-pki.md) | Certificate hierarchy and trusted HTTPS |

## Operational Boundaries

- The control plane and SQLite datastore are not highly available.
- NFS is a single-server dependency.
- Local persistent volumes are bound to individual nodes.
- PostgreSQL and monitoring components use single replicas.
- The application API is intended for trusted lab access.
- Backup recovery objectives are not measured service guarantees.
- Persistent volume backups require manual coordination.
- The Ansible automation identity has broad sudo privileges.
- Automatic upgrade rollback and initial cluster provisioning
  are outside the automation scope.
- Virtual machines are intentionally powered down between sessions.

Private keys, authentication credentials and sensitive backup
contents are maintained outside version control.

## Project Status

Core infrastructure implementation and operational validation
are complete. The repository is maintained as an infrastructure
engineering and Kubernetes operations portfolio project.

See the [project milestones](docs/milestones.md) for implementation
history and completion status.

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
