# Network Lab (containerlab) — /lab

Purpose: lightweight network lab for Ops discovery, monitoring, SSH terminal flows, and site-to-site VPN testing.

Quick facts
- Topology: 4 x FRR routers + 2 x VyOS firewalls + 5 x Ubuntu hosts + 1 x dnsmasq DNS
- Underlay: star topology with R1 as HQ router and R2/R3/R4 as branch routers
- Overlay: IPsec VTI VPN between FW1 (HQ) and FW2 (Branch 2)
- Mgmt network: 172.3.4.0/24 (lab-mgmt)
- Location: /home/xsi/xai/lab

Logical design
- R1 is the HQ router and OSPF hub.
- R2 is Branch 1 router with host h3 behind it.
- R3 is Branch 2 router; FW2 sits behind it and protects h4.
- R4 is Branch 3 router with host h5 behind it.
- FW1 sits behind R1 and protects the HQ LANs for h1 and h2.
- FW1 and FW2 build a route-based IPsec tunnel over the routed underlay.

Node inventory
- Routers: r1, r2, r3, r4
- Firewalls: fw1, fw2
- Hosts: h1, h2, h3, h4, h5
- DNS: dns1

Credentials
- FRR routers and Ubuntu hosts: lab / lab
- VyOS firewalls: admin / admin

Prerequisites
- Docker Engine
- containerlab (v0.73 tested)
- qemu-system-x86_64
- /dev/kvm available for VM-based VyOS nodes
- sudo or root for deploy/destruct
- Optional verification tools: dig, ping, snmpwalk, nmap
- To build VyOS image from ISO: bsdtar and sqfs2tar

> **Note:** this repository uses Git LFS to store the VyOS ISO and other large binaries. Make sure you have `git-lfs` installed and run `git lfs install` after cloning.

Images
- Local images built by the repo:
  - ubuntu-frr-sshd:latest
  - ubuntu-host-sshd-http-snmp:latest
- External image required for firewall nodes:
  - vyos:2026.02

Build VyOS image
1. Obtain a VyOS 2026.02 ISO.
2. Build the container image:

```bash
cd /home/xsi/xai/lab
./build-vyos-image.sh /path/to/vyos-2026.02-generic-amd64.iso
```

One-click scripts
- ./up.sh
  - Builds local FRR/host images
  - Checks qemu + VyOS image preconditions
  - Deploys the lab
  - Runs host-init scripts
  - Verifies OSPF, DNS, SNMP, underlay reachability, and HQ<->Branch2 VPN reachability
- RECREATE=1 ./up.sh
  - Forces teardown and redeploy
- ./down.sh
  - Destroys the lab
- CLEAN_NETWORK=1 ./down.sh
  - Removes docker network lab-mgmt
- CLEAN_IMAGES=1 ./down.sh
  - Removes local FRR/host/VyOS images referenced by the lab
- ./enable-host-lab-dns.sh
  - Routes lab.local queries to dns1 without changing internet DNS globally
- ./disable-host-lab-dns.sh
  - Reverts the host DNS changes

Files of interest
- lab/topo.clab.yml — topology definition
- lab/config/r1..r4/frr.conf — FRR configs
- lab/config/fw1/config.boot — HQ VyOS firewall config
- lab/config/fw2/config.boot — Branch 2 VyOS firewall config
- lab/host-init/h1..h5.sh — host addressing helpers
- lab/dnsmasq/records.conf — forward and reverse records
- ip-plan.json — structured IP plan
- build-vyos-image.sh — helper to build vyos:2026.02 from ISO
- RUNBOOK.md — use cases for routing, firewall policy, and site-to-site VPN

Addressing summary
- Mgmt:
  - r1 172.3.4.11
  - r2 172.3.4.12
  - r3 172.3.4.13
  - r4 172.3.4.14
  - h1 172.3.4.21
  - h2 172.3.4.22
  - h3 172.3.4.23
  - h4 172.3.4.24
  - h5 172.3.4.25
  - fw1 172.3.4.31
  - fw2 172.3.4.32
  - dns1 172.3.4.53
- OSPF underlay:
  - r1-r2: 11.0.12.0/30
  - r1-r3: 11.0.13.0/30
  - r1-r4: 11.0.14.0/30
- Firewall outside links:
  - r1-fw1: 11.0.101.0/30
  - r3-fw2: 11.0.132.0/30
- User LANs:
  - h1: 192.168.10.0/24 via fw1
  - h2: 192.168.20.0/24 via fw1
  - h3: 11.2.3.0/24 via r2
  - h4: 192.168.30.0/24 via fw2
  - h5: 11.4.5.0/24 via r4
- VPN VTI:
  - fw1-fw2: 10.255.0.0/30

Quick start
```bash
cd /home/xsi/xai/lab
./build-vyos-image.sh /path/to/vyos-2026.02-generic-amd64.iso
RECREATE=1 ./up.sh
```

Or use the provided stream URL directly after downloading it locally:

```bash
curl -L https://community-downloads.vyos.dev/stream/2026.02/vyos-2026.02-generic-amd64.iso -o /home/xsi/xai/lab/images/vyos-2026.02-generic-amd64.iso
./build-vyos-image.sh /home/xsi/xai/lab/images/vyos-2026.02-generic-amd64.iso
```

Quick manual checks
- Inspect lab:

```bash
sudo containerlab inspect -t /home/xsi/xai/lab/lab/topo.clab.yml
```

- OSPF neighbors on the HQ router:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip ospf neighbor"
```

- Branch 2 LAN redistributed into OSPF:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route 192.168.30.0/24"
```

- DNS forward and reverse:

```bash
dig @172.3.4.53 fw1.lab.local +short
dig @172.3.4.53 -x 172.3.4.31 +short
```

- SNMP on host h1:

```bash
snmpwalk -v2c -c public 172.3.4.21 1.3.6.1.2.1.1
```

- Underlay reachability from HQ LAN to Branch 3:

```bash
sudo docker exec clab-xai-lab10-h1 ping -c 2 11.4.5.11
```

- VPN reachability from Branch 2 to HQ:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
```

- VPN status on VyOS:

```bash
ssh admin@172.3.4.31 'show vpn ipsec sa'
ssh admin@172.3.4.32 'show vpn ipsec sa'
```

SSH access
- Routers and hosts:

```bash
ssh lab@clab-xai-lab10-r1
ssh lab@clab-xai-lab10-h1
```

- Run FRR CLI from SSH:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route"
```

- VyOS firewalls:

```bash
ssh admin@172.3.4.31
ssh admin@172.3.4.32
```

Notes
- VyOS nodes are VM-based and boot slower than FRR/Ubuntu containers.
- The lab preflight now fails fast if qemu-system-x86_64 or vyos:2026.02 is missing.
- h1/h2 and h4 are now behind firewalls, so their default gateways are FW1/FW2 rather than FRR routers.
- The old ring topology no longer exists; R1 is now the only OSPF hub.

Host DNS
- Enable:

```bash
sudo ./enable-host-lab-dns.sh
```

- Verify:

```bash
resolvectl query fw1.lab.local
ping -c 1 fw1.lab.local
```

- Disable:

```bash
sudo ./disable-host-lab-dns.sh
```

Troubleshooting
- If up.sh stops in preflight, install qemu-system-x86_64 and build vyos:2026.02 first.
- If VyOS boots but VPN is down, check:

```bash
ssh admin@172.3.4.31 'show vpn ike sa'
ssh admin@172.3.4.31 'show vpn ipsec sa'
ssh admin@172.3.4.32 'show vpn ipsec sa'
```

- If OSPF is down, verify the HQ star from r1:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip ospf neighbor"
```

- If containerlab metadata is stale, run:

```bash
RECREATE=1 ./up.sh
```
