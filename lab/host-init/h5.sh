#!/usr/bin/env bash
set -e
ip addr flush dev eth1 || true
ip addr add 11.4.5.11/24 dev eth1
ip link set eth1 up
ip route replace default via 11.4.5.1
echo "Configured h5 eth1=11.4.5.11/24 gw=11.4.5.1"
