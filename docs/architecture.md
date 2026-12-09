# Cluster Architecture

## Overview

This project implements a self-managed, four-node Kubernetes lab using k3s. It is designed to demonstrate practical infrastructure engineering, container orchestration, networking, security, observability and operational troubleshooting.

## Infrastructure Inventory

| Node | Role | Internal IP |
|---|---|---|
| k3s-cp | Control plane | 192.168.0.71 |
| k3s-w1 | Worker | 192.168.0.72 |
| k3s-w2 | Worker | 192.168.0.73 |
| k3s-w3 | Worker | 192.168.0.74 |

## Technology Stack

| Component | Technology |
|---|---|
| Kubernetes distribution | k3s |
| Kubernetes version | v1.37.3+k3s1 |
| Operating system | CentOS Stream 10 |
| CPU architecture | ARM64 |
| Container runtime | containerd |
| Datastore | SQLite |
| Container networking | Flannel VXLAN |
| DNS | CoreDNS |
| Ingress controller | Traefik |
| LoadBalancer implementation | ServiceLB |
| Storage provisioner | local-path |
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

## Network Addressing

| Network | CIDR |
|---|---|
| Node underlay | 192.168.0.0/24 |
| Pod network | 10.42.0.0/16 |
| Service network | 10.43.0.0/16 |

## Planned Application Architecture

The application environment will consist of:

- NGINX frontend workloads.
- A Python FastAPI backend.
- A PostgreSQL database with persistent storage.
- Traefik ingress with TLS termination.
- Prometheus and Grafana for observability.
- Temporary diagnostic workloads for network and DNS troubleshooting.

These application components are planned and have not yet been deployed.

## Security

The cluster uses firewalld for host-level traffic filtering. Kubernetes administrator credentials are excluded from version control.

Namespace isolation, RBAC, NetworkPolicy, TLS and application secret management will be implemented in subsequent milestones.

## Known Limitations

- The cluster has a single control plane and is not highly available.
- SQLite is used instead of a distributed datastore.
- The default local-path storage provisioner uses node-local storage.
- Application-level security and observability are not yet implemented.
- Baseline evidence collection remains outstanding.

## References

- https://docs.k3s.io/
- https://docs.k3s.io/datastore
- https://docs.k3s.io/networking
- https://kubernetes.io/docs/

