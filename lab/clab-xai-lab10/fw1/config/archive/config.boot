interfaces {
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
    loopback lo {
    }
    vti vti0 {
        address "10.255.0.1/30"
        description "VPN-to-FW2"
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
    domain-name "lab.local"
    host-name "fw1"
    login {
        user admin {
            authentication {
                encrypted-password "$6$rounds=656000$DCRbvVVASk1vY3Tc$yp0Kl48n9WoaE.lgsiimvzh2cHtUImbx4Q24mEsV9ob2ZFkI4NqbjSc.5Z7c5L4enICO2Me.n9qCVs5K1OQcJ1"
                public-keys clab {
                    key "AAAAB3NzaC1yc2EAAAADAQABAAACAQCkATDx5UA8WjKx0YxGsA6q/5NKIUrx16xufj8SZtjei1G39zWVj9UVa1y+srnP486kiKD7LbpYPZF8t9PjPiqNmKRla/4ANsRuPLDPqO9lc2XVP4FmkXCHY6pF4OVat7r/UeWbJHrjTeKatsgxfX1T+wx9kVCEvbX5XF89Mv3wmjLCyKgRGZXjJyeuvqgEJXQkhP78TPy0M5zb3GG0to2Kkd1jovVoxnmAWewlBqPwIRUYdemxKW/y/DIr5pV/r1r+cFW/7566l9CjRi8vJF3IyS8cXCLwnHboHmU4MSvVEcKVHB60oOHoYoOsN88ZxtjUZhYLaMAbJb0GhU3Fh/jLOvBdB+hYIMelU71Kj2CHAp+kFCqV7q0wVp9CwXTFTrgB+Xxzyg1XITxizC5FiTPnFSvKmfRjRwSwSGPsfVPLpbc6XCzEHphCpkMgd2qwPXWIdAJgscT/yrRucM7qxMPAJF/N6TFhBT/r+x+EVtnJcm7ccOjSyoyUtjPSnrp91rHq3Cdl6wV7TlmtFJdhtipUJEInxZiRlScm3tzRrxbOFa5wl6JaOPUX4CVWeBQPkFAwn9PhV9uY4udcGQIcUG3wTSe5o8RWmbzNR4Y4e83SB9yrJVRok5AfYWrU2VmtFHGYe5uZ/AOVsjbCpnYO/CXb16U1W9OBPgysQs3+0jkKbQ=="
                    type "ssh-rsa"
                }
            }
        }
    }
    name-server "172.3.4.53"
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
// vyos-config-version: "bgp@6:broadcast-relay@1:cluster@2:config-management@1:conntrack@6:conntrack-sync@2:container@3:dhcp-relay@2:dhcp-server@11:dhcpv6-server@6:dns-dynamic@4:dns-forwarding@4:firewall@20:flow-accounting@3:https@7:ids@2:interfaces@34:ipoe-server@4:ipsec@14:isis@3:l2tp@9:lldp@3:mdns@1:monitoring@2:nat@8:nat66@3:nhrp@1:ntp@3:openconnect@3:openvpn@5:ospf@2:pim@1:policy@8:pppoe-server@12:pptp@5:qos@2:quagga@12:reverse-proxy@3:rip@1:rpki@2:salt@1:snmp@3:ssh@3:sstp@6:system@31:vpp@5:vrf@4:vrrp@4:vyos-accel-ppp@2:wanloadbalance@4:webproxy@2"
// Release version: 2026.02
