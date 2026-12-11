#!/bin/sh
# Name the NICs of 02-00-00-00-00-00 by PCI address.
#
# A rule per NIC, not the names udev derives: the machine definition says
# which port is which, and network.sh refers to the ports by these names.
set -eu

cat > /etc/udev/rules.d/70-persistent-net.rules <<'RULES'
SUBSYSTEM=="net", ACTION=="add", KERNELS=="0000:00:03.0", NAME="net0"
SUBSYSTEM=="net", ACTION=="add", KERNELS=="0000:00:04.0", NAME="net1"
SUBSYSTEM=="net", ACTION=="add", KERNELS=="0000:00:05.0", NAME="net2"
SUBSYSTEM=="net", ACTION=="add", KERNELS=="0000:00:06.0", NAME="net3"
SUBSYSTEM=="net", ACTION=="add", KERNELS=="0000:00:07.0", NAME="net4"
SUBSYSTEM=="net", ACTION=="add", KERNELS=="0000:00:08.0", NAME="net5"
RULES
