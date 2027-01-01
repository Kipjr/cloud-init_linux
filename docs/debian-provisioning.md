# Debian and Ubuntu provisioning

The Ansible role provisions a secure rootless Docker VM. It does not install or repartition the operating system disk.

## Supported releases

- Debian 12 and 13
- Ubuntu 24.04 and 26.04

Other releases fail the operating-system validation task.

## Storage

The root disk is identified from the mounted `/` filesystem and must use ext4. It is not modified. The playbook validates that the data disk is the largest disk and the OS disk is second largest.

Additional disks use contiguous SCSI IDs:

| SCSI ID | Mount | Layout |
|---:|---|---|
| 2 | `/mnt/data` | Largest additional disk, LVM, XFS, all free space |
| 3 | `/var/log` | 8 GiB ext4 |
| 4 | `/home` | LVM, ext4, all free space on the 8 GiB disk |
| 5 | `/var/log/audit` | 4 GiB ext4 |

With only SCSI ID 2, logs, home and audit remain on the OS filesystem. With ID 3, audit remains within `/var/log`. With IDs 2, 3 and 4, home is separate and audit remains within `/var/log`. With IDs 2 through 5, all filesystems are separate.

The additional disks must be blank on first run. Existing GPT signatures are accepted for repeat runs. Existing filesystem signatures are not erased. Filesystems are mounted by UUID where applicable. Migration staging under `/mnt/data/.bootstrap` remains available until the destination marker exists, so a run interrupted after mounting can resume data restoration.

`/tmp` is mounted as a 1 GiB tmpfs with `nosuid,nodev,noexec`.

## Accounts and Docker storage

Set `PREDEFINED_ADMIN_USERNAME`, `PREDEFINED_DOCKER_USERNAME` and `PREDEFINED_ADMIN_SSH_KEYS`.

- Admin UID 1001; member of sudo and the shared Docker group.
- Docker user UID 2001; primary group GID 2001; runs rootless Docker.
- Both users can edit Docker configuration, Compose files and rootless containerd user data under `/mnt/data`.
- System containerd state is stored under `/mnt/data/containerd/system`, owned by root with mode 0700.
- Rootless Docker data, Docker configuration and user containerd data are stored under `/mnt/data`.

## Security and operations

- CIS Level 1 server role selected for the supported operating system.
- SSH public-key-only authentication. Root login, password authentication, agent forwarding and TCP forwarding are disabled.
- AppArmor and auditd enabled.
- rsyslog forwards logs to `remote_syslog_server` over TCP by default.
- unattended-upgrades installs updates automatically. Automatic reboot is disabled.
- Microsoft Defender for Endpoint (`mdatp`) is installed from Microsoft's package repository. Tenant onboarding is separate.
- Netplan configuration is supplied with `netplan_configuration`; the playbook does not guess interface names or IP settings.

## Required variables

```yaml
PREDEFINED_ADMIN_USERNAME: adminuser
PREDEFINED_DOCKER_USERNAME: docker
PREDEFINED_ADMIN_SSH_KEYS:
  - ssh-ed25519 AAAA... administrator@workstation
remote_syslog_server: 192.0.2.10
netplan_configuration:
  network:
    version: 2
    ethernets:
      ens18:
        dhcp4: true
        dhcp6: false
```

## Run

```bash
ansible-galaxy collection install -r collections/requirements.yml
ansible-galaxy role install -r roles/requirements.yml
ansible-playbook -i inventory site.yml --ask-become-pass
```

The main task entry point is `tasks/category/main.yaml`. Each action is separated under `tasks/<category>/main.yaml`.

CI validates Ansible lint, playbook syntax, Bash syntax and PowerShell syntax. It does not run destructive storage provisioning against a VM. Validate the storage and CIS roles in a disposable VM before production deployment.
