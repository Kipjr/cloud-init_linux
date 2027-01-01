# Provisioning

Supports Debian 12/13 and Ubuntu 24.04/26.04.

SCSI IDs: 2=data (LVM/XFS, largest), 3=logs (8 GiB ext4), 4=home (LVM/ext4 8 GiB), 5=audit (4 GiB ext4). The OS disk is detected from `/` and is never repartitioned. IDs must be contiguous. With fewer disks, unused mounts remain on the parent filesystem as specified. `/tmp` is 1 GiB tmpfs.

`PREDEFINED_ADMIN_USERNAME` uses UID 1001 and sudo. `PREDEFINED_DOCKER_USERNAME` uses UID 2001 and GID 2001. Both accounts are members of the shared Docker group and can edit shared configuration/Compose files.

CIS Level 1, SSH public-key-only access, unattended upgrades, Netplan, remote rsyslog forwarding and Microsoft Defender for Endpoint are configured by category tasks. Default remote syslog is `192.168.2.100:514/tcp`; override `remote_syslog_server` for your environment. Defender onboarding is a separate tenant action.

For static Netplan, set `netplan_interface`, `netplan_dhcp4: false`, `netplan_addresses`, `netplan_gateway4`, and `netplan_nameservers`. Confirm values before applying remotely.

The playbook expects blank extra disks. Existing signatures stop provisioning unless `storage_allow_disk_wipe: true` is set for a deliberate initialization. Never enable this as a persistent default.
