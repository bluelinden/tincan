#!/bin/bash
# Ensures systemd can read system-manager's /etc symlinks into the Nix store
# under SELinux enforcing.
#
# The Nix store lives on /var/nix, which has no default SELinux file contexts,
# so its files get the unlabeled "default_t" type. Confined domains then
# refuse to touch them: systemd (init_t) cannot load the unit files that
# system-manager symlinks into /etc/systemd/system, and systemd-tmpfiles
# cannot read /etc/tmpfiles.d/00-system-manager.conf, so /run/opengl-driver
# would not be recreated at boot.
#
# This fixes that by declaring file-context rules matching system-manager's
# unit files and tmpfiles rules inside the store, and relabeling the files
# the /etc symlinks currently point to.
#
# The script is idempotent and safe to run at image build time (no systemd
# running), after every system-manager switch, and manually.

set -euo pipefail

RULES=(
    "/nix/store/[^/]+/.+\.(service|socket|target|timer|mount|path|slice)$:systemd_unit_file_t"
    "/var/nix/store/[^/]+/.+\.(service|socket|target|timer|mount|path|slice)$:systemd_unit_file_t"
    "/nix/store/[^/]+/lib/tmpfiles\.d/.+\.conf$:etc_t"
    "/var/nix/store/[^/]+/lib/tmpfiles\.d/.+\.conf$:etc_t"
    # Executables the units run (systemd refuses to exec unlabeled store paths)
    "/nix/store/[^/]+/bin/[^/]+$:bin_t"
    "/var/nix/store/[^/]+/bin/[^/]+$:bin_t"
)

# Register the file-context rules (persisted in /etc/selinux). The /var/nix
# variants matter for full-filesystem relabels, which see the store under its
# real path instead of the /nix bind mount.
if command -v semanage >/dev/null 2>&1; then
    for rule in "${RULES[@]}"; do
        regex="${rule%:*}"
        type="${rule##*:}"
        # -a fails if the regex is already registered, so fall back to -m.
        semanage fcontext -a -t "${type}" "${regex}" 2>/dev/null ||
            semanage fcontext -m -t "${type}" "${regex}"
    done
else
    echo "warning: semanage not available, cannot add file-context rules" >&2
    echo "warning: relabeled files will revert on a full SELinux relabel" >&2
fi

# Relabel the files that system-manager's /etc symlinks point to.
label() {
    # $1: symlink (or file) in /etc, $2: type to use if restorecon has no rule
    local target="${1}"
    local type="${2}"
    target="$(readlink -f "${target}")"
    case "${target}" in
        /nix/store/* | /var/nix/store/*) ;;
        *) return 0 ;;
    esac
    if command -v restorecon >/dev/null 2>&1; then
        restorecon -v "${target}" || chcon -t "${type}" "${target}"
    else
        chcon -t "${type}" "${target}"
    fi
}

# Every store symlink system-manager created under /etc/systemd/system,
# including the .wants/.requires directories.
while IFS= read -r -d '' link; do
    label "${link}" systemd_unit_file_t

    # Also relabel the executables those units run: Exec*=/nix/store/...
    # Without this, the services fail at step EXEC with permission denied.
    unit="$(readlink -f "${link}")"
    case "${unit}" in
        *.service) ;;
        *) continue ;;
    esac
    while IFS= read -r exe; do
        exe="$(readlink -f "${exe}")"
        case "${exe}" in
            /nix/store/* | /var/nix/store/*) ;;
            *) continue ;;
        esac
        if command -v restorecon >/dev/null 2>&1; then
            restorecon -v "${exe}" || chcon -t bin_t "${exe}"
        else
            chcon -t bin_t "${exe}"
        fi
    done < <(grep -hoE '^Exec[^ =]*=/nix/store/[^ ;]+' "${unit}" 2>/dev/null | cut -d= -f2 | sort -u)
done < <(find /etc/systemd/system -type l -lname '/nix/store/*' -print0 2>/dev/null)

# The tmpfiles rules that recreate /run/opengl-driver at boot.
if [ -e /etc/tmpfiles.d/00-system-manager.conf ]; then
    label /etc/tmpfiles.d/00-system-manager.conf etc_t
fi

# Make PID 1 pick up the now-readable units and (re)start them. Skipped when
# systemd is not running (e.g. during image builds). Starting the target
# alone is not enough: it may already be "reached" while its services are in
# failed state, so start the known ones explicitly too.
if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
    systemctl daemon-reload || true
    if [ -e /etc/systemd/system/system-manager.target ]; then
        systemctl start system-manager.target || true
    fi
    # Creates the /run/system-manager/sw symlink that PATH entries point at.
    if [ -e /etc/systemd/system/system-manager-path.service ]; then
        systemctl start system-manager-path.service || true
    fi
fi
