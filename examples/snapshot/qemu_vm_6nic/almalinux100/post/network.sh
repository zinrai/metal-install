#!/bin/sh
# Configure the bonds of 02-00-00-00-00-00 with NetworkManager.
#
# The bond whose role is wan carries the node's address; the others come up
# with none.
#
# active-backup, not 802.3ad: LACP needs each port's speed and duplex, which
# the VM's virtio NIC does not report, and a partner, which the bridge the
# VM is attached to is not.
set -eu

# The installer's profile goes: it brings the install NIC up with DHCP, on a
# port that is now a bond member.
rm -f /etc/NetworkManager/system-connections/*.nmconnection

cat > /etc/NetworkManager/system-connections/bond0.nmconnection <<'BOND'
[connection]
id=bond0
type=bond
interface-name=bond0

[bond]
mode=active-backup
miimon=100

[ipv4]
method=manual
address1=192.0.2.99/24,192.0.2.1
dns=192.0.2.53;

[ipv6]
method=disabled
BOND

cat > /etc/NetworkManager/system-connections/net0.nmconnection <<'MEMBER'
[connection]
id=net0
type=ethernet
interface-name=net0
controller=bond0
port-type=bond
MEMBER

cat > /etc/NetworkManager/system-connections/net1.nmconnection <<'MEMBER'
[connection]
id=net1
type=ethernet
interface-name=net1
controller=bond0
port-type=bond
MEMBER

cat > /etc/NetworkManager/system-connections/bond1.nmconnection <<'BOND'
[connection]
id=bond1
type=bond
interface-name=bond1

[bond]
mode=active-backup
miimon=100

[ipv4]
method=disabled

[ipv6]
method=disabled
BOND

cat > /etc/NetworkManager/system-connections/net2.nmconnection <<'MEMBER'
[connection]
id=net2
type=ethernet
interface-name=net2
controller=bond1
port-type=bond
MEMBER

cat > /etc/NetworkManager/system-connections/net3.nmconnection <<'MEMBER'
[connection]
id=net3
type=ethernet
interface-name=net3
controller=bond1
port-type=bond
MEMBER

# NetworkManager ignores a profile that others can read.
chmod 600 /etc/NetworkManager/system-connections/*.nmconnection

# The unused ports are named as unmanaged. Left out, NetworkManager makes a
# DHCP profile for every port it has none for: nothing happens on a port
# with no cable, and on one with a link boot waits a minute for an address
# that never comes.
cat > /etc/NetworkManager/conf.d/unused-nics.conf <<'UNUSED'
[keyfile]
unmanaged-devices=interface-name:net4;interface-name:net5
UNUSED
