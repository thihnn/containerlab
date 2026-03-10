#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$ROOT_DIR/lab"
TOPO="$LAB_DIR/topo.clab.yml"
LAB_PREFIX="clab-xai-lab10"

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

DOCKER="docker"
if ! docker ps >/dev/null 2>&1; then
  DOCKER="sudo docker"
fi

echo "[1/5] Preflight..."
need_cmd docker || { echo "ERROR: docker not found"; exit 1; }
need_cmd containerlab || { echo "ERROR: containerlab not found"; exit 1; }
[ -f "$TOPO" ] || { echo "ERROR: topology not found: $TOPO"; exit 1; }
if grep -q 'kind: vyosnetworks_vyos' "$TOPO"; then
  need_cmd qemu-system-x86_64 || { echo "ERROR: qemu-system-x86_64 not found (required for VyOS VM nodes)"; exit 1; }
  $DOCKER image inspect vyos:2026.02 >/dev/null 2>&1 || {
    echo "ERROR: VyOS image vyos:2026.02 not found"
    echo "Build it with: ./build-vyos-image.sh /path/to/vyos-2026.02-generic-amd64.iso"
    exit 1
  }
fi

echo "[2/5] Ensure Docker network lab-mgmt (172.3.4.0/24)..."
$DOCKER network inspect lab-mgmt >/dev/null 2>&1 \
  || $DOCKER network create --driver bridge --subnet 172.3.4.0/24 lab-mgmt >/dev/null

echo "[3/5] Build local images..."
chmod +x "$ROOT_DIR/build-images.sh"
"$ROOT_DIR/build-images.sh" >/dev/null

echo "[4/5] Deploy containerlab topology..."
cd "$LAB_DIR"
if [ "${RECREATE:-0}" = "1" ]; then
  echo "RECREATE=1 set: destroying lab first..."
  "${ROOT_DIR}/down.sh"
fi

if sudo containerlab inspect -t "$TOPO" >/dev/null 2>&1; then
  echo "Lab already exists; skipping deploy. (Set RECREATE=1 to rebuild.)"
else
  sudo containerlab deploy -t "$TOPO"
fi

echo "[5/5] Configure host LAN interfaces..."
for h in h1 h2 h3 h4 h5; do
  # run host-init without allocating a TTY; ignore failures but warn
  if ! sudo docker exec "$LAB_PREFIX-$h" bash -lc "bash /host-init/${h}.sh" >/dev/null 2>&1; then
    echo "WARNING: host-init script failed for $h (continuing)"
  fi
done
for i in $(seq 1 30); do
  if sudo docker exec "$LAB_PREFIX-r1" bash -lc "vtysh -c 'show ip ospf neighbor'" 2>/dev/null | grep -qE '^[0-9]'; then
    break
  fi
  sleep 1
done

echo "Waiting for OSPF route 11.4.5.0/24 on r1 (max ~30s)..."
for i in $(seq 1 30); do
  if sudo docker exec "$LAB_PREFIX-r1" bash -lc "vtysh -c 'show ip route 11.4.5.0/24'" 2>/dev/null | grep -qi "Known via \"ospf\""; then
    break
  fi
  sleep 1
done

echo "Waiting for redistributed branch-2 LAN 192.168.30.0/24 on r1 (max ~30s)..."
for i in $(seq 1 30); do
  if sudo docker exec "$LAB_PREFIX-r1" bash -lc "vtysh -c 'show ip route 192.168.30.0/24'" 2>/dev/null | grep -qi 'Known via'; then
    break
  fi
  sleep 1
done

echo "\n=== Quick Verify ==="
if need_cmd dig; then
  echo "DNS: r1.lab.local -> $(dig @172.3.4.53 r1.lab.local +short | tr -d '\n')"
else
  echo "DNS: SKIP (dig not installed)"
fi

if need_cmd ping; then
  ping -c 1 172.3.4.11 >/dev/null && echo "ICMP: ping 172.3.4.11 OK" || echo "ICMP: ping 172.3.4.11 FAIL"
  ping -c 1 172.3.4.31 >/dev/null && echo "ICMP: ping 172.3.4.31 (fw1) OK" || echo "ICMP: ping 172.3.4.31 (fw1) FAIL"
  ping -c 1 172.3.4.32 >/dev/null && echo "ICMP: ping 172.3.4.32 (fw2) OK" || echo "ICMP: ping 172.3.4.32 (fw2) FAIL"
else
  echo "ICMP: SKIP (ping not installed)"
fi

if need_cmd snmpwalk; then
  snmpwalk -v2c -c public 172.3.4.21 1.3.6.1.2.1.1.1.0 >/dev/null \
    && echo "SNMP: h1 sysDescr OK" \
    || echo "SNMP: h1 sysDescr FAIL"
else
  echo "SNMP: SKIP (snmpwalk not installed)"
fi

# Underlay reachability from HQ LAN to branch-3 host
echo -n "Routing: h1 -> h5 (11.4.5.11) ... "
ok=0
for i in $(seq 1 20); do
  if sudo docker exec "$LAB_PREFIX-h1" bash -lc "ping -c 1 -W 1 11.4.5.11" >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 1
done

if [ "$ok" = "1" ]; then
  echo "OK"
else
  echo "FAIL (try again in a few seconds or run: sudo docker exec $LAB_PREFIX-r1 vtysh -c 'show ip ospf neighbor')"
fi

# Overlay VPN reachability from branch-2 LAN to HQ LAN
echo -n "VPN: h4 -> h1 (192.168.10.11) ... "
ok=0
for i in $(seq 1 40); do
  if sudo docker exec "$LAB_PREFIX-h4" bash -lc "ping -c 1 -W 1 192.168.10.11" >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 2
done

if [ "$ok" = "1" ]; then
  echo "OK"
else
  echo "FAIL (check fw1/fw2 boot state and run: ssh admin@172.3.4.31 'show vpn ipsec sa')"
fi

echo "\nLab is up. Inspect: sudo containerlab inspect -t $TOPO"
