# cloud-init_linux

Ansible provisioning for secure Docker rootless virtual machines.

## Supported operating systems

- Debian 12 and 13
- Ubuntu 24.04 and 26.04

All other distributions and releases are rejected before provisioning. The playbook does not install or modify the operating system.

## Storage design

The OS disk is detected from the device backing `/` and is never selected for partitioning. Additional disks use fixed SCSI target IDs:

| SCSI ID | Mount | Layout |
|---:|---|---|
| 2 | `/mnt/data` | Largest disk, LVM, XFS, all free space |
| 3 | `/var/log` | 8 GiB, ext4 |
| 4 | `/home` | LVM, 8 GiB logical volume, ext4 |
| 5 | `/var/log/audit` | 4 GiB, ext4 |

The data disk must be larger than the OS disk and the largest selected data disk. IDs must be contiguous.

| Extra disks | Result |
|---:|---|
| 1 (ID 2) | Data; logs, home and audit remain on OS disk |
| 2 (IDs 2–3) | Data and logs; audit remains inside log filesystem; home remains on OS disk |
| 3 (IDs 2–4) | Data, logs and home; audit remains inside log filesystem |
| 4 (IDs 2–5) | Separate data, logs, home and audit filesystems |

The playbook expects uninitialized disks. Existing signatures stop provisioning by default. Set `storage_allow_disk_wipe: true` only for an intentional first-time disk wipe. Do not leave it enabled as a routine setting.

`/tmp` is mounted as a 1 GiB tmpfs. The OS root filesystem is left in place.

## Accounts

| Account | UID | Primary group GID | Membership |
|---|---:|---:|---|
| `PREDEFINED_ADMIN_USERNAME` | 1001 | 1001 | sudo and Docker shared group |
| `PREDEFINED_DOCKER_USERNAME` | 2001 | 2001 | Docker shared group |

Set Ansible variables `PREDEFINED_ADMIN_USERNAME` and `PREDEFINED_DOCKER_USERNAME`. Defaults are `admin` and `docker`. Both users can edit shared Docker configuration and Compose files. Rootless Docker runtime data remains private to the Docker account.

## Security and operations

- CIS Level 1 is enabled by default for all four supported OS releases.
- SSH uses public-key authentication only. Root login and password authentication are disabled.
- Supply `admin_ssh_authorized_keys` or ensure the provisioning account has an `authorized_keys` file. Its keys are copied to the admin account.
- Automatic APT updates use `unattended-upgrades`.
- rsyslog forwards events to `remote_syslog_server` over TCP. Default: `192.168.2.100:514`.
- Microsoft Defender for Endpoint (`mdatp`) is installed by default on x86_64. Tenant onboarding is separate.
- Netplan manages the primary interface. DHCP is the default.
- Docker, rootless Docker and containerd data are stored below `/mnt/data`.

## Main variables

| Variable | Default | Purpose |
|---|---|---|
| `cis_l1_enabled` | `true` | Apply CIS Level 1 |
| `remote_syslog_server` | `192.168.2.100` | Remote syslog destination |
| `storage_allow_disk_wipe` | `false` | Permit erasing unexpected signatures |
| `docker_install` | `true` | Install Docker Engine |
| `docker_type` | `rootless` | Docker mode |
| `mdatp_install` | `true` | Install Microsoft Defender |
| `netplan_dhcp4` | `true` | DHCP on primary interface |

## Run

- Semaphore: use `site.yml`, configure become as root, and install collections from `collections/requirements.yml`.
- Bash: `standalone_ansible_playbook.sh`.
- PowerShell 7: `standalone_ansible_playbook.ps1`.

See [Debian/Ubuntu provisioning details](docs/debian-provisioning.md).
