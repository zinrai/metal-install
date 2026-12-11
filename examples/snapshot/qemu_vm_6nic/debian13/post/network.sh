#!/bin/sh
# Configure the bonds of 02-00-00-00-00-00 with systemd-networkd.
#
# The bond whose role is wan carries the node's address; the others come up
# with none. Nothing is written for the unused ports: networkd leaves a port
# it has no .network file for down.
#
# active-backup, not 802.3ad: LACP needs each port's speed and duplex, which
# the VM's virtio NIC does not report, and a partner, which the bridge the
# VM is attached to is not.
set -eu

# MACAddress=none: the bond takes its first member's MAC address. Left out,
# networkd derives one from the machine ID, which changes with every install.
cat > /etc/systemd/network/bond0.netdev <<'NETDEV'
[NetDev]
Name=bond0
Kind=bond
MACAddress=none

[Bond]
Mode=active-backup
MIIMonitorSec=100ms
NETDEV

cat > /etc/systemd/network/bond0.network <<'NETWORK'
[Match]
Name=bond0

[Network]
Address=192.0.2.99/24
Gateway=192.0.2.1
NETWORK

cat > /etc/systemd/network/net0.network <<'MEMBER'
[Match]
Name=net0

[Network]
Bond=bond0
MEMBER

cat > /etc/systemd/network/net1.network <<'MEMBER'
[Match]
Name=net1

[Network]
Bond=bond0
MEMBER

# MACAddress=none: the bond takes its first member's MAC address. Left out,
# networkd derives one from the machine ID, which changes with every install.
cat > /etc/systemd/network/bond1.netdev <<'NETDEV'
[NetDev]
Name=bond1
Kind=bond
MACAddress=none

[Bond]
Mode=active-backup
MIIMonitorSec=100ms
NETDEV

cat > /etc/systemd/network/bond1.network <<'NETWORK'
[Match]
Name=bond1

[Network]
NETWORK

cat > /etc/systemd/network/net2.network <<'MEMBER'
[Match]
Name=net2

[Network]
Bond=bond1
MEMBER

cat > /etc/systemd/network/net3.network <<'MEMBER'
[Match]
Name=net3

[Network]
Bond=bond1
MEMBER

# Loopback only, not what the installer wrote: that file brings the install
# NIC up with DHCP through ifupdown, on a port that is now a bond member.
cat > /etc/network/interfaces <<'INTERFACES'
auto lo
iface lo inet loopback
INTERFACES

# Written here, not as DNS= in the .network file: nothing reads that without
# systemd-resolved, which Debian does not install.
echo 'nameserver 192.0.2.53' > /etc/resolv.conf

systemctl enable systemd-networkd
