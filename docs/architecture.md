# Cluster Architecture

## Overview

This project implements a self-managed, four-node Kubernetes lab using k3s. It is designed to demonstrate practical infrastructure engineering, container orchestration, networking, security, observability and operational troubleshooting.

## Infrastructure Inventory

| Node | Role | Internal IP | vCPUs | Assigned RAM | PodCIDR |
|---|---|---|---:|---|---|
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

## Deployed Application Architecture

The following application infrastructure has been deployed and validated:

- NGINX frontend Deployment in the `lab-app` namespace, configured for five replicas.
- ClusterIP Service named `nginx-frontend` for internal service discovery.
- Traefik Ingress routing `nginx.lab.test` to the frontend Service.
- K3s ServiceLB providing node-level entry points for HTTP and HTTPS.
- cert-manager issuing application certificates through the private CA hierarchy.
- Private root and intermediate certificate authorities.
- TLS termination at Traefik, with HTTP forwarding to the NGINX Service.
- Diagnostic workloads used to validate service discovery and connectivity.

### Application Traffic Flow

```mermaid
flowchart LR
    CLIENT["Client / macOS"]
    NODE["K3s Node IP:443"]
    SLB["K3s ServiceLB"]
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
```

TLS terminates at Traefik. The backend connection from Traefik to the frontend Service uses HTTP within the cluster.

See [Private PKI and Trusted HTTPS](security/private-pki.md) for the certificate hierarchy, issuance workflow, trust configuration and validation procedures.

## Planned Application Architecture

The next application components are:

- A Python FastAPI backend.
- A PostgreSQL database with persistent storage.
- Prometheus and Grafana for observability.
- Application configuration management using ConfigMaps and Secrets.
- Additional workload security and access controls.

These components have not yet been deployed.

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

RBAC hardening, NetworkPolicy, broader application secret management and production-grade CA recovery procedures remain outstanding.

## Known Limitations

- The cluster has a single control plane and is not highly available.
- SQLite is used instead of a distributed datastore.
- The default local-path storage provisioner uses node-local storage.
- RBAC hardening, NetworkPolicy, application-level security controls and observability remain outstanding.
- Cross-node connectivity evidence and post-reboot connectivity validation remain outstanding.
- Reported allocatable memory equals capacity; no effective memory deduction is reflected.
- Six of eight running system pods were classified as BestEffort at baseline.

## References

- https://docs.k3s.io/
- https://docs.k3s.io/datastore
- https://docs.k3s.io/networking
- https://kubernetes.io/docs/

