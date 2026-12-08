#!/bin/bash

set -ouex pipefail

dnf5 install -y nix # nix-daemon
mkdir -p /nix

# Ship the system-manager config with the image so it can be activated on any
# install of this distro. system-manager-sync.service applies it automatically
# at boot whenever the image's copy changes; it can also be applied manually:
#   sudo nix run /usr/share/system-manager#system-manager -- \
#     switch --flake /usr/share/system-manager
install -d -m755 /usr/share/system-manager
cp -r /ctx/system-manager/. /usr/share/system-manager/

# Content hash of the shipped config. system-manager-sync.service compares
# this against /var/lib/system-manager-sync/stamp at boot and re-applies the
# config whenever a new image ships a different one.
(cd /usr/share/system-manager && \
    find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1
) > /usr/share/system-manager.stamp

# Bake SELinux file-context rules for system-manager's files in the Nix
# store into the image, so fresh installs can load its units at boot without
# waiting for the first switch to add them.
bash /ctx/usr/lib/system-manager/ensure-labels.sh

# Enable the boot-time sync unit. The unit file itself lands in /usr via the
# final COPY --from=ctx /usr /usr, which happens after this script runs, so
# create the wants symlink directly instead of using `systemctl enable`.
install -d /etc/systemd/system/multi-user.target.wants
ln -s /usr/lib/systemd/system/system-manager-sync.service \
    /etc/systemd/system/multi-user.target.wants/system-manager-sync.service
