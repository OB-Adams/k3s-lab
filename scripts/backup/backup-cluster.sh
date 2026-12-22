#!/usr/bin/env bash

set -euo pipefail
umask 077

BACKUP_ROOT="/root/k3s-backups"
RECIPIENTS="/etc/rancher/k3s-backup-recipients.txt"
SSH_CONFIG="/root/.ssh/k3s-backup.conf"
REMOTE_ROOT="/srv/backups/k3s-lab/control-plane"

SSH=(ssh -F "$SSH_CONFIG")
SCP=(scp -F "$SSH_CONFIG")

exec 9>/run/lock/k3s-backup.lock
flock -n 9 || {
    echo "Another backup is running"
    exit 1
}

echo "=== Backup started: $(date -u) ==="

# Validate prerequisites before interrupting Kubernetes.
test -r "$RECIPIENTS"
test -r "$SSH_CONFIG"
command -v age >/dev/null

"${SSH[@]}" backup-repository \
    "test -d '$REMOTE_ROOT' && test -w '$REMOTE_ROOT'"

# Identify the newly created recovery point.
MARKER=$(mktemp)
trap 'rm -f "$MARKER"' EXIT

/usr/local/sbin/backup-control-plane.sh

mapfile -t POINTS < <(
    find "$BACKUP_ROOT" \
        -mindepth 1 -maxdepth 1 \
        -type d -name 'disaster-recovery-*' \
        -newer "$MARKER"
)

[[ "${#POINTS[@]}" -eq 1 ]]

cd "${POINTS[0]}"

POINT=$(basename "$PWD")
ARCHIVE="k3s-server-backup.tar.gz"
ENCRYPTED="$ARCHIVE.age"

echo "=== Recovery point: $POINT ==="

sha256sum -c SHA256SUMS

age -R "$RECIPIENTS" \
    -o "$ENCRYPTED.partial" "$ARCHIVE"

mv "$ENCRYPTED.partial" "$ENCRYPTED"

sha256sum "$ENCRYPTED" > ENCRYPTED-SHA256SUMS

sha256sum -c ENCRYPTED-SHA256SUMS

echo "=== Remote transfer ==="

"${SSH[@]}" backup-repository \
    "mkdir -m 0700 '$REMOTE_ROOT/$POINT'"

"${SCP[@]}" \
    "$ENCRYPTED" ENCRYPTED-SHA256SUMS SHA256SUMS \
    "backup-repository:$REMOTE_ROOT/$POINT/"

"${SSH[@]}" backup-repository \
    "cd '$REMOTE_ROOT/$POINT' &&
     sha256sum -c ENCRYPTED-SHA256SUMS &&
     touch .verified"

# Remove the newly created plaintext archive only
# after successful remote checksum verification.
rm -f -- "$ARCHIVE"

echo "=== Kubernetes recovery ==="

systemctl is-active k3s

kubectl wait --for=condition=Ready nodes \
    --all --timeout=300s

kubectl get nodes

echo "=== Backup completed: $(date -u) ==="
