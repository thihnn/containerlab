#!/usr/bin/env bash
set -euo pipefail

# Enable per-link DNS so the host resolves *.lab.local via the lab dnsmasq
# This uses systemd-resolved's per-link DNS settings and does NOT change global
# internet resolver behavior.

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

DNS_SERVER="172.3.4.53"
DOMAIN="~lab.local"  # tilde = routing-only domain, won't affect global resolver

echo "Setting DNS $DNS_SERVER and domain $DOMAIN on link $BRIDGE"
sudo resolvectl dns "$BRIDGE" "$DNS_SERVER"
sudo resolvectl domain "$BRIDGE" "$DOMAIN"

echo "Done. Verify with:"
echo "  resolvectl status $BRIDGE"
echo "  resolvectl query r1.lab.local"
echo "To revert, run: sudo ./disable-host-lab-dns.sh"
