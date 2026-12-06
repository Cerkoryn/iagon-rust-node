# Iagon Storage Node on TrueNAS SCALE

> [!WARNING]
> **The Docker image in this repository is no longer supported.** It runs Iagon's
> V2 ("classic") Rust node. Iagon retires V2 at Cardano epoch 673
> (2026-12-10 21:44 UTC), after which the image cannot run a node. It cannot be
> updated to V3 either: V3 is installed and kept up to date by Iagon's own helper,
> which runs as systemd services.
>
> To keep your node, migrate it to V3. On TrueNAS SCALE, follow the guide below.
> The old image documentation is kept in
> [docs/legacy-v2-docker-image.md](docs/legacy-v2-docker-image.md) for reference.

This guide runs Iagon's official V3 installer inside a TrueNAS **Container**
(LXC). The node keeps its storage on your existing dataset, starts with the NAS,
and is updated by Iagon's helper. You don't need a VM, a custom image or any open
ports.

Tested on TrueNAS 25.10.4 with Iagon node and helper 3.1.35, migrating a node that
ran this image. TrueNAS still labels Containers as experimental.

## What you need

- TrueNAS SCALE 25.10 or later, with Containers enabled on a pool.
- The folders you mounted into the old app: the app/config folder (mounted at
  `/opt/iagon`) and the storage folder (mounted at `/mnt/iagon-storage`).
- The Cardano wallet that owns the node, to pair it with your account.

The examples below assume the layout this image's docs recommended: one dataset,
`/mnt/tank/iagon`, holding the folders `iagon-rust-app` and `iagon-storage`.
Replace the paths with your own.

## 1. Stop the old app and snapshot

1. Stop the old app in **Apps**. A crash-looping app can show as stopped while
   Docker keeps restarting it, so check from a NAS shell. Nothing should be `Up` or
   `Restarting`:

   ```bash
   sudo docker ps -a --filter name=iagon --format '{{.Names}}\t{{.Status}}'
   ```

   If it is, stop it and keep it from coming back:

   ```bash
   sudo docker update --restart=no <name> && sudo docker stop <name>
   ```

   Never run the old app and the V3 node against the same files.

2. Snapshot the dataset so you can roll back:

   ```bash
   sudo zfs snapshot -r tank/iagon@pre-v3
   ```

## 2. Give the container access to the folders

A TrueNAS container's root user is UID `2147000001` on the host
(`truenas_container_unpriv_root`).

1. Hand the two folders to that user:

   ```bash
   sudo chown -R 2147000001:2147000001 /mnt/tank/iagon/iagon-rust-app /mnt/tank/iagon/iagon-storage
   ```

2. Let it pass through the parent dataset. Go to **Datasets**, select `iagon`,
   click **Edit** on the **Permissions** card, then **Add Item**:
   - **Who:** User, `truenas_container_unpriv_root`
   - **Permissions:** Traverse (NFSv4 ACL) or Execute (POSIX ACL)
   - **Flags:** No Inherit
   - Leave **Apply permissions recursively** unchecked, then save.

   Traverse lets the container reach the two folders without being able to list
   or read anything else in the dataset.

> If `iagon-rust-app` and `iagon-storage` are separate datasets rather than
> folders, skip step 2.2. In section 3, add each one as its own disk (destination
> `/opt/iagon` and `/mnt/iagon-storage`) and skip section 4.

## 3. Create the container

Go to **Containers**, then **Create New Container**:

| Setting | Value |
| --- | --- |
| Name | `iagon-node` |
| Image | **Browse Catalog**, then Debian **trixie** |
| CPU Configuration | `2` |
| Memory Size | `1 GiB` (the node and helper use under 100 MB) |
| Disks | Source `/mnt/tank/iagon`, Destination `/mnt/iagon` |
| Proxies | none |
| Network | keep **Use default network settings** |

TrueNAS can only mount whole datasets. Adding a folder gives "Source must be a
dataset mountpoint", which is why the parent dataset is mounted and the folders
are mapped in section 4.

After creating it, select the container, click **Edit** and tick **Autostart**.

## 4. Map the folders inside the container

Select the container, open **Tools**, then **Shell**:

```bash
mkdir -p /opt/iagon /mnt/iagon-storage
printf '%s\n' '/mnt/iagon/iagon-rust-app /opt/iagon none bind 0 0' '/mnt/iagon/iagon-storage /mnt/iagon-storage none bind 0 0' >> /etc/fstab
systemctl daemon-reload && mount -a
chmod 755 /opt/iagon
```

Restart the container from the TrueNAS UI, open a new shell and check that both
mounts came back:

```bash
findmnt -l | grep iagon
```

Use bind mounts, not symlinks. The V3 node runs as its own non-root user, and the
helper sets file ownership without following symlinks.

## 5. Install V3 and pair the node

```bash
apt update && apt install -y curl ca-certificates
grep -niE 'storage|path' /opt/iagon/iagon-node/config.toml
curl -fsSL https://get.iagon.com/node | sh
```

- When the installer asks for the data folder, enter the storage path shown by
  the `grep`. With this image's layout, that is `/mnt/iagon-storage`.
- The installer finds the V2 node in `/opt/iagon/iagon-node` and takes it over. It
  keeps the capacity on record.
- It prints a pairing code that is valid for 24 hours. Treat it like a password.
  Enter it at <https://migrate-v3.iagon.com> with the wallet that owns the node.

Until you enter the code, the node log says
`node is not in an account yet, enter its code in the dashboard`. The node retries
at most once a minute, so give it a minute after pairing, then check:

```bash
iagon-helper --status
```

A working node shows:

```text
Node       running
Relay      online since ...
Classic    took over classic node <your V2 node ID>
```

V3 data goes into `iagon-v3-data` inside the storage folder. The V2 shard files
are left beside it.

## 6. Afterwards

- **Ports:** V3 needs no inbound ports. It only connects out to Iagon's relays on
  port 443. You can remove the old router port forward and the old app's port
  mapping.
- **Old app:** keep it stopped until V3 has run well past the cutoff, then delete
  it. Keep the V2 shard files until Iagon confirms they are no longer needed.
- **Backups:** snapshot both the Iagon dataset and the container's own dataset.
  The container dataset holds the helper's services and its stored credentials.
  On 25.10 it is `<pool>/.ix-virt/containers/iagon-node`:

  ```bash
  sudo zfs snapshot tank/.ix-virt/containers/iagon-node@v3-ok
  sudo zfs snapshot -r tank/iagon@v3-ok
  ```

- **TrueNAS upgrades:** containers created on 25.10 are migrated automatically at
  the first boot of TrueNAS 27. Take both snapshots before upgrading.
- **Capacity:** the node offers the capacity on record from V2. If that is close
  to your pool's free space, consider a quota on the dataset.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `Source must be a dataset mountpoint` when creating the container | You picked a folder. Mount the parent dataset (section 3). |
| `Operation not permitted` on `/opt/iagon` or `/mnt/iagon/...` | The Traverse entry from step 2.2 is missing. |
| `mount: ... permission denied` from `mount -a` | Same cause: the Traverse entry from step 2.2 is missing. |
| Files show as `nobody` / `nogroup` in the container | The `chown` in step 2.1 wasn't applied to that folder. |
| `node is not in an account yet` in the log | The node isn't paired yet. Enter the code at <https://migrate-v3.iagon.com>. |

Useful commands inside the container:

```bash
iagon-helper --status
systemctl --no-pager status 'iagon*'
journalctl -u iagon-node -n 50 --no-pager
```

## New node (no V2 to migrate)

The same container setup should work for a brand-new node, but this hasn't been
tested here. Create a dataset, set its owner to `truenas_container_unpriv_root`,
add it as the container's disk at `/mnt/iagon-data`, then install with that
folder and pair the node in Iagon's dashboard:

```bash
apt update && apt install -y curl ca-certificates
curl -fsSL https://get.iagon.com/node | sh -s -- --data /mnt/iagon-data
```
