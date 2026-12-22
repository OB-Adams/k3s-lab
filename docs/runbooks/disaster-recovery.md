# Backup and Disaster Recovery Runbook

## 1. Purpose

This runbook documents backup operations and isolated
control-plane recovery for the four-node k3s lab.

The recovery procedure was validated on a separate ARM64
RHEL virtual machine using the original cluster datastore,
server identity and encryption configuration.

## 2. Recovery Objectives

| Objective | Target |
|---|---|
| Control-plane RPO | 24 hours |
| RTO | 2 hours |
| Retention | Seven successful daily recovery points |
| Automated backup schedule | 03:00 UTC daily |

These are planning targets rather than measured guarantees.
Persistent volume backups require manual coordination.

## 3. Infrastructure and Backup Locations

| Component | Location |
|---|---|
| Control plane | k3s-cp |
| Backup repository | Rocky Linux, 192.168.0.60 |
| Administration workstation | macOS |
| Recovery environment | Separate ARM64 RHEL VM |
| Local control-plane staging | /root/k3s-backups |
| Remote control-plane backups | /srv/backups/k3s-lab/control-plane |
| Remote volume backups | /srv/backups/k3s-lab/persistent-volumes |
| Workstation backup copies | $HOME/k3s-lab-backups |
| Workstation age identity | $HOME/.config/age/k3s-lab-backup.key |

The age private identity must not be transferred to backup
servers or committed to Git.

## 4. Backup Operations

### 4.1 Control-plane backup

Run on k3s-cp as root:

```bash
systemctl start k3s-backup.service

systemctl show k3s-backup.service \
    -p Result -p ExecMainStatus

journalctl -u k3s-backup.service -n 50 --no-pager

systemctl list-timers k3s-backup.timer
```

The backup workflow:

1. Acquires an exclusive execution lock.
2. Stops k3s to obtain a consistent SQLite backup.
3. Archives server state, identity and configuration.
4. Restarts k3s.
5. Verifies the archive checksum.
6. Encrypts the archive using age.
7. Transfers the encrypted archive to the backup repository.
8. Verifies the remote checksum.
9. Marks the remote recovery point as verified.
10. Removes the newly created plaintext archive.
11. Checks service availability and node readiness.

Cold backups temporarily interrupt control-plane availability.

### 4.2 Persistent volume backup

Identify the PV, backing filesystem and owning node:

```bash
kubectl get pv
kubectl get pvc -A
kubectl get pods -A -o wide
```

Coordinate workload shutdown before archiving active
node-local storage.

The reusable backup-volume.sh script accepts a backup
name and source directory:

```bash
bash backup-volume.sh <backup-name> <source-directory>
```

Run the script on the host containing the source data.
Ensure the age executable and public recipient configuration
are available.

After backup completion, restore the workload's original
replica count and validate its availability.

Transfer the encrypted archive and checksum to the remote
repository and administration workstation.

Do not archive a live database filesystem without an
appropriate consistency mechanism.

## 5. Retrieve and Verify a Recovery Point

Run on macOS.

Select an existing verified recovery point:

```bash
RECOVERY_POINT="disaster-recovery-20261221T233951Z"

REMOTE_ROOT="/srv/backups/k3s-lab/control-plane"

LOCAL_ROOT="$HOME/k3s-lab-backups/control-plane"

mkdir -p "$LOCAL_ROOT"
chmod 700 "$LOCAL_ROOT"

scp -r \
    "root@192.168.0.60:$REMOTE_ROOT/$RECOVERY_POINT" \
    "$LOCAL_ROOT/"
```

From the local repository root, verify the downloaded backup:

```bash
bash scripts/backup/verify-backups.sh \
    "$LOCAL_ROOT/$RECOVERY_POINT"
```

Verification checks archive integrity and confirms that
the encrypted archive can be decrypted.

A successful archive verification is not equivalent to
a successful Kubernetes restoration.

## 6. Prepare the Recovery VM

Use a separate VM with compatible CPU architecture and
sufficient memory and disk capacity.

The validated environment used:

- RHEL 10.3.
- ARM64 architecture.
- Five virtual CPUs.
- Approximately 3.5 GiB RAM.
- SELinux enforcing.
- No existing k3s installation.

Inspect the recovery VM:

```bash
hostname
uname -m
cat /etc/os-release
free -h
df -h /
getenforce

command -v k3s
systemctl list-unit-files 'k3s*'
```

Do not perform this procedure on a live cluster node.

Create a protected recovery workspace:

```bash
install -d -m 0700 /root/k3s-recovery
```

## 7. Stage the Matching K3s Binary

Run on macOS.

Set the SSH destination to the recovery VM:

```bash
RECOVERY_HOST="root@192.168.0.43"

umask 077

STAGE=$(mktemp -d)

scp k3s-cp:/usr/local/bin/k3s "$STAGE/k3s"

(
    cd "$STAGE"
    shasum -a 256 k3s > K3S-SHA256SUMS
)

scp "$STAGE/k3s" \
    "$STAGE/K3S-SHA256SUMS" \
    "$RECOVERY_HOST:/root/k3s-recovery/"

rm -rf -- "$STAGE"
```

The binary must match the version associated with the
selected recovery point.

For this recovery exercise, the version was
v1.37.3+k3s1.

## 8. Decrypt and Transfer the Backup

Run on macOS.

```bash
(
    set -euo pipefail

    BACKUP_DIR="$HOME/k3s-lab-backups/control-plane/$RECOVERY_POINT"

    KEY="$HOME/.config/age/k3s-lab-backup.key"

    age --decrypt -i "$KEY" \
        "$BACKUP_DIR/k3s-server-backup.tar.gz.age" |
        ssh "$RECOVERY_HOST" \
        'umask 077; cat > /root/k3s-recovery/k3s-server-backup.tar.gz'

    scp "$BACKUP_DIR/SHA256SUMS" \
        "$RECOVERY_HOST:/root/k3s-recovery/"
)
```

The age private identity remains on the workstation.
Decrypted archive contents are transferred through SSH.

Run on the recovery VM:

```bash
cd /root/k3s-recovery

sha256sum -c K3S-SHA256SUMS
sha256sum -c SHA256SUMS

gzip -t k3s-server-backup.tar.gz

chmod 700 k3s
./k3s --version
```

Do not proceed if any integrity or version check fails.

## 9. Establish Network Isolation

The recovered cluster retains its original identity.
It must not communicate with the live cluster.

Create an isolated network namespace:

```bash
ip netns add k3s-recovery

ip -n k3s-recovery link set lo up

ip -n k3s-recovery link add recovery0 type dummy

ip -n k3s-recovery addr add \
    192.0.2.10/32 dev recovery0

ip -n k3s-recovery link set recovery0 up
```

Verify isolation:

```bash
ip -n k3s-recovery -br a

ip -n k3s-recovery route show

ip -n k3s-recovery route get 192.168.0.71
```

Expected:

- Loopback and dummy interfaces only.
- No external network routes.
- Original control-plane address unreachable.

The host network namespace remains unchanged, preserving
administrative SSH connectivity.

## 10. Extract the Backup

Run on the recovery VM:

```bash
cd /root/k3s-recovery

install -d -m 0700 restored

tar --acls --xattrs --selinux \
    --numeric-owner --same-owner --same-permissions \
    -xzf k3s-server-backup.tar.gz \
    -C restored
```

Verify critical recovery files without displaying contents:

```bash
SERVER="/root/k3s-recovery/restored/var/lib/rancher/k3s/server"

for file in \
    db/state.db \
    token \
    cred/encryption-config.json \
    tls/server-ca.crt
do
    if test -s "$SERVER/$file"; then
        echo "PASS: $file"
    else
        echo "FAIL: $file"
    fi
done
```

All critical files must be present before startup.

## 11. Configure the Recovered Control Plane

Create a recovery-specific configuration:

```bash
cd /root/k3s-recovery

umask 077

cat > recovery.yaml <<'CONFIG'
data-dir: /var/lib/rancher/k3s
disable-agent: true
bind-address: 127.0.0.1
advertise-address: 192.0.2.10
node-ip: 192.0.2.10
https-listen-port: 6443
secrets-encryption: true
disable-cloud-controller: true
disable-helm-controller: true
write-kubeconfig: /root/k3s-recovery/kubeconfig.yaml
write-kubeconfig-mode: "0600"
CONFIG
```

The API bind address determines where the server listens.

The advertise address identifies the API endpoint to
Kubernetes components and must not be a loopback address.

Agentless mode prevents the recovery VM from running
a local Kubernetes workload agent.

## 12. Start the Recovered Control Plane

The restored internal kubeconfig files reference absolute
paths under /var/lib/rancher/k3s.

A private mount namespace preserves these expected paths
without globally replacing the recovery VM's filesystem.

```bash
cd /root/k3s-recovery

mkdir -p /var/lib/rancher/k3s

nohup ip netns exec k3s-recovery \
    unshare --mount --propagation private \
    bash -c '
        set -e

        mount --bind \
            /root/k3s-recovery/restored/var/lib/rancher/k3s \
            /var/lib/rancher/k3s

        exec /root/k3s-recovery/k3s server \
            --config /root/k3s-recovery/recovery.yaml
    ' > recovery.log 2>&1 < /dev/null &

echo $! > recovery.pid
```

The network namespace isolates network communication.

The mount namespace isolates the filesystem mount view.

The bind mount exposes the restored directory at the
original k3s data path without copying its contents.

No permanent k3s systemd service is installed.

## 13. Validate Recovery

Define a temporary kubectl helper:

```bash
rk() {
    ip netns exec k3s-recovery \
        /root/k3s-recovery/k3s kubectl \
        --kubeconfig=/root/k3s-recovery/kubeconfig.yaml \
        "$@"
}
```

Check API readiness:

```bash
rk get --raw='/readyz'
```

Expected output:

```text
ok
```

If the API is still initializing, retry after a short delay.

If the process exits, inspect the startup log:

```bash
grep 'level=fatal' /root/k3s-recovery/recovery.log
```

Validate recovered Kubernetes resources:

```bash
rk get namespaces

rk get nodes

rk get deployments,statefulsets -n lab-app

rk get pv

rk get pvc -A

rk get secrets -n lab-app
```

### Validated recovery results

| Resource | Recovered count |
|---|---:|
| Namespaces | 9 |
| Node records | 4 |
| Application controllers | 3 |
| PersistentVolumes | 5 |
| PersistentVolumeClaims | 5 |
| Application Secrets | 4 |

These counts correspond to the tested recovery point
and may differ for future backups.

Recovered node readiness and workload availability fields
represent stored cluster status, not running workloads
inside the recovery environment.

Secret listing validates Secret readability without
displaying credential values.

PersistentVolume and PersistentVolumeClaim recovery
validates Kubernetes storage metadata, not mounted data.

## 14. Troubleshooting

| Symptom | Cause | Resolution |
|---|---|---|
| Invalid loopback advertise address | Kubernetes endpoint validation | Use the isolated dummy interface address |
| Missing client certificates at original paths | Restored absolute kubeconfig references | Use a private mount namespace and bind mount |
| Metrics API unavailable | Original workloads are intentionally unreachable | Expected isolation limitation |
| Connection refused | API not ready or process exited | Inspect readiness and fatal startup logs |

See ../troubleshooting.md, Incident 006, for the
original recovery troubleshooting record.

## 15. Clean Up the Recovery Environment

Stop the temporary server:

```bash
cd /root/k3s-recovery

kill -TERM "$(cat recovery.pid)"

sleep 10

ip netns pids k3s-recovery
```

The final command must return no process IDs.

If processes remain, investigate before removing files.

Remove the isolated environment:

```bash
(
    set -e

    if [ -n "$(ip netns pids k3s-recovery)" ]; then
        echo "Recovery processes still running"
        exit 1
    fi

    ip netns delete k3s-recovery

    cd /root

    rm -rf -- /root/k3s-recovery
)

unset -f rk
```

The decrypted archive, restored datastore, private keys
and temporary kubeconfig are removed.

The private bind mount disappears when its mount namespace
is released.

Ordinary file deletion is not guaranteed secure erasure
from underlying storage or VM snapshots.

## 16. Recovery Boundaries

This procedure validates:

- Encrypted backup retrieval and decryption.
- Kubernetes datastore restoration.
- Cluster identity restoration.
- Secret readability.
- Recovery of Kubernetes resource objects.
- Isolated control-plane startup.

It does not validate:

- Full application disaster recovery.
- Rejoining original worker nodes.
- Restoration of every volume into running workloads.
- Automatic failover or high availability.
- Measured RPO and RTO compliance.

## 17. Evidence

See the Milestone 10 validation section in
../milestones.md and the associated screenshots.

## 18. References

- https://docs.k3s.io/datastore/backup-restore
- https://docs.k3s.io/cli/server
- https://docs.k3s.io/security/secrets-encryption
- https://man7.org/linux/man-pages/man7/mount_namespaces.7.html
- https://man7.org/linux/man-pages/man7/network_namespaces.7.html
- https://man7.org/linux/man-pages/man8/mount.8.html
- https://man7.org/linux/man-pages/man1/unshare.1.html
- https://man7.org/linux/man-pages/man8/ip-netns.8.html
- https://github.com/FiloSottile/age
- https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html
