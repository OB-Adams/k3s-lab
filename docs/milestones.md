# Project Milestones

| ID | Milestone | Status |
|---|---|---|
| 0 | Cluster baseline and networking | Operational; evidence and post-reboot validation pending |
| 1 | Repository scaffolding and architecture | Complete |
| 2 | kubectl fluency and cluster inspection | Complete |
| 3 | Workloads, Services, scaling and rolling updates | Complete |
| 4 | Persistent storage | Planned |
| 5 | ConfigMaps and Secrets | Partially implemented; TLS Secrets operational |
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
| Cross-node network functionality after worker reboot | Pending validation |
