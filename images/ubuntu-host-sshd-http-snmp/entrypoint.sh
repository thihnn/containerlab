#!/usr/bin/env bash
set -euo pipefail

# Best-effort: enable forwarding (not required, but harmless)
sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

mkdir -p /var/lib/snmp /var/run

# Start SNMPD + HTTP in background, keep SSHD in foreground
snmpd -f -Lo -C -c /etc/snmp/snmpd.conf &
python3 -m http.server 80 --bind 0.0.0.0 >/dev/null 2>&1 &

exec /usr/sbin/sshd -D -e
