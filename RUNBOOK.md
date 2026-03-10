# Runbook Lab Network

Runbook này mô tả các bài lab thao tác trực tiếp trên mô hình hiện tại:
- Cấu hình routing và kiểm tra routing
- Cấu hình firewall policy và kiểm tra firewall
- Cấu hình site-to-site VPN và kiểm tra VPN
- Cấu hình NAT hoặc publish service qua firewall

## 1. Thông tin chung

### 1.1. Giả định

- Lab đã được dựng bằng `RECREATE=1 ./up.sh`
- Prefix node hiện tại là `clab-xai-lab10-*`
- Firewall dùng VyOS 2026.02
- Router dùng FRR chạy trong container Ubuntu

### 1.2. Tài khoản đăng nhập

- FRR router và Ubuntu host:
	- Username: `lab`
	- Password: `lab`
- VyOS firewall:
	- Username: `admin`
	- Password: `admin`

Lưu ý:
- Với FRR, không có tài khoản `admin` riêng. SSH vào router bằng user `lab`, sau đó chạy `sudo vtysh` để vào CLI của FRR.
- Ví dụ:

```bash
ssh lab@clab-xai-lab10-r1
sudo vtysh
```

### 1.3. Sơ đồ logic ngắn gọn

- HQ: `r1` và `fw1`
- Branch 1: `r2` và `h3`
- Branch 2: `r3`, `fw2`, `h4`
- Branch 3: `r4`, `h5`
- HQ LAN sau `fw1`:
	- `192.168.10.0/24` cho `h1`
	- `192.168.20.0/24` cho `h2`
- Branch 2 LAN sau `fw2`:
	- `192.168.30.0/24` cho `h4`
- VPN VTI giữa `fw1` và `fw2`:
	- `10.255.0.0/30`

### 1.4. Lệnh truy cập nhanh

```bash
ssh lab@clab-xai-lab10-r1
ssh lab@clab-xai-lab10-r2
ssh lab@clab-xai-lab10-r3
ssh lab@clab-xai-lab10-r4
ssh admin@172.3.4.31
ssh admin@172.3.4.32
sudo docker exec -it clab-xai-lab10-h1 bash
sudo docker exec -it clab-xai-lab10-h4 bash
```

## 2. Use case 1: Cấu hình routing và test routing

### 2.1. Mục tiêu

- Kiểm tra OSPF underlay hiện tại
- Thêm một prefix mới tại Branch 1
- Quảng bá prefix đó về HQ qua OSPF
- Xác minh HQ học route và đi tới được prefix mới

### 2.2. Kiểm tra baseline routing

Kiểm tra láng giềng OSPF trên `r1`:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip ospf neighbor"
```

Kiểm tra route OSPF trên `r1`:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route ospf"
```

Kiểm tra route LAN của Branch 2 trên `r1`:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route 192.168.30.0/24"
```

Kỳ vọng:
- `r1` thấy neighbor Full với `r2`, `r3`, `r4`
- `r1` học được `192.168.30.0/24` qua `r3`
- `r1` học được `11.4.5.0/24` qua `r4`

### 2.3. Cấu hình thêm một prefix mới trên Branch 1

Ví dụ thêm loopback `172.16.23.1/32` trên `r2`.

Thêm địa chỉ loopback ở Linux:

```bash
ssh lab@clab-xai-lab10-r2 'sudo ip addr add 172.16.23.1/32 dev lo'
```

Quảng bá prefix vào OSPF:

```bash
ssh lab@clab-xai-lab10-r2 sudo vtysh -c "configure terminal" -c "router ospf" -c "network 172.16.23.1/32 area 0" -c "end" -c "write memory"
```

Kiểm tra lại trên `r2`:

```bash
ssh lab@clab-xai-lab10-r2 sudo vtysh -c "show ip route 172.16.23.1/32"
ssh lab@clab-xai-lab10-r2 sudo vtysh -c "show running-config"
```

### 2.4. Kiểm tra route đã lan truyền về HQ

Kiểm tra trên `r1`:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route 172.16.23.1/32"
ssh lab@clab-xai-lab10-r1 ping -c 2 172.16.23.1
```

Kiểm tra từ host HQ:

```bash
sudo docker exec clab-xai-lab10-h1 ping -c 2 172.16.23.1
```

Kỳ vọng:
- `r1` cài route OSPF tới `172.16.23.1/32`
- `r1` và `h1` ping được `172.16.23.1`

### 2.5. Cleanup

Xóa cấu hình test:

```bash
ssh lab@clab-xai-lab10-r2 sudo vtysh -c "configure terminal" -c "router ospf" -c "no network 172.16.23.1/32 area 0" -c "end" -c "write memory"
ssh lab@clab-xai-lab10-r2 'sudo ip addr del 172.16.23.1/32 dev lo'
```

Kiểm tra lại trên `r1`:

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route 172.16.23.1/32"
```

## 3. Use case 2: Cấu hình firewall policy, chặn IP, chặn port và test

### 3.1. Mục tiêu

- Thêm policy trên `fw1`
- Chặn toàn bộ traffic từ một IP nguồn cụ thể
- Chặn một port TCP cụ thể tới host ở HQ
- Kiểm tra counter và log trên firewall

### 3.2. Kiểm tra baseline trước khi chặn

Kiểm tra ICMP từ Branch 2 về HQ:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
```

Kiểm tra TCP/80 từ `h2` tới `h1`:

```bash
sudo docker exec clab-xai-lab10-h2 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/192.168.10.11/80" && echo OPEN || echo BLOCKED'
```

Kỳ vọng:
- `h4` ping được `h1`
- `h2` kết nối được TCP/80 tới `h1`

### 3.3. Cấu hình chặn IP và chặn port trên FW1

SSH vào `fw1`:

```bash
ssh admin@172.3.4.31
```

Thực hiện cấu hình:

```bash
configure
set firewall ipv4 forward filter rule 100 action 'drop'
set firewall ipv4 forward filter rule 100 description 'Chan toan bo h4 toi h1'
set firewall ipv4 forward filter rule 100 source address '192.168.30.11'
set firewall ipv4 forward filter rule 100 destination address '192.168.10.11'
set firewall ipv4 forward filter rule 100 log

set firewall ipv4 forward filter rule 110 action 'drop'
set firewall ipv4 forward filter rule 110 description 'Chan HTTP toi h1'
set firewall ipv4 forward filter rule 110 protocol 'tcp'
set firewall ipv4 forward filter rule 110 destination address '192.168.10.11'
set firewall ipv4 forward filter rule 110 destination port '80'
set firewall ipv4 forward filter rule 110 log

commit
save
run show firewall ipv4 forward filter
```

### 3.4. Test firewall

Test chặn IP:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
```

Test chặn port 80:

```bash
sudo docker exec clab-xai-lab10-h2 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/192.168.10.11/80" && echo OPEN || echo BLOCKED'
```

Test traffic khác vẫn được phép:

```bash
sudo docker exec clab-xai-lab10-h2 ping -c 2 192.168.10.11
```

Kỳ vọng:
- `h4 -> h1` bị chặn
- `h2 -> h1:80` bị chặn
- `h2 -> h1` bằng ICMP vẫn đi được

### 3.5. Kiểm tra log và counter

```bash
ssh admin@172.3.4.31 'show firewall ipv4 forward filter'
ssh admin@172.3.4.31 'show firewall ipv4 forward filter rule 100'
ssh admin@172.3.4.31 'show firewall ipv4 forward filter rule 110'
ssh admin@172.3.4.31 'show log firewall ipv4 forward filter rule 100'
ssh admin@172.3.4.31 'show log firewall ipv4 forward filter rule 110'
```

Điểm cần xác minh:
- Counter tăng ở rule 100 và 110
- Log ghi nhận gói tin bị drop đúng theo bài test

### 3.6. Cleanup

```bash
ssh admin@172.3.4.31 '
configure
delete firewall ipv4 forward filter rule 100
delete firewall ipv4 forward filter rule 110
commit
save
exit
'
```

Retest:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
sudo docker exec clab-xai-lab10-h2 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/192.168.10.11/80" && echo OPEN || echo BLOCKED'
```

## 4. Use case 3: Cấu hình site-to-site VPN và test

### 4.1. Mục tiêu

- Xem lại cấu hình VPN hiện tại giữa HQ và Branch 2
- Cấu hình lại tunnel bằng tay trên `fw1` và `fw2`
- Kiểm tra IKE, IPsec, VTI và end-to-end traffic

### 4.2. Thông số VPN hiện tại của lab

- HQ outside IP: `11.0.101.2`
- Branch 2 outside IP: `11.0.132.2`
- VTI:
	- `fw1`: `10.255.0.1/30`
	- `fw2`: `10.255.0.2/30`
- PSK: `xai-lab-vpn`
- IKE: AES256, SHA256, DH group 14, IKEv2
- ESP: AES256, SHA256, PFS enable

### 4.3. Kiểm tra baseline VPN

```bash
ssh admin@172.3.4.31 'show vpn ike sa'
ssh admin@172.3.4.31 'show vpn ipsec sa'
ssh admin@172.3.4.31 'show interfaces vti'
ssh admin@172.3.4.32 'show vpn ike sa'
ssh admin@172.3.4.32 'show vpn ipsec sa'
ssh admin@172.3.4.32 'show interfaces vti'
```

Kiểm tra end-to-end từ Branch 2 về HQ:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.20.11
```

Kỳ vọng:
- IKE SA và IPsec SA đã lên
- `vti0` ở cả hai firewall ở trạng thái up
- `h4` ping được `h1` và `h2`

### 4.4. Cấu hình VPN trên FW1

```bash
ssh admin@172.3.4.31 '
configure
set interfaces vti vti0 address 10.255.0.1/30
set protocols static route 192.168.30.0/24 next-hop 10.255.0.2
set protocols static route 11.0.0.0/8 next-hop 11.0.101.1
set vpn ipsec authentication psk HQ-BR2-PSK id 11.0.101.2
set vpn ipsec authentication psk HQ-BR2-PSK id 11.0.132.2
set vpn ipsec authentication psk HQ-BR2-PSK secret xai-lab-vpn
set vpn ipsec ike-group HQ-BR2-IKE key-exchange ikev2
set vpn ipsec ike-group HQ-BR2-IKE close-action start
set vpn ipsec ike-group HQ-BR2-IKE dead-peer-detection action restart
set vpn ipsec ike-group HQ-BR2-IKE dead-peer-detection interval 30
set vpn ipsec ike-group HQ-BR2-IKE dead-peer-detection timeout 120
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 dh-group 14
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 encryption aes256
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 hash sha256
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 prf prfsha256
set vpn ipsec esp-group HQ-BR2-ESP lifetime 3600
set vpn ipsec esp-group HQ-BR2-ESP mode tunnel
set vpn ipsec esp-group HQ-BR2-ESP pfs enable
set vpn ipsec esp-group HQ-BR2-ESP proposal 10 encryption aes256
set vpn ipsec esp-group HQ-BR2-ESP proposal 10 hash sha256
set vpn ipsec interface eth1
set vpn ipsec options disable-route-autoinstall
set vpn ipsec site-to-site peer fw2 authentication local-id 11.0.101.2
set vpn ipsec site-to-site peer fw2 authentication mode pre-shared-secret
set vpn ipsec site-to-site peer fw2 authentication remote-id 11.0.132.2
set vpn ipsec site-to-site peer fw2 connection-type initiate
set vpn ipsec site-to-site peer fw2 default-esp-group HQ-BR2-ESP
set vpn ipsec site-to-site peer fw2 ike-group HQ-BR2-IKE
set vpn ipsec site-to-site peer fw2 local-address 11.0.101.2
set vpn ipsec site-to-site peer fw2 remote-address 11.0.132.2
set vpn ipsec site-to-site peer fw2 vti bind vti0
commit
save
exit
'
```

### 4.5. Cấu hình VPN trên FW2

```bash
ssh admin@172.3.4.32 '
configure
set interfaces vti vti0 address 10.255.0.2/30
set protocols static route 192.168.10.0/24 next-hop 10.255.0.1
set protocols static route 192.168.20.0/24 next-hop 10.255.0.1
set protocols static route 11.0.0.0/8 next-hop 11.0.132.1
set vpn ipsec authentication psk HQ-BR2-PSK id 11.0.101.2
set vpn ipsec authentication psk HQ-BR2-PSK id 11.0.132.2
set vpn ipsec authentication psk HQ-BR2-PSK secret xai-lab-vpn
set vpn ipsec ike-group HQ-BR2-IKE key-exchange ikev2
set vpn ipsec ike-group HQ-BR2-IKE close-action none
set vpn ipsec ike-group HQ-BR2-IKE dead-peer-detection action clear
set vpn ipsec ike-group HQ-BR2-IKE dead-peer-detection interval 30
set vpn ipsec ike-group HQ-BR2-IKE dead-peer-detection timeout 120
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 dh-group 14
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 encryption aes256
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 hash sha256
set vpn ipsec ike-group HQ-BR2-IKE proposal 10 prf prfsha256
set vpn ipsec esp-group HQ-BR2-ESP lifetime 3600
set vpn ipsec esp-group HQ-BR2-ESP mode tunnel
set vpn ipsec esp-group HQ-BR2-ESP pfs enable
set vpn ipsec esp-group HQ-BR2-ESP proposal 10 encryption aes256
set vpn ipsec esp-group HQ-BR2-ESP proposal 10 hash sha256
set vpn ipsec interface eth1
set vpn ipsec options disable-route-autoinstall
set vpn ipsec site-to-site peer fw1 authentication local-id 11.0.132.2
set vpn ipsec site-to-site peer fw1 authentication mode pre-shared-secret
set vpn ipsec site-to-site peer fw1 authentication remote-id 11.0.101.2
set vpn ipsec site-to-site peer fw1 connection-type none
set vpn ipsec site-to-site peer fw1 default-esp-group HQ-BR2-ESP
set vpn ipsec site-to-site peer fw1 ike-group HQ-BR2-IKE
set vpn ipsec site-to-site peer fw1 local-address 11.0.132.2
set vpn ipsec site-to-site peer fw1 remote-address 11.0.101.2
set vpn ipsec site-to-site peer fw1 vti bind vti0
commit
save
exit
'
```

### 4.6. Kiểm tra VPN sau cấu hình

Kiểm tra control plane:

```bash
ssh admin@172.3.4.31 'show vpn ike sa'
ssh admin@172.3.4.31 'show vpn ipsec sa'
ssh admin@172.3.4.32 'show vpn ike sa'
ssh admin@172.3.4.32 'show vpn ipsec sa'
```

Kiểm tra route qua VTI:

```bash
ssh admin@172.3.4.31 'show ip route 192.168.30.0/24'
ssh admin@172.3.4.32 'show ip route 192.168.10.0/24'
ssh admin@172.3.4.32 'show ip route 192.168.20.0/24'
```

Kiểm tra data plane:

```bash
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.20.11
sudo docker exec clab-xai-lab10-h1 ping -c 2 192.168.30.11
```

Packet capture tùy chọn:

```bash
ssh admin@172.3.4.31 'sudo tcpdump -ni eth1 host 11.0.132.2'
ssh admin@172.3.4.31 'sudo tcpdump -ni vti0'
ssh admin@172.3.4.32 'sudo tcpdump -ni eth1 host 11.0.101.2'
```

### 4.7. Negative test và khôi phục

Phá tunnel bằng cách đổi PSK sai ở `fw2`:

```bash
ssh admin@172.3.4.32 '
configure
set vpn ipsec authentication psk HQ-BR2-PSK secret wrong-secret
commit
save
exit
'
```

Kỳ vọng:
- `show vpn ike sa` không còn phiên established
- `h4 -> h1` ping thất bại

Khôi phục PSK đúng:

```bash
ssh admin@172.3.4.32 '
configure
set vpn ipsec authentication psk HQ-BR2-PSK secret xai-lab-vpn
commit
save
exit
'
```

Kiểm tra lại:

```bash
ssh admin@172.3.4.31 'show vpn ike sa'
ssh admin@172.3.4.31 'show vpn ipsec sa'
sudo docker exec clab-xai-lab10-h4 ping -c 2 192.168.10.11
```

## 5. Use case 4: NAT hoặc publish service qua firewall

### 5.1. Mục tiêu

- Publish dịch vụ HTTP của `h1` ra địa chỉ outside của `fw1`
- Dùng DNAT để map từ `11.0.101.2:8080` vào `192.168.10.11:80`
- Kiểm tra truy cập từ branch qua underlay tới dịch vụ đã publish
- Hiểu mối quan hệ giữa NAT và firewall trên VyOS

### 5.2. Ý tưởng triển khai

Ta dùng `fw1` làm điểm publish service.

Luồng truy cập mẫu:
- Client: `h5` hoặc `h3`
- Địa chỉ đích public trong lab: `11.0.101.2:8080`
- Server thật phía sau firewall: `h1` tại `192.168.10.11:80`

Lưu ý quan trọng trên VyOS:
- DNAT xảy ra trước firewall filter
- Nếu policy firewall chặt hơn trong tương lai, nên có rule cho phép các kết nối có `connection-status nat destination`

### 5.3. Kiểm tra baseline trước khi publish

Trước khi thêm DNAT, truy cập tới `11.0.101.2:8080` phải thất bại:

```bash
sudo docker exec clab-xai-lab10-h5 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/11.0.101.2/8080" && echo OPEN || echo BLOCKED'
```

Kiểm tra server thật `h1:80` đang mở:

```bash
sudo docker exec clab-xai-lab10-h2 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/192.168.10.11/80" && echo OPEN || echo BLOCKED'
```

### 5.4. Cấu hình DNAT trên FW1 để publish HTTP

```bash
ssh admin@172.3.4.31 '
configure
set nat destination rule 200 description "Publish h1 HTTP on 11.0.101.2:8080"
set nat destination rule 200 inbound-interface name eth1
set nat destination rule 200 protocol tcp
set nat destination rule 200 destination port 8080
set nat destination rule 200 translation address 192.168.10.11
set nat destination rule 200 translation port 80

set firewall ipv4 forward filter rule 120 action accept
set firewall ipv4 forward filter rule 120 description "Allow DNAT sessions"
set firewall ipv4 forward filter rule 120 connection-status nat destination
set firewall ipv4 forward filter rule 120 state new

commit
save
run show nat destination rules
run show firewall ipv4 forward filter rule 120
exit
'
```

### 5.5. Test publish service

Test từ Branch 3:

```bash
sudo docker exec clab-xai-lab10-h5 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/11.0.101.2/8080" && echo OPEN || echo BLOCKED'
```

Test từ Branch 1:

```bash
sudo docker exec clab-xai-lab10-h3 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/11.0.101.2/8080" && echo OPEN || echo BLOCKED'
```

Nếu muốn kiểm tra có phản hồi HTTP thật:

```bash
sudo docker exec clab-xai-lab10-h5 bash -lc 'exec 3<>/dev/tcp/11.0.101.2/8080; printf "GET / HTTP/1.0\r\nHost: h1.lab.local\r\n\r\n" >&3; cat <&3 | head'
```

Kỳ vọng:
- Kết nối tới `11.0.101.2:8080` thành công
- Traffic được chuyển về `192.168.10.11:80`

### 5.6. Kiểm tra NAT và firewall sau khi publish

```bash
ssh admin@172.3.4.31 'show nat destination rules'
ssh admin@172.3.4.31 'show firewall ipv4 forward filter'
ssh admin@172.3.4.31 'show firewall ipv4 forward filter rule 120'
ssh admin@172.3.4.31 'show log firewall ipv4 forward filter rule 120'
```

Điểm cần xác minh:
- DNAT rule 200 tồn tại
- Rule 120 có hit counter khi có phiên mới đi qua DNAT

### 5.7. Publish service qua VPN

Sau khi publish service trên `fw1`, có thể test từ Branch 2 qua VPN theo hai cách:

Truy cập trực tiếp server thật qua VPN:

```bash
sudo docker exec clab-xai-lab10-h4 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/192.168.10.11/80" && echo OPEN || echo BLOCKED'
```

Truy cập địa chỉ outside đã publish của `fw1`:

```bash
sudo docker exec clab-xai-lab10-h4 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/11.0.101.2/8080" && echo OPEN || echo BLOCKED'
```

Ý nghĩa bài test:
- Test thứ nhất kiểm tra ứng dụng đi qua tunnel VPN bình thường
- Test thứ hai kiểm tra client từ site remote vẫn đi được tới dịch vụ publish trên outside IP của HQ firewall

### 5.8. Cleanup NAT

```bash
ssh admin@172.3.4.31 '
configure
delete nat destination rule 200
delete firewall ipv4 forward filter rule 120
commit
save
exit
'
```

Retest sau cleanup:

```bash
sudo docker exec clab-xai-lab10-h5 bash -lc 'timeout 3 bash -lc "echo > /dev/tcp/11.0.101.2/8080" && echo OPEN || echo BLOCKED'
```

Kỳ vọng sau cleanup:
- Truy cập tới `11.0.101.2:8080` thất bại lại như ban đầu

## 6. Lệnh tham chiếu nhanh

### 6.1. Routing

```bash
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip ospf neighbor"
ssh lab@clab-xai-lab10-r1 sudo vtysh -c "show ip route"
ssh lab@clab-xai-lab10-r3 sudo vtysh -c "show ip route 192.168.30.0/24"
```

### 6.2. Firewall

```bash
ssh admin@172.3.4.31 'show firewall summary'
ssh admin@172.3.4.31 'show firewall ipv4 forward filter'
ssh admin@172.3.4.31 'show log firewall ipv4 forward filter'
```

### 6.3. NAT

```bash
ssh admin@172.3.4.31 'show nat destination rules'
ssh admin@172.3.4.31 'show nat source rules'
```

### 6.4. VPN

```bash
ssh admin@172.3.4.31 'show vpn ike sa'
ssh admin@172.3.4.31 'show vpn ipsec sa'
ssh admin@172.3.4.31 'show interfaces vti'
ssh admin@172.3.4.32 'show vpn ike sa'
ssh admin@172.3.4.32 'show vpn ipsec sa'
```