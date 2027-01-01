# cloud-init_linux

Ansible provisioning for secure rootless Docker VMs.

## Supported operating systems
- Debian 12
- Debian 13
- Ubuntu Server 24.04 LTS
- Ubuntu Server 26.04 LTS

The playbook rejects all other operating systems. It does not install or configure the OS.

## Disk layout
The OS disk is identified from the mounted root filesystem. The playbook never repartitions or formats it. It validates that the data disk is largest and the OS disk is second largest.

| SCSI ID | Purpose | Layout |
|---:|---|---|
| 2 | Data (largest additional disk) | GPT, LVM, XFS, `/mnt/data` |
| 3 | Logs | 8 GiB ext4, `/var/log` |
| 4 | Home | LVM, ext4, `/home` |
| 5 | Audit | 4 GiB ext4, `/var/log/audit` |

| VM disks | Result |
|---:|---|
| 2 | OS + data. Home, logs and audit stay on OS filesystem. |
| 3 | OS + data + logs. Audit stays inside `/var/log`. |
| 4 | OS + data + logs + home. Audit stays inside `/var/log`. |
| 5 | All dedicated filesystems. |

Disk IDs must be contiguous from 2. Additional disks must be blank on first run. Existing GPT disks are accepted for repeat runs. Existing filesystem signatures are not erased. Back up the VM before provisioning.

`/tmp` is a 1 GiB tmpfs with `nosuid`, `nodev` and `noexec`.

## Accounts
Set `PREDEFINED_ADMIN_USERNAME`, `PREDEFINED_DOCKER_USERNAME` and `PREDEFINED_ADMIN_SSH_KEYS` as Ansible variables.
- Admin account: UID 1001; member of `sudo` and the Docker group.
- Docker account: UID 2001; primary group GID 2001; runs rootless Docker.
- Both accounts can edit Docker configuration, Compose files and rootless containerd user data under `/mnt/data` through group ownership and ACLs. System containerd state remains root-owned and inaccessible to the Docker account.

## Required configuration
- `PREDEFINED_ADMIN_USERNAME`
- `PREDEFINED_DOCKER_USERNAME`
- `PREDEFINED_ADMIN_SSH_KEYS`: list of public SSH keys for the administrator.
- `remote_syslog_server`: remote syslog host or IP.
- `netplan_configuration`: complete Netplan YAML mapping.

Example extra-vars:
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

The playbook does not guess interface names or network addressing. It writes the supplied mapping to `/etc/netplan/99-cloud-init-linux.yaml`.

## Security
- CIS Level 1 server remediation through Ansible-Lockdown roles.
- SSH public-key authentication only. Root login, password authentication, TCP forwarding and agent forwarding are disabled.
- AppArmor and auditd enabled.
- rsyslog forwards logs to the configured remote server using TCP by default.
- unattended-upgrades installs updates automatically. Automatic reboot is disabled.
- Microsoft Defender for Endpoint (`mdatp`) is installed from Microsoft's package repository. Tenant onboarding is a separate step.
- Docker Engine runs rootless. Rootful Docker service and socket are disabled.
- Docker and containerd persistent data is stored under `/mnt/data`.

CIS remediation can change system behaviour. Validate the selected role and resulting baseline in a disposable VM before production use.

## Run
```bash
ansible-galaxy collection install -r collections/requirements.yml
ansible-galaxy role install -r roles/requirements.yml
ansible-playbook -i inventory site.yml --ask-become-pass
```

Task entry point: `tasks/category/main.yaml`. Each category is in `tasks/<category>/main.yaml`.

CI checks Ansible lint and playbook syntax. It does not execute disk provisioning against a VM.
