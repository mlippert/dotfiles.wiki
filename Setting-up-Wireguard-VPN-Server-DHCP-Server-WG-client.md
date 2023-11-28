Setting up Wireguard Server
===========================

Details to follow.

This is for running a Wireguard server in your home LAN, with port forwarding set from your router
and a few predefined peers that will connect

## Packages to install

```sh
sudo apt install wireguard wireguard-tools
```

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
