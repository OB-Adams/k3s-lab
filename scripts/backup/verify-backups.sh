#!/usr/bin/env bash

set -euo pipefail

DIRECTORY="${1:?Usage: verify-backups.sh BACKUP_DIRECTORY}"
KEY="${AGE_IDENTITY:-$HOME/.config/age/k3s-lab-backup.key}"

cd "$DIRECTORY"

if [[ -f ENCRYPTED-SHA256SUMS ]]; then
    CHECKSUM=ENCRYPTED-SHA256SUMS
else
    CHECKSUM=SHA256SUMS
fi

shasum -a 256 -c "$CHECKSUM"

for ARCHIVE in ./*.tar.gz.age; do
    age --decrypt -i "$KEY" "$ARCHIVE" | gzip -t

    echo "$ARCHIVE: Decryption and compression PASS"
done

echo "Backup verification: PASS"
