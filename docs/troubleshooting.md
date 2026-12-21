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
