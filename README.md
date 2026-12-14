# k3s-lab

A practical, self-managed Kubernetes infrastructure lab built with k3s
on four ARM64 virtual machines. The project demonstrates cluster
administration, workload orchestration, service discovery, ingress
traffic management, private certificate authority operations, and
trusted HTTPS.

The repository is maintained as an evidence-based infrastructure
engineering portfolio: implementation is performed incrementally,
validated against the running cluster, documented, and committed to Git.

## Project Objectives

-   Build and operate a multi-node k3s cluster.
-   Understand Kubernetes resources, scheduling, networking, and service
    discovery.
-   Deploy and operate application workloads using declarative
    manifests.
-   Validate scaling, self-healing, rolling updates, and rollback.
-   Expose an internal application through Traefik Ingress.
-   Implement private CA-backed TLS with cert-manager.
-   Maintain reproducible documentation, operational procedures, and
    implementation evidence.
-   Extend the environment with persistent storage, workload security,
    observability, and automation.

## Infrastructure

  Node       Role            Internal IP      Architecture   Pod CIDR
  ---------- --------------- ---------------- -------------- ----------------
  `k3s-cp`   Control plane   `192.168.0.71`   ARM64          `10.42.0.0/24`
  `k3s-w1`   Worker          `192.168.0.72`   ARM64          `10.42.1.0/24`
  `k3s-w2`   Worker          `192.168.0.73`   ARM64          `10.42.2.0/24`
  `k3s-w3`   Worker          `192.168.0.74`   ARM64          `10.42.3.0/24`

  Component                     Configuration
  ----------------------------- ------------------
  Kubernetes distribution       k3s
  Kubernetes version observed   `v1.37.3+k3s1`
  Operating system              CentOS Stream 10
  Architecture                  ARM64
  Container runtime             containerd
  Datastore                     SQLite
  Pod networking                Flannel VXLAN
  Cluster DNS                   CoreDNS
  Ingress controller            Traefik
  LoadBalancer implementation   k3s ServiceLB
  Storage provisioner           local-path
  Host firewall                 firewalld
  Administration workstation    macOS

The cluster uses a single control plane and is a learning environment
rather than a highly available production cluster. Virtual machines are
intentionally powered down between lab sessions.

## Cluster Topology

``` mermaid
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

The node underlay network is `192.168.0.0/24`. The pod network is
`10.42.0.0/16`, and the service network is `10.43.0.0/16`.

## Deployed Application Stack

The current application workload is an NGINX frontend in the `lab-app`
namespace.

  -----------------------------------------------------------------------
  Component         Technology /      Purpose           Status
                    Resource
  ----------------- ----------------- ----------------- -----------------
  Frontend          NGINX Deployment  Web serving       Deployed; five
                                                        replicas
                                                        validated

  Internal access   ClusterIP Service Stable service    Validated
                                      address and
                                      discovery

  Endpoint tracking EndpointSlices    Tracks ready      Validated
                                      frontend
                                      endpoints

  Ingress           Traefik           HTTP/HTTPS        Validated
                                      host-based
                                      routing

  Load balancing    k3s ServiceLB     Node-level entry  Validated
                                      points for
                                      Traefik

  Certificate       cert-manager      Certificate       Operational
  management                          issuance and
                                      renewal

  Private PKI       OpenSSL root and  Internal          Implemented
                    intermediate CA   certificate trust
                                      hierarchy

  Diagnostics       BusyBox           DNS and HTTP      Validated
                    diagnostic pod    connectivity
                                      tests
  -----------------------------------------------------------------------

The frontend is reachable internally through the Kubernetes Service and
externally through the Ingress hostname `nginx.lab.test`.

### Application traffic flow

``` mermaid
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
```

TLS terminates at Traefik. Traefik forwards HTTP traffic to the NGINX
Service inside the cluster.

## Private PKI and Trusted HTTPS

The internal application uses a private certificate authority hierarchy:

``` text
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

The root CA certificate is installed in the macOS System Keychain as a
trust anchor. cert-manager uses a `ClusterIssuer` backed by the
intermediate CA Secret to issue the frontend certificate. Traefik
presents that certificate for HTTPS connections to `nginx.lab.test`.

The implementation was validated by checking the certificate chain with
OpenSSL and making an HTTPS request without disabling certificate
verification.

Detailed setup, certificate handling, validation commands, and
limitations are documented in [Private PKI and Trusted
HTTPS](docs/security/private-pki.md).

**Security boundary:** private CA keys, Kubernetes credentials, and TLS
private keys must not be committed. The public CA certificates and
OpenSSL configuration files are suitable for repository documentation
and reproducibility. The private CA is for this internal lab and is not
a substitute for a production PKI design, protected key custody, backup,
revocation, and recovery procedures.

## Repository Structure

``` text
k3s-lab/
├── README.md
├── .gitignore
├── docs/
│   ├── architecture.md
│   ├── milestones.md
│   ├── troubleshooting.md
│   ├── runbooks/
│   │   └── cluster-inspection.md
│   └── security/
│       └── private-pki.md
├── manifests/
│   ├── 00-namespaces/
│   ├── cert-manager/
│   ├── frontend/
│   └── ingress/
├── pki/
│   ├── root/
│   │   ├── certs/
│   │   └── openssl-root.cnf
│   └── intermediate/
│       ├── certs/
│       ├── csr/
│       └── openssl-intermediate.cnf
└── screenshots/
```

Private-key directories and generated sensitive files are intentionally
omitted from this illustrative tree and excluded from version control.

## Project Roadmap

  -----------------------------------------------------------------------
  Milestone               Description             Status
  ----------------------- ----------------------- -----------------------
  0                       Cluster baseline and    Operational;
                          networking              post-reboot validation
                                                  and one evidence item
                                                  pending

  1                       Repository scaffolding  Complete
                          and architecture

  2                       kubectl fluency and     Complete
                          cluster inspection

  3                       Workloads, Services,    Complete
                          scaling, self-healing
                          and rolling updates

  4                       Persistent storage      Planned

  5                       ConfigMaps and Secrets  Partially implemented;
                                                  TLS Secrets operational

  6                       Ingress and private TLS Complete

  7                       Role-Based Access       Planned
                          Control

  8                       NetworkPolicy           Planned

  9                       Observability           Planned

  10                      Backup and restore      Planned

  11                      Failure drills          Planned

  12                      k3s upgrades and        Planned
                          Ansible automation

  13                      Final review and        Planned
                          portfolio packaging
  -----------------------------------------------------------------------

Detailed progress and validation evidence are maintained in the
[Milestone Tracker](docs/milestones.md).

## Engineering Principles

-   Declarative infrastructure configuration.
-   Version-controlled manifests and documentation.
-   Least-privilege access.
-   Secure credential and private-key handling.
-   Incremental implementation and validation.
-   Evidence-based troubleshooting.
-   Manual implementation before automation.
-   Reproducible operational procedures.
-   Conventional Commits for change tracking.

## Cluster Access and Validation

An authorized kubeconfig and a working cluster connection are required.

``` bash
kubectl config current-context
kubectl get nodes -o wide
kubectl get pods -A
kubectl get namespaces
```

Kubernetes administrator credentials and local kubeconfig files are
excluded from version control. Do not copy credentials or private keys
into the repository.

## Known Limitations

This is a production-inspired learning environment, not a production
deployment.

-   The single control-plane node is a single point of failure.
-   SQLite does not provide a distributed, highly available datastore.
-   local-path storage is node-local.
-   The FastAPI backend and PostgreSQL database have not yet been
    deployed.
-   Prometheus, Grafana, and Alertmanager remain planned.
-   RBAC hardening and NetworkPolicy remain outstanding.
-   Cross-node connectivity evidence and post-reboot connectivity
    validation remain outstanding.
-   The private CA does not yet have a production-grade key custody,
    revocation, backup, and recovery process.

## Documentation

-   [Cluster Architecture](docs/architecture.md)
-   [Project Milestones](docs/milestones.md)
-   [Troubleshooting Log](docs/troubleshooting.md)
-   [Cluster Inspection Runbook](docs/runbooks/cluster-inspection.md)
-   [Private PKI and Trusted HTTPS](docs/security/private-pki.md)

## References

-   [Kubernetes Documentation](https://kubernetes.io/docs/)
-   [k3s Documentation](https://docs.k3s.io/)
-   [cert-manager Documentation](https://cert-manager.io/docs/)
-   [Traefik Documentation](https://doc.traefik.io/traefik/)
-   [OpenSSL Documentation](https://docs.openssl.org/)
-   [Ansible Documentation](https://docs.ansible.com/)
-   [Prometheus Documentation](https://prometheus.io/docs/)
-   [Grafana Documentation](https://grafana.com/docs/)

## Project Status

Actively under development as a practical infrastructure engineering and
Kubernetes operations portfolio project.
