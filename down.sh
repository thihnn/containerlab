#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$ROOT_DIR/lab"
TOPO="$LAB_DIR/topo.clab.yml"

LAB_NAME="xai-lab10"
LAB_PREFIX="clab-xai-lab10"

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

need_cmd containerlab || { echo "ERROR: containerlab not found"; exit 1; }
need_cmd docker || { echo "ERROR: docker not found"; exit 1; }

# Prefer docker without sudo when available, fallback to sudo docker.
DOCKER="docker"
if ! docker ps >/dev/null 2>&1; then
  DOCKER="sudo docker"
fi

CLAB_TIMEOUT="${CLAB_TIMEOUT:-45s}"

TOPO_EXISTS=0
if [ -f "$TOPO" ]; then
  TOPO_EXISTS=1
else
  echo "WARNING: topology file not found at: $TOPO"
  echo "Proceeding with best-effort destroy attempts (no -t)"
fi

cd "$LAB_DIR" || true

docker_lab_cleanup() {
  echo "Hard cleanup via Docker labels (lab=$LAB_NAME)..."

  # Remove all containers that belong to the lab (even if containerlab metadata is stale)
  local ids
  ids="$($DOCKER ps -a --filter "label=containerlab=${LAB_NAME}" --format '{{.ID}}' || true)"
  if [ -n "$ids" ]; then
    echo "Removing lab containers..."
    # shellcheck disable=SC2086
    $DOCKER rm -f $ids >/dev/null 2>&1 || true
  fi

  # Also remove any containers with the name prefix (defensive)
  ids="$($DOCKER ps -a --filter "name=^/${LAB_PREFIX}-" --format '{{.ID}}' || true)"
  if [ -n "$ids" ]; then
    echo "Removing containers by name prefix..."
    # shellcheck disable=SC2086
    $DOCKER rm -f $ids >/dev/null 2>&1 || true
  fi

  # Remove lab networks that containerlab would normally cleanup.
  local nets
  nets="$($DOCKER network ls --filter "label=containerlab=${LAB_NAME}" --format '{{.ID}}' || true)"
  if [ -n "$nets" ]; then
    echo "Removing lab docker networks (label containerlab=${LAB_NAME})..."
    # shellcheck disable=SC2086
    $DOCKER network rm $nets >/dev/null 2>&1 || true
  fi
}

clab_destroy_topo_best_effort() {
  if [ "$TOPO_EXISTS" != "1" ]; then
    return 0
  fi

  echo "Destroying lab via containerlab (topology file) with timeout=${CLAB_TIMEOUT}..."
  if command -v timeout >/dev/null 2>&1; then
    timeout "$CLAB_TIMEOUT" sudo containerlab destroy -t "$TOPO" --cleanup 2>&1 | tee /tmp/containerlab-destroy.log || true
  else
    sudo containerlab destroy -t "$TOPO" --cleanup 2>&1 | tee /tmp/containerlab-destroy.log || true
  fi
}

clab_destroy_name_best_effort() {
  echo "Destroying lab via containerlab (by name) with timeout=${CLAB_TIMEOUT}..."
  if command -v timeout >/dev/null 2>&1; then
    timeout "$CLAB_TIMEOUT" sudo containerlab destroy --name "$LAB_NAME" --cleanup 2>&1 | tee -a /tmp/containerlab-destroy.log || true
  else
    sudo containerlab destroy --name "$LAB_NAME" --cleanup 2>&1 | tee -a /tmp/containerlab-destroy.log || true
  fi
}

# Best-effort containerlab destroy (may hang or fail when metadata points to old topology path)
clab_destroy_topo_best_effort
clab_destroy_name_best_effort

# Always do safe Docker cleanup as the final source of truth.
docker_lab_cleanup

# Optional explicit hard cleanup even if destroy didn't error
if [ "${HARD_CLEAN:-0}" = "1" ]; then
  docker_lab_cleanup
fi

# Verify lab containers are gone
if $DOCKER ps -a --filter "label=containerlab=${LAB_NAME}" --format '{{.ID}}' | grep -qE '.'; then
  echo "ERROR: lab containers still exist after cleanup."
  $DOCKER ps -a --filter "label=containerlab=${LAB_NAME}" --format '{{.Names}}' | sed -n '1,40p' || true
  exit 1
fi

echo "Lab destroyed (containers removed)."

# Optional hard cleanup: remove the clab working directory if requested
if [ "${FORCE_CLEAN:-0}" = "1" ]; then
  echo "FORCE_CLEAN=1 set: removing clab working dir(s) under $LAB_DIR..."
  sudo rm -rf "$LAB_DIR/clab-*" || true
fi

if [ "${CLEAN_NETWORK:-0}" = "1" ]; then
  echo "CLEAN_NETWORK=1 set: removing docker network lab-mgmt (if exists)..."
  $DOCKER network rm lab-mgmt >/dev/null 2>&1 || true
fi

if [ "${CLEAN_IMAGES:-0}" = "1" ]; then
  echo "CLEAN_IMAGES=1 set: removing local lab images..."
  $DOCKER image rm -f ubuntu-frr-sshd:latest ubuntu-host-sshd-http-snmp:latest vyos:2026.02 >/dev/null 2>&1 || true
fi

echo "Done."
