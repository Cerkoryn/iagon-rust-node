# Iagon Rust Node Docker Image (legacy V2, unsupported)

> [!WARNING]
> This image runs Iagon's V2 node, which Iagon retires at Cardano epoch 673
> (2026-12-10 21:44 UTC). It is no longer maintained and cannot run V3. See the
> [V3 guide for TrueNAS SCALE](../README.md). This page is kept for reference.

Container image for running the Iagon Rust storage node in Docker and TrueNAS Apps.

This image replaces the legacy `iag-cli-linux` wrapper with Iagon's current `iagon-node` CLI. It is designed for a careful migration from an existing legacy node while keeping the existing storage and port paths stable.

The image includes minimal OpenRC compatibility shims because the Iagon CLI checks for a Linux service manager during registration/status operations, even when the node is intended to run in the foreground inside Docker.

## Image

```text
ghcr.io/cerkoryn/iagon-rust-node:0.1.1
```

Image tags are container release versions, not Iagon binary versions. This image currently bundles:

```text
iagon-node 2.0.9
```

Use a pinned image tag for node infrastructure after testing. The `latest` tag is published for convenience, but TrueNAS deployments should prefer a known-good pinned tag for repeatable rollback.

## Runtime Paths

| Purpose | Container path |
| --- | --- |
| Rust node app/config state | `/opt/iagon` |
| Migrated Rust config and identity | `/opt/iagon/iagon-node` |
| Legacy config import path | `/root/iagon-node` |
| Storage shard data | `/mnt/iagon-storage` |
| Optional backup mount | `/mnt/backup` |
| Node port | `1024/tcp` |

## Modes

Set `IAGON_MODE` to choose what the container does.

| Mode | Behavior |
| --- | --- |
| `start` | Starts the node in the foreground. This is the normal runtime mode. |
| `register-legacy` | Converts an existing legacy config mounted at `/root/iagon-node`. |
| `register-auth-key` | Migrates an existing node using `IAGON_AUTH_KEY` and stores data in `/mnt/iagon-storage`. |
| `register-new` | Registers a new node and stores data in `/mnt/iagon-storage`. |
| `info` | Runs `iagon-node info`. The service-status field is not authoritative in this container. |
| `version` | Prints `iagon-node --version`. |
| `benchmark` | Runs `iagon-node benchmark`. |
| `shell` | Opens `/bin/bash`. |

Command arguments may also be used as a mode override, for example:

```bash
docker run --rm ghcr.io/cerkoryn/iagon-rust-node:0.1.0 version
```

Keep `IAGON_CONFIG_DIR=/opt/iagon/iagon-node` for normal `start` and `info` usage. The Rust CLI does not expose a `--data-dir` flag for those commands, so the container refuses non-default config paths in those modes.

## Environment Variables

| Variable | Default | Notes |
| --- | --- | --- |
| `IAGON_MODE` | `start` | Container operation mode. |
| `IAGON_LOG_LEVEL` | `info` | Passed to `iagon-node --log`. Valid values are `error`, `warn` and `info`; anything else stops the node from starting. |
| `IAGON_CONFIG_DIR` | `/opt/iagon/iagon-node` | Keep this default for normal runtime. |
| `IAGON_LEGACY_CONFIG_DIR` | `/root/iagon-node` | Used only by `register-legacy` as the import source. |
| `IAGON_STORAGE_PATH` | `/mnt/iagon-storage` | Used by auth-key and new-node registration modes. |
| `IAGON_AUTO_YES` | `0` | Set to `1` to pass `--yes` to registration commands. |
| `IAGON_AUTH_KEY` | unset | Required only for `register-auth-key`. |

## Service Status in Containers

Do not run `iagon-node service install`, `iagon-node service start`, or `iagon-node service stop` in this image. Those commands are for host OS service managers such as systemd or OpenRC. In Docker and TrueNAS, the container runtime is the service manager and `iagon-node start` is the foreground process.

`iagon-node info` may show `Service Status: Stopped` even while the node is running correctly. That field reflects OS service-manager state, not Docker foreground-process state. Verify container runtime health with:

```bash
docker ps --filter name=iagon-rust
docker logs ix-iagon-rust-iagon-rust-1
docker exec -it ix-iagon-rust-iagon-rust-1 ps aux | grep '[i]agon-node'
```

Healthy runtime signs include the container being `Up`, a running `iagon-node start --log info` process, logs containing `Startup signal sent successfully. is_active=true`, and port `1024/tcp` listening on the host.

## TrueNAS Legacy Migration

Do not run the legacy node and Rust node at the same time.

Recommended mounts for the first Rust app:

```text
/mnt/Business/Crypto/Iagon/iagon-rust-app    -> /opt/iagon
/mnt/Business/Crypto/Iagon/iagon-rust-config -> /root/iagon-node
/mnt/Business/Crypto/Iagon/iagon-storage     -> /mnt/iagon-storage
/mnt/Business/Crypto/Iagon/backup            -> /mnt/backup
```

The `/root/iagon-node` mount is the copied legacy config. The Rust CLI migrates that into `/opt/iagon/iagon-node`, so `/opt/iagon` must be mounted before running `register-legacy`.

Recommended one-time conversion settings:

```text
Image: ghcr.io/cerkoryn/iagon-rust-node:0.1.0
IAGON_MODE=register-legacy
IAGON_AUTO_YES=1
Restart policy: not "Unless Stopped" during registration
```

After registration completes, switch the same TrueNAS app to:

```text
IAGON_MODE=start
IAGON_AUTO_YES=0
Restart policy: Unless Stopped
Host port: 1024
Container port: 1024
Protocol: TCP
```

Keep the `/opt/iagon` and `/mnt/iagon-storage` mounts for normal runtime. The legacy `/root/iagon-node` import mount can remain in place, but it is no longer the active Rust config after migration.

Verify logs and the Iagon dashboard before deleting the old app definition or old backups.

## Local Docker Examples

Register a copied legacy config:

```bash
docker run --rm -it \
  -e IAGON_MODE=register-legacy \
  -e IAGON_AUTO_YES=1 \
  -v /path/to/iagon-rust-app:/opt/iagon \
  -v /path/to/iagon-rust-config:/root/iagon-node \
  -v /path/to/iagon-storage:/mnt/iagon-storage \
  ghcr.io/cerkoryn/iagon-rust-node:0.1.0
```

Start the node:

```bash
docker run -d \
  --name iagon-rust-node \
  -p 1024:1024/tcp \
  -e IAGON_MODE=start \
  -v /path/to/iagon-rust-app:/opt/iagon \
  -v /path/to/iagon-storage:/mnt/iagon-storage \
  ghcr.io/cerkoryn/iagon-rust-node:0.1.0
```

Run the version check:

```bash
docker run --rm \
  -v /path/to/iagon-rust-app:/opt/iagon \
  -v /path/to/iagon-storage:/mnt/iagon-storage \
  ghcr.io/cerkoryn/iagon-rust-node:0.1.0 version
```

## Build

```bash
docker build \
  --build-arg IMAGE_VERSION=0.1.0 \
  --build-arg IAGON_NODE_VERSION=2.0.4 \
  -t ghcr.io/cerkoryn/iagon-rust-node:0.1.0 .
```

The build verifies that the installed CLI reports:

```text
iagon-node 2.0.4
```

After building, run a local smoke test:

```bash
docker run --rm ghcr.io/cerkoryn/iagon-rust-node:0.1.0 version
```

This should print `iagon-node 2.0.4`.

Check the OpenRC compatibility shim used by the Iagon CLI service-manager detection:

```bash
docker run --rm ghcr.io/cerkoryn/iagon-rust-node:0.1.0 shell -lc "test -f /run/openrc/softlevel && rc-service iagon-node status || true"
```

This should print `* status: stopped`, not `Only systemd and openrc are supported on Linux`. This validates the minimal compatibility shim only; it is not a runtime health check.

Check the registration mode guardrail:

```bash
docker run --rm ghcr.io/cerkoryn/iagon-rust-node:0.1.0 start
```

With no config mounted, this should fail with a clear message telling you to run registration first.

## Publishing

The GitHub Actions workflow publishes to GitHub Container Registry:

```text
ghcr.io/cerkoryn/iagon-rust-node
```

Published tags:

```text
latest
0.1.0
sha-<git-sha>
```

Create release tags with the container image version, for example `v0.1.0`. The workflow uses that tag for the image tag and OCI image version label while keeping `IAGON_NODE_VERSION` as the bundled binary version check.
