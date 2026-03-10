#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Building ubuntu-frr-sshd:latest..."
docker build -t ubuntu-frr-sshd:latest "$ROOT_DIR/images/ubuntu-frr-sshd"

echo "Building ubuntu-host-sshd-http-snmp:latest..."
docker build -t ubuntu-host-sshd-http-snmp:latest "$ROOT_DIR/images/ubuntu-host-sshd-http-snmp"

if docker image inspect vyos:2026.02 >/dev/null 2>&1; then
	echo "Found external VyOS image: vyos:2026.02"
else
	echo "VyOS image missing: vyos:2026.02"
	echo "Build it first with: ./build-vyos-image.sh /path/to/vyos-2026.02-generic-amd64.iso"
fi

echo "Done. Images:" 
docker images --format 'table {{.Repository}}:{{.Tag}}\t{{.Size}}' | grep -E 'ubuntu-(frr-sshd|host-sshd-http-snmp)|vyos:2026.02' || true
