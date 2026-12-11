# Kickstart for RHEL-family.
# Rendered per-node. This file contains only declarations. All post-install
# logic lives in scripts that are fetched and executed from %post.

rootpw --iscrypted '$6$rounds=4096$snapshot$dummy'
eula --agreed
keyboard --vckeymap=jp106
lang en_US.UTF-8
network --bootproto=dhcp --activate

clearpart --all --initlabel --drives=vda
part /boot/efi --fstype=efi --size=600 --ondisk=vda
part /boot --fstype=xfs --size=1024 --ondisk=vda
part swap --size=2048 --ondisk=vda
part / --fstype=xfs --grow --ondisk=vda


services --disabled=auditd,rpcbind,rpcbind.socket
firewall --disabled
selinux --disabled
text
timezone Asia/Tokyo --utc
timesource --ntp-server ntp.nict.jp
zerombr
bootloader

# Power off when the install finishes.
poweroff

%packages
@core
openssh-server
%end

# The scripts are the ones under setup.post in the OS YAML, by name and in
# that order. Each is fetched into a variable, then run. Not `curl | sh`: a pipe
# ends with the status of sh, which is success on the empty input a failed
# fetch leaves, and the install would finish without the script having run.
# curl tries 60 more times, 5 seconds apart: enough for the server to restart.
%post --erroronfail
set -eu
BASE=http://192.0.2.1/configs/02-00-00-00-00-00/post
for name in udev network ssh; do
  script=$(curl -fsSL --retry 60 --retry-delay 5 --retry-all-errors --connect-timeout 5 $BASE/$name.sh)
  printf '%s\n' "$script" | sh
done
%end
