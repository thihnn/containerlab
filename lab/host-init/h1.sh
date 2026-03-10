#!/usr/bin/env bash
set -e
ip addr flush dev eth1 || true
ip addr add 192.168.10.11/24 dev eth1
ip link set eth1 up
ip route replace default via 192.168.10.1
echo "Configured h1 eth1=192.168.10.11/24 gw=192.168.10.1"
