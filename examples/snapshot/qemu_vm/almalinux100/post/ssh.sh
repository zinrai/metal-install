#!/bin/sh
# Authorize SSH keys for root on 02-00-00-00-00-00.
#
# Each installer fetches its post scripts from
#   http://192.0.2.1/configs/02-00-00-00-00-00/post/<name>.sh
# and runs them in the target. A new script is listed under setup.post in the
# OS YAML, which renders it, and named in the installer's template, which
# fetches it.
set -eu

mkdir -p /root/.ssh
chmod 700 /root/.ssh
cat > /root/.ssh/authorized_keys <<'KEYS'
ssh-ed25519 AAAAAA snapshot@example
KEYS
chmod 600 /root/.ssh/authorized_keys
