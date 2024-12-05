Setting up Wireguard Server
===========================

Details to follow.

This is for running a Wireguard server in your home LAN, with port forwarding set from your router
and a few predefined peers that will connect from the internet.

## Packages to install

```sh
sudo apt install wireguard wireguard-tools
```

## resolvconf

wireguard (or [wg-quick][]) needs resolvconf. On a systemd system, the functionality is there, no
need to install a resolvconf package, it just needs a symbolic link for the resolvconf command to work.

```
sudo ln -s /usr/bin/resolvectl /usr/local/bin/resolvconf
```

## IP Forwarding

We want to route traffic coming from a VPN connection on, either to a local LAN address or to the
LAN router to the internet. To do this, we need to enable [IP forwarding][ip-fwding].

Add the following line to the bottom of `/etc/sysctl.conf` (or find and uncomment it):

```
net.ipv4.ip_forward = 1
```

You can run `sudo sysctl -p` to reload and have the ip forwarding take effect right away.

## wg-quick

Once you've set up the wireguard conf file in /etc/wireguard (lets call it wg0.conf) you can start
up wireguard using `wg-quick` to see that it works:

```
# switch to root
sudo -i
cd /etc/wireguard
wg-quick up wg0
# if all works bring it down
wg-quick down wg0
```

## Autostart the "wg0" wireguard interface
I'm using "wg0" as the example configuration file/interface name.

Use the wg-quick systemd service to start and run the wireguard interface.

Note that you specify the wireguard conf file to the wg-quick service by appending `@`
and the name of the conf file found in `/etc/wireguard`.

First start it and double-check its status

```
systemctl start wg-quick@wg0
systemctl status wg-quick@wg0
```

If it is all working, enable the service so it will be restarted when the
system is restarted

```
systemctl enable wg-quick@wg0
```

[ip-fwding]: <https://linuxconfig.org/how-to-turn-on-off-ip-forwarding-in-linux> "IP forwarding in linux"
[wg-quick]: <https://manpages.ubuntu.com/manpages/jammy/man8/wg-quick.8.html> "wg-quick man page (Ubuntu)"

Setting up DNSMASQ
==================

This is for a lightweight device (say a Raspberry Pi) that is connected to another device (such
as a Roku) which you can't install a VPN on, such that you can use an ethernet cable to connect
the 2, and then the Pi will assign an IP address and forward traffic to a Wireguard VPN connected
to the wifi NIC.

Note: `iptables` is not installed by default on raspberrypi bullseye, and is helpful, so I've added it here.

## Packages to install

```sh
sudo apt install dnsmasq iptables
```

## Configuration in `/etc/dnsmasq.conf`

**_Only service the wired interface_**  
Find the name of the wired interface (you can list the interfaces with `ip link`) and
then set the interface in the config

```
# Only operate on eth0
interface=eth0
```

**_DNS Server_**  
We don't want to run a DNS server, so disable it by setting the port to 0 in `/etc/dnsmasq.conf`

```
port=0
```

**_DHCP Server for connections on wired interface_**  
Set the IP range in the subnet to lease. We'll choose `10.1.10.0/28` as our private
subnet(ie 10.1.10.[0..15]) reserve .0 & .15 (In general, the first and last addresses
in a subnet are used as the network identifier and broadcast address, respectively.) and
reserve .1 for our interface (and .2 just in case)

```
dhcp-range=10.1.10.3,10.1.10.14,255.255.255.240,6h
```

We want this DHCP Server to be the default gateway. If we didn't we'd need to set
the router option like: `dhcp-option=option:router,0.0.0.0`.

**NOTE**: Testing while routing a roku through a wireguard vpn showed some issues with
_Netflix_ although not other channels on the Roku. Comparing this to the Asus router performing
the same function showed that The DNS-servers were different. We explicitly set these
2 DNS servers similar to what the router did, which solved the _Netflix_ issues. (The Roku
showed only 8.8.8.8 and 8.8.4.4 before specifying here)

```
dhcp-option=option:dns-server,1.1.1.1,10.1.10.1
```

## Assign the wired interface a static IP address

Give the wired interface an IP address in the same subnet the leases are in, but
not an address in the lease range.

Create file `/etc/network/interfaces.d/eth0`  
```
auto eth0
iface eth0 inet static
    address 10.1.10.1/28
```

## Routing
We want to route packets from the wired interface (`eth0` to the wireless interface `wlan0`).
In addition we need to NAT those routed packets because the DHCP subnet uses private IP addresses
not known to the outside world.

```
sudo iptables -A FORWARD -j ACCEPT
sudo iptables -t nat -A POSTROUTING -s 10.1.10.1/28 -o wlan0 -j MASQUERADE
```

See this excellent page on [how to make your iptables rules persistent][iptables-persistent] across reboots.
TL;DR: Write a systemd service to use iptables-restore, or use the `iptables-persistent` apt package.

example save and restore (to location used by `iptables-persistent`)
```
sudo iptables-save | sudo tee /etc/iptables/rules.v4
sudo iptables-restore < /etc/iptables/rules.v4
```

## References
- https://www.howtogeek.com/devops/how-to-run-a-local-network-dhcp-server-with-dnsmasq/
- https://www.linode.com/docs/guides/linux-router-and-ip-forwarding/

[iptables-persistent]: <https://dev.to/oryaacov/3-ways-to-make-iptables-persistent-4pp> "How to make your iptables rules persistent"