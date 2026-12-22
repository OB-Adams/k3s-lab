#!/usr/bin/env bash

set -Eeuo pipefail
umask 077

BACKUP_ROOT="/root/k3s-backups"
TIMESTAMP=$(date -u +%Y%m%dT%H%M%SZ)
BACKUP_DIR="${BACKUP_ROOT}/disaster-recovery-${TIMESTAMP}"
ARCHIVE="${BACKUP_DIR}/k3s-server-backup.tar.gz"

RESTART_REQUIRED=0

cleanup() {
    local rc=$?
    trap - EXIT

    if (( RESTART_REQUIRED )); then
        echo "Ensuring k3s is restarted..."
        systemctl start k3s || rc=1
    fi

    if (( rc != 0 )); then
        echo "ERROR: Backup did not complete successfully." >&2
    fi

    exit "$rc"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

systemctl is-active --quiet k3s

install -d -m 0700 "$BACKUP_ROOT"
mkdir -m 0700 "$BACKUP_DIR"

BACKUP_PATHS=(
    var/lib/rancher/k3s/server
    etc/rancher/k3s
)

for path in \
    etc/systemd/system/k3s.service \
    etc/systemd/system/k3s.service.env \
    etc/systemd/system/k3s.service.d
do
    if [[ -e "/$path" ]]; then
        BACKUP_PATHS+=("$path")
    fi
done

k3s --version > "$BACKUP_DIR/k3s-version.txt"

echo "Backup started: $(date -u)"
echo "Stopping k3s for consistent backup..."

RESTART_REQUIRED=1
systemctl stop k3s

if systemctl is-active --quiet k3s; then
    echo "ERROR: k3s is still active." >&2
    exit 1
fi

echo "Creating archive..."

tar --acls --xattrs --selinux --numeric-owner \
    -czf "$ARCHIVE" \
    -C / "${BACKUP_PATHS[@]}"

echo "Restarting k3s..."

systemctl start k3s
systemctl is-active --quiet k3s
RESTART_REQUIRED=0

echo "Validating archive..."

gzip -t "$ARCHIVE"
tar -tzf "$ARCHIVE" > "$BACKUP_DIR/archive-contents.txt"

(
    cd "$BACKUP_DIR"
    sha256sum k3s-server-backup.tar.gz > SHA256SUMS
    sha256sum -c SHA256SUMS
)

echo "Backup completed: $(date -u)"
echo "Backup location: $BACKUP_DIR"

du -sh "$BACKUP_DIR"
