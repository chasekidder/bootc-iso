#!/bin/bash

set -ouex pipefail

### Install packages

# Packages can be installed from any enabled yum repo on the image.
# RPMfusion repos are available by default in ublue main images
# List of rpmfusion packages can be found here:
# https://mirrors.rpmfusion.org/mirrorlist?path=free/fedora/updates/39/x86_64/repoview/index.html&protocol=https&redirect=1

# this installs a package from fedora repos
dnf5 install -y tmux 
dnf5 install -y crun-vm

# Use a COPR Example:
#
# dnf5 -y copr enable ublue-os/staging
# dnf5 -y install package
# Disable COPRs so they don't end up enabled on the final image:
# dnf5 -y copr disable ublue-os/staging

#### Example for enabling a System Unit File

systemctl enable podman.socket

### SSH: post-quantum hybrid key exchange only
## Drop every classical-only KEX and keep only ML-KEM hybrids. The list is
## generated from this image's OpenSSH so a future base change can never leave
## sshd pointing at an algorithm name it no longer knows - that is a fatal
## config error, i.e. no SSH on the next boot. ML-KEM-1024 + P-384 is preferred
## when the base ships it (Fedora does; upstream OpenSSH does not).
## mlkem768nistp256-sha256 is deliberately omitted: P-256 is not in CNSA 1.0 or
## 2.0, and it adds nothing over the X25519 hybrid.
## The 05- prefix matters: Fedora's sshd_config Includes sshd_config.d/ at the
## top and the first value wins, so this beats 40-redhat-crypto-policies.conf.
pq=""
if command -v ssh >/dev/null 2>&1; then
    for a in mlkem1024nistp384-sha384 mlkem768x25519-sha256; do
        if ssh -Q kex | grep -qx "$a"; then
            pq="${pq:+$pq,}$a"
        fi
    done
else
    pq=mlkem768x25519-sha256
fi
if [ -z "$pq" ]; then
    echo "ERROR: base image OpenSSH offers no ML-KEM hybrid KEX" >&2
    exit 1
fi
install -d -m 0755 /etc/ssh/sshd_config.d
printf '%s\n' "# PQ/T hybrid key exchange only (generated in build_files/build.sh)" \
    "KexAlgorithms $pq" > /etc/ssh/sshd_config.d/05-pq-kex.conf
chmod 0644 /etc/ssh/sshd_config.d/05-pq-kex.conf
echo "sshd KexAlgorithms: $pq"
