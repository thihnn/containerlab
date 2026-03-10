#!/usr/bin/env bash
set -euo pipefail

# Best-effort: enable forwarding (requires capability; ignore failure)
sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

# Ensure FRR runtime dirs exist and are writable by FRR
mkdir -p /run/frr /var/log/frr
chown -R frr:frr /run/frr /var/log/frr || true

# If config is provided via bind mount, copy it into /etc/frr.
# This avoids permission/ownership issues with bind-mounted files.
if [ -d /lab-config ]; then
  if [ -f /lab-config/daemons ]; then
    cp -f /lab-config/daemons /etc/frr/daemons
  fi
  if [ -f /lab-config/frr.conf ]; then
    cp -f /lab-config/frr.conf /etc/frr/frr.conf
  fi
fi

# Ensure FRR config permissions
chown -R frr:frr /etc/frr || true
chmod 755 /etc/frr || true
chmod 640 /etc/frr/daemons /etc/frr/frr.conf 2>/dev/null || true
chown root:frrvty /etc/frr/vtysh.conf 2>/dev/null || true
chmod 640 /etc/frr/vtysh.conf 2>/dev/null || true

# Start FRR daemons (Ubuntu package provides frrinit.sh)
if [ -x /usr/lib/frr/frrinit.sh ]; then
  /usr/lib/frr/frrinit.sh start || true
elif [ -x /etc/init.d/frr ]; then
  /etc/init.d/frr start || true
fi

# Start SSHD in foreground
exec /usr/sbin/sshd -D -e
