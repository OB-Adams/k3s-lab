#!/usr/bin/env bash

PASSED=0
FAILED=0
ERRORS=0

record_result() {
    local status="$1"
    local description="$2"

    case "$status" in
        PASS)  PASSED=$((PASSED + 1)) ;;
        FAIL)  FAILED=$((FAILED + 1)) ;;
        ERROR) ERRORS=$((ERRORS + 1)) ;;
        *)     return 2 ;;
    esac

    printf '%-6s %s\n' "$status" "$description"
}

section() {
    printf '\n--- %s ---\n' "$1"
}

pod_ip() {
    kubectl get pod "$2" -n "$1" \
        -o jsonpath='{.status.podIP}'
}

service_ip() {
    kubectl get service "$2" -n "$1" \
        -o jsonpath='{.spec.clusterIP}'
}

probe_tcp() {
    local namespace="$1"
    local pod="$2"
    local host="$3"
    local port="$4"
    local expected="$5"
    local description="$6"
    local output actual

    if [[ "$expected" != "allowed" &&
          "$expected" != "denied" ]]; then
        record_result ERROR "$description: invalid expectation"
        return
    fi

    if ! kubectl exec -n "$namespace" "$pod" -- \
        sh -c 'command -v nc >/dev/null' >/dev/null 2>&1
    then
        record_result ERROR "$description: probe unavailable"
        return
    fi

    if output=$(kubectl exec -n "$namespace" "$pod" -- \
        sh -c '
            if nc -z -w 3 "$1" "$2" >/dev/null 2>&1; then
                echo REACHABLE
            else
                echo UNREACHABLE
            fi
        ' sh "$host" "$port" 2>&1)
    then
        case "$output" in
            REACHABLE)   actual=allowed ;;
            UNREACHABLE) actual=denied ;;
            *)
                record_result ERROR "$description: unexpected output"
                return
                ;;
        esac
    else
        record_result ERROR "$description: kubectl exec failed"
        return
    fi

    if [[ "$actual" == "$expected" ]]; then
        record_result PASS "$description ($actual)"
    else
        record_result FAIL \
            "$description (expected $expected, got $actual)"
    fi
}

probe_https() {
    local url="$1"
    local description="$2"

    if curl --max-time 15 -fsS "$url" >/dev/null; then
        record_result PASS "$description"
    else
        record_result FAIL "$description"
    fi
}

print_summary() {
    printf '\n--- Validation summary ---\n'
    printf 'Passed: %d\n' "$PASSED"
    printf 'Failed: %d\n' "$FAILED"
    printf 'Errors: %d\n' "$ERRORS"
    printf 'Total:  %d\n' "$((PASSED + FAILED + ERRORS))"

    [[ "$FAILED" -eq 0 && "$ERRORS" -eq 0 ]]
}

probe_dns() {
    local namespace="$1"
    local pod="$2"
    local hostname="$3"
    local expected="$4"
    local description="$5"
    local output actual

    if output=$(kubectl exec -n "$namespace" "$pod" -- \
        sh -c '
            command -v nslookup >/dev/null || exit 2

            if nslookup -timeout=3 -retry=1 "$1" \
                >/dev/null 2>&1; then
                echo RESOLVED
            else
                echo UNRESOLVED
            fi
        ' sh "$hostname" 2>&1)
    then
        case "$output" in
            RESOLVED)   actual=allowed ;;
            UNRESOLVED) actual=denied ;;
            *)
                record_result ERROR "$description: unexpected output"
                return
                ;;
        esac
    else
        record_result ERROR "$description: DNS probe failed"
        return
    fi

    if [[ "$actual" == "$expected" ]]; then
        record_result PASS "$description ($actual)"
    else
        record_result FAIL \
            "$description (expected $expected, got $actual)"
    fi
}

probe_python_tcp() {
    local namespace="$1"
    local pod="$2"
    local host="$3"
    local port="$4"
    local expected="$5"
    local description="$6"
    local output actual

    if output=$(kubectl exec -i -n "$namespace" "$pod" -- \
        python - "$host" "$port" 2>&1 <<'PY'
import socket
import sys

try:
    with socket.create_connection(
        (sys.argv[1], int(sys.argv[2])), timeout=3
    ):
        print("REACHABLE")
except (TimeoutError, ConnectionRefusedError):
    print("UNREACHABLE")
except OSError as exc:
    print(f"ERROR: {exc}")
    sys.exit(2)
PY
    )
    then
        case "$output" in
            REACHABLE)   actual=allowed ;;
            UNREACHABLE) actual=denied ;;
            *)
                record_result ERROR "$description: unexpected output"
                return
                ;;
        esac
    else
        record_result ERROR "$description: $output"
        return
    fi

    if [[ "$actual" == "$expected" ]]; then
        record_result PASS "$description ($actual)"
    else
        record_result FAIL \
            "$description (expected $expected, got $actual)"
    fi
}

create_diagnostic_pod() {
    local namespace="$1"
    local name="$2"

    kubectl create -f - <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: ${name}
  namespace: ${namespace}
  labels:
    app.kubernetes.io/name: netpol-validation
    app.kubernetes.io/component: diagnostics
    app.kubernetes.io/part-of: k3s-lab
spec:
  automountServiceAccountToken: false
  restartPolicy: Never
  securityContext:
    runAsNonRoot: true
    runAsUser: 20000
    runAsGroup: 20000
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: diagnostics
      image: busybox:1.37.0
      command: ["sleep", "infinity"]
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop: ["ALL"]
      resources:
        requests:
          cpu: 10m
          memory: 8Mi
        limits:
          cpu: 100m
          memory: 32Mi
YAML
}
