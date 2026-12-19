#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/connectivity.sh"

MODE="${1:-enforced}"

APP_NS="lab-app"
DIAG_NS="lab-diagnostics"

RUN_ID="$(date +%s)-$$"
INTERNAL_POD="netpol-internal-${RUN_ID}"
EXTERNAL_POD="netpol-external-${RUN_ID}"

INTERNAL_CREATED=false
EXTERNAL_CREATED=false

case "$MODE" in
    baseline)
        INGRESS_EXPECTED=allowed
        EGRESS_EXPECTED=allowed
        ;;
    ingress)
        INGRESS_EXPECTED=denied
        EGRESS_EXPECTED=allowed
        ;;
    enforced)
        INGRESS_EXPECTED=denied
        EGRESS_EXPECTED=denied
        ;;
    *)
        echo "Usage: $0 {baseline|ingress|enforced}"
        exit 2
        ;;
esac

cleanup() {
    echo
    echo "--- Cleaning up diagnostic Pods ---"

    if [[ "$INTERNAL_CREATED" == true ]]; then
        kubectl delete pod "$INTERNAL_POD" \
            -n "$APP_NS" --ignore-not-found
    fi

    if [[ "$EXTERNAL_CREATED" == true ]]; then
        kubectl delete pod "$EXTERNAL_POD" \
            -n "$DIAG_NS" --ignore-not-found
    fi
}

abort() {
    record_result ERROR "$1"
    print_summary
    exit 1
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "K3s Lab - NetworkPolicy Validation"
echo "Mode: $MODE"
echo "Context: $(kubectl config current-context)"

section "Preflight"

for command in kubectl curl; do
    command -v "$command" >/dev/null ||
        abort "Required command unavailable: $command"
done

kubectl get namespace "$APP_NS" "$DIAG_NS" \
    >/dev/null || abort "Required namespaces unavailable"

section "Prepare diagnostic Pods"

create_diagnostic_pod "$APP_NS" "$INTERNAL_POD" ||
    abort "Internal diagnostic Pod creation failed"

INTERNAL_CREATED=true

create_diagnostic_pod "$DIAG_NS" "$EXTERNAL_POD" ||
    abort "External diagnostic Pod creation failed"

EXTERNAL_CREATED=true

kubectl wait --for=condition=Ready \
    "pod/$INTERNAL_POD" -n "$APP_NS" \
    --timeout=120s ||
    abort "Internal diagnostic Pod not ready"

kubectl wait --for=condition=Ready \
    "pod/$EXTERNAL_POD" -n "$DIAG_NS" \
    --timeout=120s ||
    abort "External diagnostic Pod not ready"

NGINX_IP=$(service_ip "$APP_NS" nginx-frontend) ||
    abort "NGINX Service discovery failed"

FASTAPI_IP=$(service_ip "$APP_NS" fastapi) ||
    abort "FastAPI Service discovery failed"

POSTGRES_IP=$(service_ip "$APP_NS" postgresql) ||
    abort "PostgreSQL Service discovery failed"

TARGET_IP=$(pod_ip "$DIAG_NS" "$EXTERNAL_POD") ||
    abort "Diagnostic Pod IP discovery failed"

for ip in "$NGINX_IP" "$FASTAPI_IP" \
          "$POSTGRES_IP" "$TARGET_IP"; do
    [[ -n "$ip" && "$ip" != "None" ]] ||
        abort "Invalid destination IP"
done

kubectl exec -n "$DIAG_NS" "$EXTERNAL_POD" -- \
    httpd -p 8080 -h /tmp ||
    abort "TCP listener creation failed"

section "Positive controls"

probe_tcp "$DIAG_NS" "$EXTERNAL_POD" \
    "$TARGET_IP" 8080 allowed \
    "External diagnostic listener"

probe_dns "$DIAG_NS" "$EXTERNAL_POD" \
    kubernetes.default.svc.cluster.local allowed \
    "External diagnostic DNS"

if (( FAILED > 0 || ERRORS > 0 )); then
    abort "Positive controls failed"
fi

section "Same-namespace ingress"

probe_tcp "$APP_NS" "$INTERNAL_POD" \
    "$NGINX_IP" 80 "$INGRESS_EXPECTED" \
    "Internal diagnostic -> NGINX"

probe_tcp "$APP_NS" "$INTERNAL_POD" \
    "$FASTAPI_IP" 80 "$INGRESS_EXPECTED" \
    "Internal diagnostic -> FastAPI"

probe_tcp "$APP_NS" "$INTERNAL_POD" \
    "$POSTGRES_IP" 5432 "$INGRESS_EXPECTED" \
    "Internal diagnostic -> PostgreSQL"

section "Cross-namespace ingress"

probe_tcp "$DIAG_NS" "$EXTERNAL_POD" \
    "$NGINX_IP" 80 "$INGRESS_EXPECTED" \
    "External diagnostic -> NGINX"

probe_tcp "$DIAG_NS" "$EXTERNAL_POD" \
    "$FASTAPI_IP" 80 "$INGRESS_EXPECTED" \
    "External diagnostic -> FastAPI"

probe_tcp "$DIAG_NS" "$EXTERNAL_POD" \
    "$POSTGRES_IP" 5432 "$INGRESS_EXPECTED" \
    "External diagnostic -> PostgreSQL"

section "Default-deny egress"

probe_tcp "$APP_NS" "$INTERNAL_POD" \
    "$TARGET_IP" 8080 "$EGRESS_EXPECTED" \
    "Internal diagnostic -> external listener"

probe_dns "$APP_NS" "$INTERNAL_POD" \
    kubernetes.default.svc.cluster.local \
    "$EGRESS_EXPECTED" \
    "Internal diagnostic -> CoreDNS"

section "FastAPI selective egress"

FASTAPI_PODS=$(kubectl get pods -n "$APP_NS" \
    -l app.kubernetes.io/name=fastapi \
    --field-selector=status.phase=Running \
    -o jsonpath='{.items[*].metadata.name}') ||
    abort "FastAPI Pod discovery failed"

[[ -n "$FASTAPI_PODS" ]] ||
    abort "No running FastAPI Pods found"

for pod in $FASTAPI_PODS; do

    probe_python_tcp "$APP_NS" "$pod" \
        postgresql.lab-app.svc.cluster.local \
        5432 allowed \
        "$pod -> PostgreSQL"

    probe_python_tcp "$APP_NS" "$pod" \
        "$TARGET_IP" 8080 "$EGRESS_EXPECTED" \
        "$pod -> external listener"

    probe_python_tcp "$APP_NS" "$pod" \
        "$NGINX_IP" 80 "$INGRESS_EXPECTED" \
        "$pod -> NGINX"
done

section "Authorized application traffic"

probe_https "https://nginx.lab.test/" \
    "NGINX trusted HTTPS"

probe_https "https://api.lab.test/readyz" \
    "FastAPI database readiness"

probe_https "https://api.lab.test/records" \
    "FastAPI persistent records endpoint"

print_summary
