#!/usr/bin/env bash

set -euo pipefail
umask 077

NAME="${1:?Usage: backup-volume.sh NAME SOURCE}"
SOURCE="${2:?Source directory required}"

[[ "$NAME" =~ ^[a-zA-Z0-9_-]+$ ]]
test -d "$SOURCE"

RECIPIENTS="/etc/rancher/k3s-backup-recipients.txt"
BACKUP_ROOT="/root/k3s-pv-backups"
TIMESTAMP=$(date -u +%Y%m%dT%H%M%SZ)
BACKUP_DIR="$BACKUP_ROOT/$NAME-$TIMESTAMP"
ARCHIVE="$NAME-data.tar.gz.age"

test -r "$RECIPIENTS"

install -d -m 0700 "$BACKUP_ROOT"
mkdir -m 0700 "$BACKUP_DIR"

cd "$BACKUP_DIR"

trap 'rm -f "$ARCHIVE.partial"' EXIT

echo "=== Backing up $NAME ==="
du -sh "$SOURCE"

tar --acls --xattrs --selinux --numeric-owner \
    -czf - -C "$SOURCE" . |
age -R "$RECIPIENTS" -o "$ARCHIVE.partial"

mv "$ARCHIVE.partial" "$ARCHIVE"

sha256sum "$ARCHIVE" > SHA256SUMS
sha256sum -c SHA256SUMS

echo "Backup location: $BACKUP_DIR"
ls -lh
