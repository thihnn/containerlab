#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

usage() {
  echo "Usage: $0 /path/to/vyos-2026.02-generic-amd64.iso [image-tag]"
  echo "Example: $0 ~/Downloads/vyos-2026.02-generic-amd64.iso vyos:2026.02"
}

[ $# -ge 1 ] || { usage; exit 1; }

ISO_PATH="$1"
IMAGE_TAG="${2:-vyos:2026.02}"

[ -f "$ISO_PATH" ] || { echo "ERROR: ISO not found: $ISO_PATH"; exit 1; }
need_cmd docker || { echo "ERROR: docker not found"; exit 1; }
need_cmd bsdtar || { echo "ERROR: bsdtar not found (install libarchive-tools)"; exit 1; }
need_cmd sqfs2tar || { echo "ERROR: sqfs2tar not found (install squashfs-tools-ng)"; exit 1; }

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

echo "Extracting VyOS root filesystem from ISO..."
bsdtar -C "$WORK_DIR" -xf "$ISO_PATH" live/filesystem.squashfs
sqfs2tar "$WORK_DIR/live/filesystem.squashfs" > "$WORK_DIR/rootfs.tar"

cat > "$WORK_DIR/Dockerfile" <<'EOF'
FROM scratch

ADD rootfs.tar /

RUN for service in \
    getty.target \
    auditd.service \
    ; do systemctl mask "$service"; done \
    && systemctl disable kea-dhcp-ddns-server.service

HEALTHCHECK --start-period=10s CMD systemctl is-system-running

CMD ["/sbin/init"]
EOF

echo "Building $IMAGE_TAG ..."
docker build -t "$IMAGE_TAG" "$WORK_DIR"

echo "Built VyOS image: $IMAGE_TAG"
echo "Next step: RECREATE=1 ./up.sh"