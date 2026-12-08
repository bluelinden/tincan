#!/usr/bin/env bash
# Applies the system-manager config shipped in this image whenever it changes.
#
# A content hash of /usr/share/system-manager is baked into the image at
# build time (/usr/share/system-manager.stamp). On boot we compare it with
# the hash of the config that was last applied; if they differ (new image
# with an updated config, first boot of a fresh install, or an image
# rollback), the config is re-applied. Requires the network, since the
# config's flake inputs must be fetched into the Nix store.

set -euo pipefail

CONFIG_DIR="/usr/share/system-manager"
STAMP="/usr/share/system-manager.stamp"
STATE_DIR="/var/lib/system-manager-sync"

if [[ ! -f "${STAMP}" || ! -d "${CONFIG_DIR}" ]]; then
    echo "No system-manager config shipped in this image, skipping."
    exit 0
fi

current="$(cat "${STAMP}")"
mkdir -p "${STATE_DIR}"
# The system-manager engine runs `nix build` with an out-link in the current
# working directory. A systemd service starts in /, which is read-only on an
# atomic distro, so switch to a writable directory first.
cd "${STATE_DIR}"
if [[ -f "${STATE_DIR}/stamp" && "$(cat "${STATE_DIR}/stamp")" == "${current}" ]]; then
    echo "system-manager config ${current:0:12} already active, nothing to do."
    exit 0
fi

echo "system-manager config changed to ${current:0:12}, applying..."
nix --extra-experimental-features "nix-command flakes" run \
    "${CONFIG_DIR}#system-manager" -- \
    switch --flake "${CONFIG_DIR}"

# Under SELinux enforcing, systemd cannot read the new /etc symlinks into
# the Nix store until they are relabeled; do it now, before recording the
# stamp, so a failure here is retried on the next boot.
bash /usr/lib/system-manager/ensure-labels.sh

echo "${current}" > "${STATE_DIR}/stamp"
echo "system-manager config applied."
