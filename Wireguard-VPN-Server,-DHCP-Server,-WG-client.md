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
sudo ln -s /usr/local/bin/resolvconf /usr/bin/resolvectl
```

[wg-quick]: <https://manpages.ubuntu.com/manpages/jammy/man8/wg-quick.8.html> "wg-quick man page (Ubuntu)"

Setting up DHCP Server
======================

This is for a lightweight device (say a Raspberry Pi) that is connected to another device (such
as a Roku) which you can't install a VPN on, such that you can use an ethernet cable to connect
the 2, and then the Pi will assign an IP address and forward traffic to a Wireguard VPN connected
to the wifi NIC.

## Packages to install

```sh
sudo apt install dnsmasq
```

## References
- https://www.howtogeek.com/devops/how-to-run-a-local-network-dhcp-server-with-dnsmasq/

