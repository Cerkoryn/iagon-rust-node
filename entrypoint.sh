#!/usr/bin/env bash
set -euo pipefail

MODE="${IAGON_MODE:-start}"
LOG_LEVEL="${IAGON_LOG_LEVEL:-info}"
CONFIG_DIR="${IAGON_CONFIG_DIR:-/opt/iagon/iagon-node}"
LEGACY_CONFIG_DIR="${IAGON_LEGACY_CONFIG_DIR:-/root/iagon-node}"
STORAGE_PATH="${IAGON_STORAGE_PATH:-/mnt/iagon-storage}"
DEFAULT_CONFIG_DIR="/opt/iagon/iagon-node"

if [ "$#" -gt 0 ]; then
  MODE="$1"
  shift
fi

log_args=(--log "$LOG_LEVEL")
yes_args=()
if [ "${IAGON_AUTO_YES:-0}" = "1" ]; then
  yes_args=(--yes)
fi

mkdir -p "$LEGACY_CONFIG_DIR" "$STORAGE_PATH" /mnt/backup
mkdir -p /run/openrc
touch /run/openrc/softlevel

require_default_config_dir() {
  if [ "$CONFIG_DIR" != "$DEFAULT_CONFIG_DIR" ]; then
    echo "IAGON_CONFIG_DIR must be $DEFAULT_CONFIG_DIR for $MODE mode because iagon-node $MODE does not support --data-dir." >&2
    exit 64
  fi
}

case "$MODE" in
  start)
    require_default_config_dir
    if [ ! -d "$CONFIG_DIR" ] || [ -z "$(ls -A "$CONFIG_DIR" 2>/dev/null)" ]; then
      echo "No node config found in $CONFIG_DIR. Run IAGON_MODE=register-legacy or register-auth-key first." >&2
      exit 64
    fi
    exec iagon-node start "${log_args[@]}" "$@"
    ;;
  register-legacy)
    if [ ! -d "$LEGACY_CONFIG_DIR" ] || [ -z "$(ls -A "$LEGACY_CONFIG_DIR" 2>/dev/null)" ]; then
      echo "No legacy node config found in $LEGACY_CONFIG_DIR." >&2
      exit 64
    fi
    exec iagon-node register --data-dir "$LEGACY_CONFIG_DIR" "${yes_args[@]}" "${log_args[@]}" "$@"
    ;;
  register-auth-key)
    if [ -z "${IAGON_AUTH_KEY:-}" ]; then
      echo "IAGON_AUTH_KEY is required for register-auth-key mode." >&2
      exit 64
    fi
    exec iagon-node register --auth-key "$IAGON_AUTH_KEY" --data-dir "$STORAGE_PATH" "${yes_args[@]}" "${log_args[@]}" "$@"
    ;;
  register-new)
    exec iagon-node register --data-dir "$STORAGE_PATH" "${yes_args[@]}" "${log_args[@]}" "$@"
    ;;
  info)
    require_default_config_dir
    exec iagon-node info "${log_args[@]}" "$@"
    ;;
  version)
    exec iagon-node --version
    ;;
  benchmark)
    exec iagon-node benchmark "${log_args[@]}" "$@"
    ;;
  shell)
    exec /bin/bash "$@"
    ;;
  *)
    echo "Unknown IAGON_MODE: $MODE" >&2
    exit 64
    ;;
esac
