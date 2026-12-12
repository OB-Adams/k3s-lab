# k3s Lab | Kubernetes Infrastructure Engineering

A hands-on Kubernetes infrastructure engineering project focused on deploying, securing, operating, monitoring and troubleshooting a self-managed, multi-node k3s cluster.

The project follows an incremental, milestone-driven approach, prioritizing infrastructure fundamentals, declarative configuration, reproducibility, security and operational reliability.

## Project Objectives

- Build and operate a multi-node Kubernetes cluster.
- Understand Kubernetes architecture and internal components.
- Manage containerized applications using declarative manifests.
- Implement persistent storage and application configuration.
- Secure workloads through RBAC, NetworkPolicy and TLS.
- Implement infrastructure and application observability.
- Perform backup, restoration and failure recovery exercises.
- Automate infrastructure management using Ansible.
- Document architectural decisions and troubleshooting procedures.

## Infrastructure

| Component | Specification |
|---|---|
| Kubernetes distribution | k3s |
| Kubernetes version | v1.37.3+k3s1 |
| Operating system | CentOS Stream 10 |
| CPU architecture | ARM64 |
| Control plane nodes | 1 |
| Worker nodes | 3 |
| CPU capacity | 5 vCPUs per node; 20 total |
| Assigned VM memory | 6 GB per node |
| Reported Kubernetes memory | 5.46 GiB per node; 21.83 GiB total |
| Container runtime | containerd |
| Datastore | SQLite |
| CNI | Flannel VXLAN |
| Cluster DNS | CoreDNS |
| Ingress controller | Traefik |
| Load balancer | ServiceLB |
| Storage provisioner | local-path |
| Host firewall | firewalld |
| Administration workstation | macOS |

## Cluster Topology

```mermaid
flowchart TD
    MAC["macOS<br/>kubectl · Git · SSH"]

    subgraph Cluster["k3s Cluster"]
        CP["k3s-cp<br/>Control Plane"]
        DB[("SQLite")]
        W1["k3s-w1<br/>Worker"]
        W2["k3s-w2<br/>Worker"]
        W3["k3s-w3<br/>Worker"]

        CP --- DB
        W1 --> CP
        W2 --> CP
        W3 --> CP

        W1 <-.-> W2
        W2 <-.-> W3
        W1 <-.-> W3
        CP <-.-> W1
        CP <-.-> W2
        CP <-.-> W3
    end

    MAC -->|"HTTPS :6443"| CP
```

For detailed infrastructure and networking information, see [Cluster Architecture](docs/architecture.md).

## Planned Application Stack

The cluster will host a multi-tier application environment to demonstrate practical Kubernetes workload management.

| Component | Technology | Purpose |
|---|---|---|
| Frontend | NGINX | Web serving and reverse proxy |
| Backend | Python FastAPI | REST API and application logic |
| Database | PostgreSQL | Persistent application data |
| Diagnostics | BusyBox and Netshoot | Network and DNS troubleshooting |
| Monitoring | Prometheus | Metrics collection |
| Visualization | Grafana | Infrastructure and application dashboards |
| Alerting | Alertmanager | Operational notifications |
| Automation | Ansible | Infrastructure configuration management |

Application components will be introduced progressively throughout the project.

## Repository Structure

```text
k3s-lab/
├── README.md
├── .gitignore
├── docs/
│   ├── architecture.md
│   ├── milestones.md
│   ├── troubleshooting.md
│   └── runbooks/
│       └── cluster-inspection.md
├── manifests/
│   ├── 00-namespaces/
│   ├── frontend/
│   ├── backend/
│   ├── database/
│   ├── diagnostics/
│   ├── ingress/
│   ├── rbac/
│   ├── networkpolicies/
│   └── monitoring/
├── scripts/
└── screenshots/
```

The repository structure will evolve as additional components are implemented. Empty directories may not appear in Git until they contain tracked files.

## Project Roadmap

| Milestone | Description | Status |
|---|---|---|
| 0 | Cluster baseline and networking | Operational; evidence pending |
| 1 | Repository scaffolding and architecture | Completed |
| 2 | kubectl fluency and cluster inspection | Completed |
| 3 | Workloads, Services and rolling updates | Planned |
| 4 | Persistent storage | Planned |
| 5 | ConfigMaps and Secrets | Planned |
| 6 | Ingress and TLS | Planned |
| 7 | Role-Based Access Control | Planned |
| 8 | NetworkPolicy | Planned |
| 9 | Observability | Planned |
| 10 | Backup and restore | Planned |
| 11 | Failure drills | Planned |
| 12 | Cluster upgrades and Ansible automation | Planned |
| 13 | Final review and portfolio packaging | Planned |

Detailed progress is maintained in the [Milestone Tracker](docs/milestones.md).

## Engineering Principles

- Declarative infrastructure configuration.
- Version-controlled manifests and documentation.
- Least-privilege access.
- Secure credential management.
- Incremental implementation and validation.
- Evidence-based troubleshooting.
- Manual implementation before automation.
- Reproducible operational procedures.
- Conventional Commits for change tracking.

## Cluster Access and Validation

An authorized kubeconfig is required to interact with the cluster.

```bash
kubectl config current-context
kubectl get nodes -o wide
kubectl get pods -A
kubectl get namespaces
```

Authentication credentials and private keys are not included in this repository.

## Security Considerations

- Host-level traffic filtering using firewalld.
- Kubernetes authentication credentials excluded from version control.
- Restricted access to sensitive configuration files.
- No unnecessary exposure of internal cluster services.
- Workload-level security controls introduced through subsequent milestones.

## Known Limitations

This project is a production-inspired learning environment, not a production deployment.

- A single control plane represents a single point of failure.
- SQLite does not provide a distributed, highly available datastore.
- Local-path persistent storage is tied to individual nodes.
- Application workloads and advanced security controls are still under development.
- Cross-node connectivity screenshot and post-reboot connectivity validation remain outstanding.

## Documentation

- [Cluster Architecture](docs/architecture.md)
- [Project Milestones](docs/milestones.md)
- [Troubleshooting Log](docs/troubleshooting.md)
- [Cluster Inspection Runbook](docs/runbooks/cluster-inspection.md)

The cluster inspection runbook records the initial resource baseline. Further recovery procedures will be added as the project progresses.

## References

- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [k3s Documentation](https://docs.k3s.io/)
- [Ansible Documentation](https://docs.ansible.com/)
- [Prometheus Documentation](https://prometheus.io/docs/)
- [Grafana Documentation](https://grafana.com/docs/)

## Project Status

Actively under development as a practical infrastructure engineering and Kubernetes operations portfolio project.
