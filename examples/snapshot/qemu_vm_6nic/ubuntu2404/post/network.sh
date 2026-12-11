#!/bin/sh
# Configure the bonds of 02-00-00-00-00-00 with netplan.
#
# The bond whose role is wan carries the node's address; the others come up
# with none. Nothing is written for the unused ports: netplan leaves a port
# it is not told about down.
#
# active-backup, not 802.3ad: LACP needs each port's speed and duplex, which
# the VM's virtio NIC does not report, and a partner, which the bridge the
# VM is attached to is not.
set -eu

# The installer's network configuration goes, and cloud-init is told to
# write none: it brings the install NIC up with DHCP, on a port that is now a
# bond member, and cloud-init would write it again on every boot.
rm -f /etc/netplan/*.yaml /etc/cloud/cloud.cfg.d/90-installer-network.cfg
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg

cat > /etc/netplan/10-bonds.yaml <<'NETPLAN'
network:
  version: 2
  renderer: networkd
  ethernets:
    net0: {}
    net1: {}
    net2: {}
    net3: {}
  bonds:
    bond0:
      interfaces: [net0, net1]
      parameters:
        mode: active-backup
        mii-monitor-interval: 100
      addresses: [192.0.2.99/24]
      routes:
        - to: default
          via: 192.0.2.1
      nameservers:
        addresses: [192.0.2.53]
    bond1:
      interfaces: [net2, net3]
      parameters:
        mode: active-backup
        mii-monitor-interval: 100
NETPLAN
# netplan warns about a file that others can read.
chmod 600 /etc/netplan/10-bonds.yaml

# Each bond takes its first member's MAC address, not one systemd derives
# from the machine ID, which changes with every install. netplan has no
# setting for that, so it is set on what netplan generates: MACAddress=none
# stops networkd, MACAddressPolicy=none stops udev. The .link file is named
# to sort before 99-default.link, as the first match is the one applied.
mkdir -p /etc/systemd/network/10-netplan-bond0.netdev.d
cat > /etc/systemd/network/10-netplan-bond0.netdev.d/mac.conf <<'DROPIN'
[NetDev]
MACAddress=none
DROPIN
cat > /etc/systemd/network/10-bond0.link <<'LINK'
[Match]
OriginalName=bond0

[Link]
MACAddressPolicy=none
LINK
mkdir -p /etc/systemd/network/10-netplan-bond1.netdev.d
cat > /etc/systemd/network/10-netplan-bond1.netdev.d/mac.conf <<'DROPIN'
[NetDev]
MACAddress=none
DROPIN
cat > /etc/systemd/network/10-bond1.link <<'LINK'
[Match]
OriginalName=bond1

[Link]
MACAddressPolicy=none
LINK
