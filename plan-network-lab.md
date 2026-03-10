# Plan: Star Topology + VyOS VPN Lab

Scope: refactor the existing containerlab lab from a 10-node FRR ring into a star-based routed underlay with firewall-protected user LANs and a site-to-site VPN overlay.

Objectives
- Make R1 the single HQ router and OSPF hub.
- Keep R2, R3, and R4 as branch routers.
- Insert FW1 as HQ firewall behind R1.
- Insert FW2 as Branch 2 firewall behind R3.
- Preserve DNS, SSH, SNMP, and host reachability testing.
- Add a realistic VPN test path from Branch 2 LAN to HQ LAN.

Resulting topology
- Underlay:
  - R1-R2
  - R1-R3
  - R1-R4
- HQ side:
  - R1-FW1
  - FW1-h1
  - FW1-h2
- Branch 1:
  - R2-h3
- Branch 2:
  - R3-FW2
  - FW2-h4
- Branch 3:
  - R4-h5
- Services:
  - dns1 on mgmt network

Why this design
- The star underlay makes HQ/branch pathing explicit and easier to reason about than the old ring.
- FW1 and FW2 create a clean VPN overlay test without forcing all branches behind firewalls.
- Branch 2 becomes the dedicated security/VPN branch while Branch 1 and Branch 3 remain simple routed sites.

Addressing model
- Mgmt subnet: 172.3.4.0/24
- OSPF p2p links:
  - 11.0.12.0/30 for R1-R2
  - 11.0.13.0/30 for R1-R3
  - 11.0.14.0/30 for R1-R4
- Firewall outside links:
  - 11.0.101.0/30 for R1-FW1
  - 11.0.132.0/30 for R3-FW2
- User LANs:
  - 192.168.10.0/24 for h1 behind FW1
  - 192.168.20.0/24 for h2 behind FW1
  - 11.2.3.0/24 for h3 behind R2
  - 192.168.30.0/24 for h4 behind FW2
  - 11.4.5.0/24 for h5 behind R4
- VPN VTI:
  - 10.255.0.0/30 between FW1 and FW2

Routing model
- FRR routers run OSPF only on the routed underlay and directly attached routed branch LANs.
- FW1 and FW2 do not participate in OSPF.
- R1 redistributes static routes for the HQ LANs behind FW1.
- R3 redistributes a static route for the Branch 2 LAN behind FW2.
- FW1 and FW2 use static routes plus route-based IPsec over a VTI.

Firewall/VPN model
- FW1 is the IPsec initiator.
- FW2 is the IPsec responder.
- The VPN uses IKEv2, AES256, SHA256, DH group 14, and a pre-shared key.
- HQ networks 192.168.10.0/24 and 192.168.20.0/24 reach Branch 2 network 192.168.30.0/24 through the VTI.

Deployment prerequisites
- Docker Engine
- containerlab
- qemu-system-x86_64
- /dev/kvm
- VyOS image built locally as vyos:2026.02

Build workflow
```bash
cd /home/xsi/xai/lab
./build-vyos-image.sh /path/to/vyos-2026.02-generic-amd64.iso
RECREATE=1 ./up.sh
```

Verification workflow
- OSPF underlay:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip ospf neighbor"
```

- HQ sees Branch 2 LAN through redistributed route:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route 192.168.30.0/24"
```

- HQ LAN reaches Branch 3 routed host:

```bash
sudo docker exec clab-xai-lab10-h1 ping -c 2 11.4.5.11
```

- Branch 2 reaches HQ through VPN:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
```

- VPN state:

```bash
ssh admin@172.3.4.31 'show vpn ike sa'
ssh admin@172.3.4.31 'show vpn ipsec sa'
ssh admin@172.3.4.32 'show vpn ipsec sa'
```

Files changed by this refactor
- lab/topo.clab.yml
- lab/config/r1..r4/frr.conf
- lab/config/fw1/config.boot
- lab/config/fw2/config.boot
- lab/host-init/h1..h5.sh
- lab/dnsmasq/records.conf
- ip-plan.json
- build-images.sh
- build-vyos-image.sh
- up.sh
- down.sh
- README.md

Operational notes
- The lab now has 12 nodes instead of 10.
- The VPN test path is specifically Branch 2 LAN to HQ LAN.
- Existing DNS helper scripts remain valid because the management subnet is unchanged.
