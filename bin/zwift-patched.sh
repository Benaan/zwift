#!/usr/bin/env bash
# Starts Zwift after making sure the patched image is built from the latest netbrain/zwift image,
# see docs/advanced/patched-wine.md.
#
# Install it in place of the zwift command, with the regular launcher renamed to zwift-launcher:
#
#   mv ~/.local/bin/zwift ~/.local/bin/zwift-launcher
#   install -m 755 bin/zwift-patched.sh ~/.local/bin/zwift
#
#   ZWIFT_SRC=...        Checkout of this repository (default: ~/zwift-src)
#   ZWIFT_LAUNCHER=...   The regular launcher (default: ~/.local/bin/zwift-launcher)
#   WINE_BLE, WINE_VERSION, CONTAINER_TOOL, ...: passed on to src/update-patched-image.sh
set -uo pipefail

readonly ZWIFT_SRC="${ZWIFT_SRC:-${HOME}/zwift-src}"
readonly ZWIFT_LAUNCHER="${ZWIFT_LAUNCHER:-${HOME}/.local/bin/zwift-launcher}"
export WINE_BLE="${WINE_BLE:-1}"
export WINE_VERSION="${WINE_VERSION:-11.21}"

# Only one update at a time (e.g. a second start while a rebuild is still running)
exec 9> "${XDG_RUNTIME_DIR:-/tmp}/zwift-update.lock"
if ! flock -n 9; then
    echo "[*] Another update is running, waiting for it to finish..."
    flock 9
fi

if ! "${ZWIFT_SRC}/src/update-patched-image.sh"; then
    read -rp "Updating the Zwift image failed. Press Enter to close." _
    exit 1
fi
flock -u 9

exec "${ZWIFT_LAUNCHER}" "$@"
