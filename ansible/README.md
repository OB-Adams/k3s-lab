# K3s Infrastructure Automation

Ansible-based configuration management and lifecycle automation
for the existing four-node K3s cluster and dedicated NFS server.

## Requirements

- macOS administration workstation
- Ansible installed through Homebrew
- Ansible Core 2.21.4 (tested environment)
- SSH connectivity to all five infrastructure hosts
- Dedicated automation SSH identity
- Python 3.12 on managed hosts
- All lab VMs powered on during maintenance

## Project Structure

| Component | Responsibility |
|---|---|
| inventories/lab | Infrastructure inventory and group variables |
| playbooks | Infrastructure operation orchestration |
| roles/preflight | Host, cluster, storage and backup readiness |
| roles/common | Shared packages, services and time synchronization |
| roles/k3s_node | Kubernetes host configuration |
| roles/nfs_server | NFS server configuration |
| roles/k3s_upgrade | Verified artifacts and controlled upgrades |

## Authentication

Automation uses a dedicated SSH key and password-locked Ansible
account. SSH host key verification remains enabled.

Privileged operations use sudo. The automation account has broad
sudo privileges and must be treated as a privileged identity.

Private keys and credentials are maintained outside the repository.

## Usage

Execute commands from the ansible directory.

Install required collections:

```bash
ansible-galaxy collection install -r requirements.yml
```

Inspect inventory:

```bash
ansible-inventory --graph
```

Validate automation access:

```bash
ansible-playbook playbooks/validate-access.yml
```

Validate infrastructure:

```bash
ansible-playbook playbooks/preflight.yml
```

Preview configuration changes:

```bash
ansible-playbook playbooks/configure.yml --check --diff
```

Apply declarative configuration:

```bash
ansible-playbook playbooks/configure.yml
```

Prepare upgrade artifacts:

```bash
ansible-playbook playbooks/prepare-upgrade.yml
```

Execute controlled upgrade:

```bash
ansible-playbook playbooks/upgrade.yml
```

## Upgrade Strategy

The target version is explicitly defined in
inventories/lab/group_vars/k3s_cluster.yml.

The upgrade workflow:

1. Validates infrastructure readiness.
2. Checks patch-level version compatibility.
3. Downloads and verifies ARM64 release binaries.
4. Creates a fresh encrypted control-plane backup.
5. Upgrades the control plane.
6. Upgrades workers sequentially.
7. Validates node readiness and version convergence.
8. Repeats infrastructure preflight checks.

Workers are cordoned during upgrades and uncordoned after
successful validation. Existing workloads are not deliberately
evicted through a drain operation.

## Operational Boundaries

- Single-control-plane architecture permits temporary API downtime.
- Historical backup failures are advisory during routine preflight.
- Fresh successful backups are mandatory before upgrades.
- Upgrades stop when an operation or validation fails.
- Automatic rollback is not implemented.
- Failed worker upgrades may require manual uncordoning.
- Existing K3s configuration, NFS exports and firewall rules
  are not replaced by these roles.
- This project manages an existing cluster rather than provisioning
  a new cluster from bare infrastructure.

Recovery procedures are documented in
[the disaster recovery runbook](../docs/runbooks/disaster-recovery.md).

## Validated Lifecycle

- Source version: v1.37.3+k3s1
- Target version: v1.37.4+k3s1
- Architecture: ARM64
- Kubernetes nodes: four
- Dedicated storage server: one

Validation covered bootstrap, preflight, configuration convergence,
controlled upgrade, post-upgrade workload health and repeated
execution without unnecessary changes.
