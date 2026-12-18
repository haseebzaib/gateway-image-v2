#!/bin/bash
set -euo pipefail

BASE_DIR="/opt/metacrust"
PERSISTENT_DIR="/persistent/metacrust"

install -d -m 0755 "${BASE_DIR}" "${BASE_DIR}/scripts" "${BASE_DIR}/gateway_core" "${BASE_DIR}/gateway_hub"
install -d -m 0755 "${PERSISTENT_DIR}"
install -d -m 0700 "${PERSISTENT_DIR}/secrets"
install -d -m 0700 "${PERSISTENT_DIR}/data" "${PERSISTENT_DIR}/data/edge_server"
install -d -m 0755 "${PERSISTENT_DIR}/config" "${PERSISTENT_DIR}/log" "${PERSISTENT_DIR}/state"
# Crash evidence (persistent journal + core dumps + diagnostics bundles).
# Created here too so a freshly mounted /persistent partition self-heals; the
# bind mounts pick them up from the next boot.
install -d -m 0755 "${PERSISTENT_DIR}/log/coredump"
install -d -m 0750 "${PERSISTENT_DIR}/log/diagnostics"
if getent group systemd-journal >/dev/null 2>&1; then
  install -d -m 2755 -o root -g systemd-journal "${PERSISTENT_DIR}/log/journal"
fi

ln -sfn "${PERSISTENT_DIR}/secrets" "${BASE_DIR}/secrets"
ln -sfn "${PERSISTENT_DIR}/data" "${BASE_DIR}/data"
ln -sfn "${PERSISTENT_DIR}/config" "${BASE_DIR}/config"
ln -sfn "${PERSISTENT_DIR}/log" "${BASE_DIR}/log"
ln -sfn "${PERSISTENT_DIR}/state" "${BASE_DIR}/state"

hub_env="${PERSISTENT_DIR}/secrets/gateway-hub.env"
if [ ! -f "${hub_env}" ]; then
  umask 077
  key="$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')"
  printf 'METACRUST_EDGE_DB_KEY=%s\n' "${key}" > "${hub_env}"
fi
chmod 0600 "${hub_env}"
