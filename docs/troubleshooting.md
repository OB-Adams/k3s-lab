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

