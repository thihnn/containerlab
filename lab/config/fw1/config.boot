interfaces {
    ethernet eth0 {
        description "Management Interface"
    }
    ethernet eth1 {
        address "11.0.101.2/30"
        description "WAN-to-R1"
    }
    ethernet eth2 {
        address "192.168.10.1/24"
        description "HQ-LAN-A"
    }
    ethernet eth3 {
        address "192.168.20.1/24"
        description "HQ-LAN-B"
    }
    vti vti0 {
        address "10.255.0.1/30"
        description "VPN-to-FW2"
    }
    loopback lo {
    }
}
protocols {
    static {
        route 0.0.0.0/0 {
            next-hop 11.0.101.1 {
            }
        }
        route 11.0.0.0/8 {
            next-hop 11.0.101.1 {
            }
        }
        route 192.168.30.0/24 {
            next-hop 10.255.0.2 {
            }
        }
    }
}
service {
    ssh {
        listen-address "0.0.0.0"
    }
}
system {
    config-management {
        commit-revisions "100"
    }
    console {
        device ttyS0 {
            speed "115200"
        }
    }
    domain-name "lab.local"
    host-name "fw1"
    login {
        user admin {
            authentication {
                plaintext-password "admin"
            }
        }
    }
    name-server "172.3.4.53"
    syslog {
        global {
            facility all {
                level "info"
            }
            facility local7 {
                level "debug"
            }
        }
    }
}
vpn {
    ipsec {
        authentication {
            psk HQ-BR2-PSK {
                id "11.0.101.2"
                id "11.0.132.2"
                secret "xai-lab-vpn"
            }
        }
        esp-group HQ-BR2-ESP {
            lifetime "3600"
            mode "tunnel"
            pfs "enable"
            proposal 10 {
                encryption "aes256"
                hash "sha256"
            }
        }
        ike-group HQ-BR2-IKE {
            close-action "start"
            dead-peer-detection {
                action "restart"
                interval "30"
                timeout "120"
            }
            key-exchange "ikev2"
            lifetime "28800"
            proposal 10 {
                dh-group "14"
                encryption "aes256"
                hash "sha256"
                prf "prfsha256"
            }
        }
        interface "eth1"
        options {
            disable-route-autoinstall
        }
        site-to-site {
            peer fw2 {
                authentication {
                    local-id "11.0.101.2"
                    mode "pre-shared-secret"
                    remote-id "11.0.132.2"
                }
                connection-type "initiate"
                default-esp-group "HQ-BR2-ESP"
                ike-group "HQ-BR2-IKE"
                local-address "11.0.101.2"
                remote-address "11.0.132.2"
                vti {
                    bind "vti0"
                }
            }
        }
    }
}

// Warning: Do not remove the following line.
//
vyos-config-version: "bgp@5:broadcast-relay@1:cluster@2:config-management@1:conntrack@5:conntrack-sync@2:container@2:dhcp-relay@2:dhcp-server@11:dhcpv6-server@5:dns-dynamic@4:dns-forwarding@4:firewall@16:flow-accounting@1:https@6:ids@1:interfaces@33:ipoe-server@4:ipsec@13:isis@3:l2tp@9:lldp@2:mdns@1:monitoring@1:nat@8:nat66@3:nat64@3:ntp@3:openconnect@3:openvpn@4:ospf@2:pim@1:policy@8:pppoe-server@11:pptp@5:qos@2:quagga@11:reverse-proxy@1:rip@1:rpki@2:salt@1:snmp@3:ssh@2:sstp@6:system@27:vrf@3:vrrp@4:vyos-accel-ppp@2:wanloadbalance@3:webproxy@2"
// Release version: 2026.02