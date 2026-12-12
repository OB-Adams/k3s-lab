# Cluster Inspection Runbook

## Purpose and prerequisites

Inspect the four-node k3s lab from the macOS administration workstation using an authorized kubeconfig. Run from `~/Documents/projects/k3s/k3s-lab`. Commands are read-only. Do not share kubeconfig contents or credentials. Review logs and screenshots before publishing.

## 1. API connectivity and discovery

```bash
kubectl config current-context
kubectl cluster-info
kubectl version
kubectl api-resources --api-group=apps
kubectl api-resources --api-group=networking.k8s.io
kubectl explain deployment.spec.replicas
```

Expected context: default. API endpoint: https://192.168.0.71:6443. Check client/server version compatibility. If kubectl attempts localhost:8080, inspect the KUBECONFIG path and context without printing credential contents.

## 2. Node and workload health

```bash
kubectl get nodes -o wide
kubectl get namespaces
kubectl get pods -A -o wide
kubectl get deployments,replicasets,daemonsets,jobs -n kube-system
kubectl describe node k3s-w1
kubectl describe deployment coredns -n kube-system
```

Baseline: four Ready nodes, eight Running and ready system pods, three completed installation jobs. Completed jobs are not failed workloads. Inspect node pressure conditions, events and controller replica counts if health differs.

## 3. Selectors and structured output

```bash
kubectl get nodes -L kubernetes.io/arch,kubernetes.io/os
kubectl get pods -A -l 'k8s-app in (kube-dns,metrics-server)'
kubectl get pods -A -l '!k8s-app'
kubectl get pods -A --field-selector 'spec.nodeName=k3s-cp,status.phase=Running'
kubectl get pods -A --field-selector status.phase=Succeeded
kubectl get nodes -o custom-columns='NODE:.metadata.name,CPU:.status.capacity.cpu,MEMORY:.status.capacity.memory,POD-CIDR:.spec.podCIDR'
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}'
```

Labels identify groups of resources; field selectors filter supported API fields. JSONPath and custom columns extract structured fields without relying on table text parsing.

## 4. Ownership and service discovery

```bash
kubectl get pods -n kube-system -o custom-columns='POD:.metadata.name,OWNER:.metadata.ownerReferences[*].kind,NAME:.metadata.ownerReferences[*].name'
kubectl get replicasets -n kube-system -o custom-columns='RS:.metadata.name,OWNER:.metadata.ownerReferences[*].name'
kubectl get deployment coredns -n kube-system -o jsonpath='{.metadata.uid}{"\n"}'
kubectl get rs -n kube-system -l k8s-app=kube-dns -o jsonpath='{range .items[*]}{.metadata.ownerReferences}{"\n"}{end}'
kubectl get svc -A -o wide
kubectl get svc kube-dns -n kube-system -o jsonpath='{.spec.selector}{"\n"}'
kubectl get endpointslices -n kube-system -l kubernetes.io/service-name=kube-dns -o custom-columns='NAME:.metadata.name,OWNER:.metadata.ownerReferences[*].name,TARGET:.endpoints[*].targetRef.name,IP:.endpoints[*].addresses[*],READY:.endpoints[*].conditions.ready'
kubectl get deployments -n kube-system -o custom-columns='NAME:.metadata.name,DESIRED:.spec.replicas,CURRENT:.status.replicas,READY:.status.readyReplicas,AVAILABLE:.status.availableReplicas,GEN:.metadata.generation,OBSERVED:.status.observedGeneration'
```

Deployment owns ReplicaSet; ReplicaSet owns pod. Service selects pods rather than owning them. EndpointSlice association and readiness do not prove end-to-end DNS functionality. Compare desired and observed generations and replica counts.

## 5. Troubleshooting procedure

The following commands are reference procedures; practical failure investigation is deferred to Milestone 11.

```bash
kubectl get events -A --field-selector type=Warning --sort-by=.metadata.creationTimestamp
kubectl get pods -n kube-system -o custom-columns='POD:.metadata.name,RESTARTS:.status.containerStatuses[*].restartCount,REASON:.status.containerStatuses[*].lastState.terminated.reason,EXIT:.status.containerStatuses[*].lastState.terminated.exitCode'
kubectl logs -n kube-system deployment/coredns --timestamps --tail=50
kubectl logs -n kube-system deployment/coredns --previous --timestamps --tail=50
kubectl rollout status deployment/coredns -n kube-system --timeout=30s
```

Start with the symptom, scope and evidence. Previous logs and events may expire. On the affected Linux node, inspect `uptime -s`, `journalctl --list-boots` and the appropriate service journal (`k3s` on control plane, `k3s-agent` on workers). Correlate timestamps before assigning a cause. Do not restart services or weaken firewall or SELinux controls as a diagnostic shortcut.

Intentional VM shutdowns explain the historical restarts according to the operator; independent log correlation was deferred.

## 6. Resource utilization

```bash
kubectl get apiservice v1beta1.metrics.k8s.io
kubectl top nodes
kubectl top pods -A --sort-by=memory
kubectl top pods -n kube-system --containers
kubectl get nodes -o custom-columns='NODE:.metadata.name,CPU:.status.capacity.cpu,ALLOC-CPU:.status.allocatable.cpu,MEM:.status.capacity.memory,ALLOC-MEM:.status.allocatable.memory'
kubectl get pods -A -o custom-columns='POD:.metadata.name,NODE:.spec.nodeName,QOS:.status.qosClass'
for node in k3s-cp k3s-w1 k3s-w2 k3s-w3; do
  echo "===== $node ====="
  kubectl describe node "$node" | sed -n '/Allocated resources:/,/Events:/p'
done
```

If metrics are unavailable, inspect APIService conditions and Metrics-server logs. Allow collection time after startup. Requests govern resource scheduling; usage is sampled consumption. Zero requests or limits do not mean zero consumption.

### Recorded baseline: 2026-12-12

| Node | CPU usage | Memory usage | Memory capacity / allocatable |
|---|---:|---:|---:|
| k3s-cp | 141m | 1565Mi | 5721644Ki |
| k3s-w1 | 20m | 595Mi | 5721644Ki |
| k3s-w2 | 31m | 618Mi | 5721644Ki |
| k3s-w3 | 21m | 619Mi | 5721644Ki |

Total: 20 vCPUs, 21.83 GiB reported memory, 213m sampled CPU usage and 3397Mi sampled memory usage. Metrics API available. Control-plane requests: 200m CPU and 140Mi memory; explicit memory limits total 170Mi. Worker workload requests and explicit limits total zero.

| Running system component | CPU | Memory |
|---|---:|---:|
| Traefik | 2m | 183Mi |
| Metrics-server | 15m | 94Mi |
| CoreDNS | 6m | 84Mi |
| Local-path provisioner | 1m | 62Mi |
| ServiceLB (four pods) | 0m | 7Mi |
| Total | 24m | 430Mi |

Running pods: two Burstable, six BestEffort, zero Guaranteed. Samples were collected separately and do not represent peak demand. Host: 36 GiB RAM, zero swap at inspection. Reassess after application and monitoring deployment.

## 7. Evidence and completion

- [Initial node readiness](../../screenshots/01-nodes-ready.png)
- [Resource baseline](../../screenshots/03-resource-baseline.png)
- Cross-node connectivity screenshot and post-reboot connectivity test remain pending.

Review screenshots locally for sensitive information before committing. Record deviations and corrective actions in [Troubleshooting Log](../troubleshooting.md).
