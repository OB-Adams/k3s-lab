# Private PKI and Trusted HTTPS

## 1. Overview

The `k3s-lab` project uses a private Public Key Infrastructure (PKI) to provide trusted HTTPS for the internal NGINX frontend.

The implementation consists of:
- A root CA that acts as the trust anchor.
- An intermediate CA used for certificate signing.
- cert-manager for application certificate issuance and renewal.
- Traefik for HTTPS termination.
- The root CA certificate installed in the macOS System Keychain.

The application hostname is `nginx.lab.test`.

## 2. Certificate authority hierarchy

```text
K3s Lab Root CA
    |
    | signs
    v
K3s Lab Intermediate CA
    |
    | issues
    v
nginx.lab.test
    |
    | presented by
    v
Traefik HTTPS Ingress
    |
    | forwards HTTP to
    v
nginx-frontend Service
    |
    v
NGINX frontend Pods
```

### Root CA

Observed properties:
- Subject: `CN=K3s Lab Root CA, O=K3s Lab, OU=Certificate Authority`
- Self-signed issuer.
- Validity: 10 years.
- Basic Constraints: critical, `CA:TRUE`.
- Key Usage: critical, `Certificate Sign, CRL Sign`.

Public certificate: `pki/root/certs/root-ca.crt`

Local private key: `pki/root/private/root-ca.key`

The root private key is encrypted and must not be committed to Git or placed in Kubernetes. Keep it protected and use it only for CA administration, such as signing or renewing the intermediate CA.

### Intermediate CA

Observed properties:
- Subject: `CN=K3s Lab Intermediate CA, O=K3s Lab, OU=Certificate Authority`
- Issuer: K3s Lab Root CA.
- Validity: 5 years.
- Basic Constraints: critical, `CA:TRUE, pathlen:0`.
- Key Usage: critical, `Certificate Sign, CRL Sign`.

Public certificate: `pki/intermediate/certs/intermediate-ca.crt`

Local private key: `pki/intermediate/private/intermediate-ca.key`

The `pathlen:0` constraint prevents this intermediate CA from issuing another subordinate CA certificate. It can issue end-entity certificates, such as the NGINX HTTPS certificate. The root-to-intermediate chain was successfully verified with OpenSSL.

## 3. OpenSSL configuration and local PKI files

The CA configuration files are:
- `pki/root/openssl-root.cnf`
- `pki/intermediate/openssl-intermediate.cnf`

The local PKI workspace also contains generated operational files, including the intermediate certificate signing request and root CA serial-number state. These files are not application deployment manifests.

Private keys, certificate signing requests, and serial-number state should not be committed unless there is a specific, reviewed reason to version a non-sensitive artifact. CA private keys must never be committed.

## 4. cert-manager integration

cert-manager is installed in the `cert-manager` namespace. Its controller, cainjector, and webhook pods were observed running.

The intermediate CA is stored in this Kubernetes Secret:
- Namespace: `cert-manager`
- Name: `k3s-lab-intermediate-ca`
- Type: `kubernetes.io/tls`

The Secret contains `ca.crt`, `tls.crt`, and `tls.key`. The `tls.key` is the intermediate CA private key and is sensitive cluster data. Do not export or commit this Secret.

The `tls.crt` value contains the intermediate certificate followed by the root certificate. The `ca.crt` value contains the root certificate.

### ClusterIssuer

Manifest: `manifests/cert-manager/cluster-issuer.yaml`

It defines:
- Kind: `ClusterIssuer`
- Name: `k3s-lab-ca-issuer`
- CA Secret: `k3s-lab-intermediate-ca`

The ClusterIssuer was observed with `READY=True` and the message `Signing CA verified`.

## 5. Application certificate issuance

Manifest: `manifests/cert-manager/nginx-certificate.yaml`

Observed Certificate details:

| Property | Value |
|---|---|
| Certificate resource | `nginx-frontend-tls` |
| Namespace | `lab-app` |
| Common Name | `nginx.lab.test` |
| Issuer | `k3s-lab-ca-issuer` |
| Certificate Secret | `nginx-frontend-tls` |
| Certificate status | `Ready=True` |
| Key algorithm | RSA |
| Key size | 2048 bits |
| Not Before | 14 December 2026 |
| Not After | 14 March 2027 |
| Renewal time reported by cert-manager | 27 February 2027 |

When the Certificate resource was reconciled and its target Secret did not exist, cert-manager managed the issuance workflow. Observed events showed that cert-manager generated a private key, created a CertificateRequest named `nginx-frontend-tls-1`, obtained an approved and ready request, issued the certificate through `k3s-lab-ca-issuer`, and stored the certificate and private key in the `nginx-frontend-tls` Secret.

The CSR is part of the automated CertificateRequest workflow; it does not need to be manually created for this Certificate resource.

The application TLS Secret is sensitive Kubernetes data. Do not commit an export of it or its private key.

## 6. Traefik Ingress and HTTPS

Manifest: `manifests/ingress/nginx-ingress.yaml`

The configured routing includes:
- Ingress class: `traefik`
- Host: `nginx.lab.test`
- Path: `/`
- Path type: `Prefix`
- Backend Service: `nginx-frontend`
- Backend Service port: `80`
- TLS Secret: `nginx-frontend-tls`

Traefik reads the TLS Secret and presents the certificate to HTTPS clients. TLS is terminated at Traefik; traffic from Traefik to the NGINX Service is HTTP on the cluster network.

The Traefik Service is a K3s `LoadBalancer` Service. K3s ServiceLB publishes the service on the node addresses. The observed node addresses were `192.168.0.71`, `192.168.0.72`, `192.168.0.73`, and `192.168.0.74`.

The Traefik Service exposes ports 80 and 443. Its allocated NodePorts were `32155` and `32380`, respectively. ServiceLB provides node-level entry points; clients can access the Ingress through a node IP on the published service port.

The hostname `nginx.lab.test` resolves to a node address on the workstation. The Ingress host rule selects the matching route.

## 7. Client trust configuration on macOS

The public root CA certificate was installed in the macOS System Keychain using:

```bash
sudo security add-trusted-cert \
  -d \
  -r trustRoot \
  -k /Library/Keychains/System.keychain \
  pki/root/certs/root-ca.crt
```

Before trusting a private root CA, independently verify its fingerprint through a trusted channel. The observed SHA-256 fingerprint was:

```text
E9:1F:FC:39:5D:5E:2B:DC:E9:A0:7E:6F:68:97:02:72:31:37:43:95:33:BF:5B:F3:21:CC:CC:AA:6A:4A:F6:8C
```

After installation, this request succeeded without `-k` and returned `HTTP/2 200`:

```bash
curl -I https://nginx.lab.test
```

## 8. Validation evidence

### CA constraints and chain

```bash
openssl x509 \
  -in pki/root/certs/root-ca.crt \
  -noout -text | grep -A5 "Basic Constraints"

openssl x509 \
  -in pki/intermediate/certs/intermediate-ca.crt \
  -noout -text | grep -A5 "Basic Constraints"

openssl verify \
  -CAfile pki/root/certs/root-ca.crt \
  pki/intermediate/certs/intermediate-ca.crt
```

The root showed `CA:TRUE`; the intermediate showed `CA:TRUE, pathlen:0`; OpenSSL reported the intermediate certificate as `OK`.

### Certificate and issuer status

```bash
kubectl get certificate nginx-frontend-tls -n lab-app
kubectl get certificaterequests -n lab-app
kubectl get secret nginx-frontend-tls -n lab-app
kubectl get clusterissuer k3s-lab-ca-issuer
```

The Certificate and ClusterIssuer were observed as Ready.

### Served certificate chain

```bash
openssl s_client \
  -connect nginx.lab.test:443 \
  -servername nginx.lab.test \
  -CAfile pki/root/certs/root-ca.crt \
  -verify_return_error </dev/null
```

The output showed the leaf certificate and intermediate certificate, validated against the root trust anchor, and ended with:

```text
Verify return code: 0 (ok)
```

### Trusted HTTPS request

```bash
curl -I https://nginx.lab.test
```

The request succeeded without disabling certificate verification and returned HTTP 200.

## 9. Certificate lifecycle

The issued application certificate was observed with a 90-day validity period and a renewal time 15 days before expiration. cert-manager is responsible for reconciling the Certificate resource and renewing it according to its configured renewal policy.

Operational checks:

```bash
kubectl describe certificate nginx-frontend-tls -n lab-app
kubectl get certificaterequests -n lab-app
kubectl describe clusterissuer k3s-lab-ca-issuer
kubectl get secret nginx-frontend-tls -n lab-app
```

Renewal should be verified by observing cert-manager status, events, and the updated certificate. Do not assume renewal has occurred solely because initial issuance succeeded.

## 10. Security considerations

- Never commit root or intermediate CA private keys.
- Keep the root CA private key encrypted and separately protected.
- Restrict access to the intermediate CA private key and its Kubernetes Secret.
- Restrict access to the application TLS Secret.
- Do not include Secret exports, private keys, or credentials in screenshots, terminal logs, or Git history.
- Verify the root CA fingerprint before installing it as trusted.
- Maintain secure backups and a recovery plan for CA material.
- Plan for CA expiry, certificate renewal, and CA rotation.
- Define revocation and incident-response procedures before relying on this PKI for production workloads.

## 11. Scope and known limitations

This implementation demonstrates private CA-based HTTPS for the internal NGINX frontend. It does not, by itself, establish a production-grade, high-availability PKI.

Potential future work:
- CA revocation and distribution of revocation information.
- Root CA rotation and compromise recovery exercises.
- High availability and disaster recovery for certificate issuance.
- Fine-grained RBAC for access to CA and application Secrets.
- NetworkPolicy restrictions around certificate and application workloads.
- HTTP-to-HTTPS redirection, unless separately configured and verified.

## 12. References

- [cert-manager documentation](https://cert-manager.io/docs/)
- [cert-manager CA issuer](https://cert-manager.io/docs/configuration/ca/)
- [Traefik documentation](https://doc.traefik.io/traefik/)
- [OpenSSL documentation](https://docs.openssl.org/)
- [Kubernetes Ingress documentation](https://kubernetes.io/docs/concepts/services-networking/ingress/)
