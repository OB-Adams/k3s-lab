# Troubleshooting Log

## Incident 001: kubectl Unable to Connect from macOS

### Symptom

Running `kubectl get nodes` returned a connection refused error for `localhost:8080`.

### Expected Behavior

kubectl should connect to the Kubernetes API server at `https://192.168.0.71:6443` and retrieve the registered cluster nodes.

### Diagnostic Commands

```bash
echo "$KUBECONFIG"
kubectl config get-contexts
kubectl config current-context
pwd
```

### Root Cause

The KUBECONFIG environment variable contained a relative filesystem path. Changing the current working directory prevented kubectl from locating the configuration file.

Without a usable kubeconfig, kubectl attempted to connect to its fallback localhost endpoint.

### Resolution

The configuration was tested using an explicit kubeconfig path. The KUBECONFIG environment variable was subsequently configured using an absolute path.

### Validation

Remote cluster access was reported successful after correcting the kubeconfig path.

### Prevention

- Use absolute paths for persistent environment variables.
- Validate the active Kubernetes context before administrative operations.
- Restrict kubeconfig file permissions.
- Exclude authentication credentials from version control.
- Never include private authentication keys in troubleshooting output.

## Incident 002: Node Exporter Scrape Connectivity

### Symptom

Prometheus could not successfully scrape Node Exporter metrics
on TCP port 9100.

### Root Cause

Node Exporter uses host networking. Access to its metrics
endpoint was restricted by the node firewall configuration.

### Resolution

A source-restricted firewalld rich rule was configured on
all four cluster nodes:

```text
rule family="ipv4" source address="192.168.0.0/24" port port="9100" protocol="tcp" accept
```

### Validation

- All 25 Prometheus scrape targets reported healthy.
- The rich rule was verified in runtime and permanent
  firewall configuration on all four nodes.

### Prevention

Review host-network monitoring endpoints and firewall
requirements before deployment. Restrict metrics access
to the necessary trusted network.

## Incident 003: VM Clock Drift and Prometheus Historical Queries

### Symptom

Historical Prometheus queries returned unexpected empty
results during persistent storage validation.

### Root Cause

The cluster system clocks were approximately 17 minutes
behind the administration workstation. Chrony sources
were not providing effective synchronization at the
time of investigation.

VM suspension and resumption was considered a possible
contributing factor.

### Resolution

Ansible was used to coordinate clock synchronization
across all four cluster nodes:

1. Restarted chronyd and brought time sources online.
2. Requested burst measurements.
3. Applied `chronyc makestep` and waited for synchronization.
4. Configured `makestep 1.0 -1` in `/etc/chrony.conf`.
5. Confirmed the existing `rtcsync` configuration.
6. Restarted and enabled chronyd.

The makestep configuration permits subsequent clock
corrections in this VM-based lab.

### Validation

- Workstation and Prometheus timestamps aligned.
- All four cluster nodes remained Ready.
- All 25 scrape targets remained healthy.
- Historical metrics collected before Prometheus Pod
  replacement were successfully retrieved.

### Prevention

Check time synchronization following VM suspension or
resumption. Use consistent timestamps when validating
historical metrics and distinguish clock discrepancies
from actual storage or data-loss incidents.

Clock stepping is a deliberate lab configuration choice
and should be evaluated carefully for production workloads.


### Subsequent occurrence during Milestone 10

Grafana archive extraction reported future timestamps.
The Rocky Linux backup server clock was approximately
two hours behind the Kubernetes nodes.

Chrony synchronization and persistent clock-stepping
configuration were applied to the storage server.
Earlier backup timestamps may reflect the clock discrepancy.

## Incident 004: Duplicate SSH Host Identities

### Symptom

SSH host-key fingerprints were identical across the four
Kubernetes nodes.

### Root Cause

The nodes contained duplicate SSH host keys, consistent
with cloned VM identities.

### Resolution

Regenerated host keys sequentially using Ansible, restored
SELinux contexts, validated sshd configuration and restarted
the SSH service.

Updated trusted host-key records after verifying the new
fingerprints.

### Validation

All four nodes had distinct host-key fingerprints.
Dedicated backup SSH connections succeeded, and all four
Kubernetes nodes remained Ready.

### Prevention

Generate unique SSH host identities when provisioning or
cloning virtual machines.

## Incident 005: Backup Systemd Service Execution Failure

### Symptom

The backup service failed with status 203/EXEC and
Permission denied.

### Resolution

Moved executable backup scripts from /root to
/usr/local/sbin, restored SELinux contexts and updated
the systemd service and script references.

SELinux remained enforcing. An SELinux denial was suspected
but was not independently confirmed.

### Validation

The service completed successfully, remote archive checksums
passed, and the scheduled timer was enabled.

## Incident 006: Isolated Control-Plane Recovery Startup

### Symptoms

The recovered API initially failed to start and kubectl
reported connection refused.

### Root Causes

1. Kubernetes rejected a loopback API advertise address.
2. Restored internal kubeconfig files referenced absolute
   paths under /var/lib/rancher/k3s that were unavailable
   at the custom recovery location.

### Resolution

Created an isolated network namespace with a non-loopback
dummy interface and retained loopback API access.

Used a private mount namespace and bind mount to present
the restored data at its original filesystem path.

### Validation

The recovered API returned the original namespaces, node
records, application controllers, storage bindings and
Secret objects.

Administrative SSH remained available. The recovery
environment was removed after validation.

### Prevention

Preserve original datastore paths during recovery, distinguish
API bind and advertise addresses, and inspect fatal startup
errors before repeating client-side connectivity tests.

## Incident 007: Topology Spread Preventing Replica Recovery

### Symptom

During planned maintenance of k3s-w2, two NGINX replacement
Pods remained Pending while three replicas remained available.

### Root Cause

The Deployment used a hostname topology spread constraint with
maxSkew set to 1 and whenUnsatisfiable set to DoNotSchedule.

The reduced scheduling capacity prevented replacement Pods
from satisfying the strict distribution constraint.

### Resolution

Changed whenUnsatisfiable to ScheduleAnyway in
manifests/frontend/nginx-deployment.yaml.

The scheduler retained the topology spread preference without
treating it as a mandatory placement constraint.

### Validation

All five NGINX replicas became available on the remaining
workers. HTTPS application access was validated, and the
maintenance node was subsequently uncordoned.

### Prevention

Evaluate scheduling policies under reduced infrastructure
capacity. Choose hard constraints only when their enforcement
is more important than workload availability.

## Incident 008: Historical Backup Failure Blocking Preflight

### Symptom

Ansible infrastructure preflight failed because the previous
scheduled backup service result was unsuccessful.

### Root Cause

The validation treated historical backup failure as a blocking
condition, despite the lab's intentional VM shutdown schedule.

### Resolution

Separated routine infrastructure readiness from disruptive
maintenance readiness. Historical backup failures became
advisory, while repository accessibility remained mandatory.

### Prevention

Require a fresh successful encrypted backup before modifying
the installed K3s binaries. Do not bypass current infrastructure
connectivity or health checks.
