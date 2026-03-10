#!/usr/bin/env bash
set -euo pipefail

# Try to get bridge name from network options; fall back to generated bridge name using network ID
BRIDGE=$(sudo docker network inspect lab-mgmt --format '{{index .Options "com.docker.network.bridge.name"}}' 2>/dev/null || true)
if [ -z "$BRIDGE" ]; then
  NETID=$(sudo docker network inspect -f '{{.ID}}' lab-mgmt 2>/dev/null || true)
  if [ -n "$NETID" ]; then
    BRIDGE="br-${NETID:0:12}"
    echo "Note: network lab-mgmt has no Options.bridge; using generated bridge name $BRIDGE"
  else
    echo "ERROR: cannot find lab-mgmt docker network. Is the lab running?"
    exit 1
  fi
fi

if ! command -v resolvectl >/dev/null 2>&1; then
  echo "ERROR: resolvectl not found. This script requires systemd-resolved (resolvectl)."
  exit 1
fi

# Revert changes applied to the link; resolvectl revert restores previous settings
if resolvectl revert "$BRIDGE" >/dev/null 2>&1; then
  echo "Reverted per-link DNS settings on $BRIDGE"
else
  echo "resolvectl revert not available or failed. Attempting to clear DNS and domain entries..."
  sudo resolvectl dns "$BRIDGE" ""
  sudo resolvectl domain "$BRIDGE" "~."
  echo "Cleared per-link DNS/domain for $BRIDGE"
fi

echo "Done. Verify with: resolvectl status $BRIDGE"
