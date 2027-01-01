# Debian provisioning

The Debian playbook supports Debian 12 and Debian 13. Ansible is the only provisioning engine. The Bash and PowerShell scripts bootstrap the repository and Ansible controller dependencies, then run `site.yml`.

## Runtime defaults

| Variable | Default | Description |
|---|---:|---|
| `docker_install` | `true` | Install Docker and containerd |
| `docker_type` | `rootless` | `rootless` or `rootful` (also accepts legacy `rootfull`) |
| `docker_rootless_user` | `docker` | Dedicated rootless daemon account |
| `storage_enabled` | `true` | Configure additional disks |
| `storage_allow_disk_wipe` | `false` | Permit erasing signatures on selected disks |
| `dockhand_install` | `true` | Deploy Dockhand when Docker is enabled |
| `dockhand_port` | `3000` | Host TCP port for Dockhand |

Set `docker_install: false` to skip Docker, containerd and Dockhand. Set `docker_type: rootful` to use the system Docker daemon.

## Disk policy

The storage task identifies the physical disk that backs `/`, excludes it, and preserves the remaining devices in the order reported by `lsblk`.

| Physical disk count | Allocation |
|---:|---|
| 1 | No extra disk |
| 2 | Second disk: LVM logical volume mounted at `/mnt/data` |
| 3 or more | Second disk: `/mnt/data`; third disk: `/var/log` |

The playbook installs `lvm2` when extra disks are present. It creates a separate volume group on each selected disk. The data volume uses the configured `storage_data_fstype` (ext4 by default); the log volume uses ext4.

**Safety:** disks with existing signatures are not erased by default. Set `storage_allow_disk_wipe: true` only when the selected disk is confirmed disposable. This setting allows `wipefs` to remove signatures. It does not back up data. Existing volume groups created by this playbook are detected on later runs.

When a dedicated log disk is provisioned, existing `/var/log` contents are copied before the new filesystem is mounted.

## Runtime data paths

| Service | Data path |
|---|---|
| Rootful Docker | `/mnt/data/docker` |
| Rootless Docker | `/mnt/data/docker-rootless` |
| containerd | `/mnt/data/containerd` |
| Dockhand | `/mnt/data/dockhand` |

Docker and containerd systemd units receive `RequiresMountsFor=/mnt/data`. If an additional data disk was detected but `/mnt/data` is not mounted, the Docker task fails instead of placing runtime data on the OS filesystem.

Existing runtime data is copied with `rsync` when the destination is empty:
- Rootful Docker: `/var/lib/docker` to `/mnt/data/docker`.
- Rootless Docker: the default `~/.local/share/docker` to `/mnt/data/docker-rootless`.
- containerd: `/var/lib/containerd` to `/mnt/data/containerd`.

Migration markers make completed copies repeatable. If both source and destination contain data without a migration marker, the playbook stops. It does not merge or delete runtime data. Existing custom rootful Docker, rootless Docker and containerd data roots are detected from their configuration and copied when the destination is empty.

## Dockhand

When Docker is enabled, the playbook creates the following under the Ansible connection user's home for rootful Docker, or the configured rootless user's home for rootless Docker:

```text
~/docker/dockhand/
├── docker-compose.yml
└── .env
```

The Compose file uses `fnsys/dockhand:latest`, mounts the selected Docker socket, and stores application data at `/mnt/data/dockhand`. Socket path, user IDs, image and published port are stored in the mode-0600 `.env` file.

## Run with Ansible Semaphore

1. Add this repository as a Semaphore project.
2. Configure an inventory for the Debian hosts.
3. Install collections from `collections/requirements.yml` in the project environment.
4. Create a task template using `site.yml`.
5. Set become to root (or supply the required become variables).
6. Supply variables through the template's Environment / Extra Variables.

Example Extra Variables:

```yaml
ansible_become: true
ansible_become_method: sudo
docker_install: true
docker_type: rootless
docker_rootless_user: docker
storage_enabled: true
storage_allow_disk_wipe: false
dockhand_install: true
deb12_run_task_disk: true
deb12_run_task_docker: true
deb13_run_task_disk: true
deb13_run_task_docker: true
```

Do not set `storage_allow_disk_wipe` to true as a routine setting.

## Standalone bootstrap

Run from an existing repository checkout to reuse its content. If no checkout is found in the current directory or `CLOUD_INIT_REPO_DIR`, the script clones the selected branch into the user's cache directory.

Bash:

```bash
curl -fsSL https://raw.githubusercontent.com/Kipjr/cloud-init_linux/feature/debian-ansible-provisioning/standalone_ansible_playbook.sh | bash
```

PowerShell 7 on Debian:

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Kipjr/cloud-init_linux/feature/debian-ansible-provisioning/standalone_ansible_playbook.ps1" -OutFile "$HOME/install-cloud-init.ps1"
& "$HOME/install-cloud-init.ps1"
```

To select another checkout location, set `CLOUD_INIT_REPO_DIR`. To pass Ansible arguments, set `ANSIBLE_EXTRA_ARGS`, for example `-e @vars.yml -v`.

## Limitations

- Disk order follows the order returned by `lsblk`; verify hardware enumeration before enabling provisioning on servers with multiple data disks.
- Existing storage layouts are not migrated automatically.
- If an existing selected disk has signatures but is not part of the expected volume group, provisioning stops for manual review.
- Rootless Docker requires systemd user services, subordinate UID/GID ranges and user lingering.
- The playbook does not configure firewall exposure for Dockhand. Restrict port 3000 through the host firewall or a reverse proxy.
