#!/usr/bin/env bash
# Starts Zwift after making sure the patched image is built from the latest netbrain/zwift image,
# see docs/advanced/patched-wine.md.
#
# Install it in place of the zwift command, with the regular launcher renamed to zwift-launcher:
#
#   mv ~/.local/bin/zwift ~/.local/bin/zwift-launcher
#   install -m 755 bin/zwift-patched.sh ~/.local/bin/zwift
#
# Started without a terminal (e.g. from a desktop entry with Terminal=false), output goes to
# ~/.cache/zwift/zwift-patched.log and a rebuild or failure is shown as a desktop notification.
#
#   ZWIFT_SRC=...        Checkout of this repository (default: ~/zwift-src)
#   ZWIFT_LAUNCHER=...   The regular launcher (default: ~/.local/bin/zwift-launcher)
#   WINE_BLE, WINE_VERSION, CONTAINER_TOOL, ...: passed on to src/update-patched-image.sh
set -uo pipefail

readonly ZWIFT_SRC="${ZWIFT_SRC:-${HOME}/zwift-src}"
readonly ZWIFT_LAUNCHER="${ZWIFT_LAUNCHER:-${HOME}/.local/bin/zwift-launcher}"
export WINE_BLE="${WINE_BLE:-1}"
export WINE_VERSION="${WINE_VERSION:-11.21}"

interactive=0
if [[ -t 1 ]]; then
    interactive=1
else
    log_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/zwift"
    mkdir -p "${log_dir}"
    exec >> "${log_dir}/zwift-patched.log" 2>&1
    printf '===== %(%F %T)T\n' -1
fi
readonly interactive

notify() {
    local urgency="${1:?}" message="${2:?}"
    if [[ ${interactive} -eq 0 ]] && command -v notify-send > /dev/null 2>&1; then
        notify-send --app-name=Zwift --icon=zwift --urgency="${urgency}" "Zwift" "${message}" || true
    fi
}

# Only one update at a time (e.g. a second start while a rebuild is still running)
exec 9> "${XDG_RUNTIME_DIR:-/tmp}/zwift-update.lock"
if ! flock -n 9; then
    echo "[*] Another update is running, waiting for it to finish..."
    notify normal "Waiting for a running Zwift update to finish..."
    flock 9
fi

# Notify only when a rebuild starts, so a normal start shows nothing
"${ZWIFT_SRC}/src/update-patched-image.sh" | while IFS= read -r line; do
    echo "${line}"
    if [[ ${line} == *"rebuilding"* ]]; then
        notify normal "New Zwift version found, updating (usually a few minutes)..."
    fi
done
update_status="${PIPESTATUS[0]}"
if [[ ${update_status} -ne 0 ]]; then
    notify critical "Updating the Zwift image failed, see ~/.cache/zwift/zwift-patched.log"
    if [[ ${interactive} -eq 1 ]]; then
        read -rp "Updating the Zwift image failed. Press Enter to close." _
    fi
    exit 1
fi
flock -u 9

exec "${ZWIFT_LAUNCHER}" "$@"
