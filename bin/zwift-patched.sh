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
# ~/.cache/zwift/zwift-patched.log. An update that takes more than a few seconds (a new Zwift image) opens
# a terminal window with its progress, and a failure is shown as a desktop notification.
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
log_file="${XDG_CACHE_HOME:-${HOME}/.cache}/zwift/zwift-patched.log"
if [[ -t 1 ]]; then
    interactive=1
else
    mkdir -p "${log_file%/*}"
    exec >> "${log_file}" 2>&1
    printf '===== %(%F %T)T\n' -1
fi
readonly interactive log_file

notify() {
    local urgency="${1:?}" message="${2:?}"
    if [[ ${interactive} -eq 0 ]] && command -v notify-send > /dev/null 2>&1; then
        notify-send --app-name=Zwift --icon=zwift --urgency="${urgency}" "Zwift" "${message}" || true
    fi
}

# Without a terminal, show the progress in a terminal window when the update takes more than a few
# seconds (a new Zwift image is being downloaded and built). A normal start shows nothing.
show_progress() {
    local update_pid="${1:?}" start_line="${2:?}"
    local terminal
    for terminal in kgx gnome-terminal konsole xterm; do
        command -v "${terminal}" > /dev/null 2>&1 && break
        terminal=""
    done
    notify normal "Updating Zwift (usually a few minutes)..."
    [[ -n ${terminal} ]] || return 0
    local follow="tail -n +${start_line} --pid=${update_pid} -f '${log_file}'; sleep 3"
    case ${terminal} in
        kgx) kgx --title "Zwift update" -- bash -c "${follow}" & ;;
        gnome-terminal) gnome-terminal --title "Zwift update" -- bash -c "${follow}" & ;;
        *) "${terminal}" -e bash -c "${follow}" & ;;
    esac
}

# Only one update at a time (e.g. a second start while a rebuild is still running)
exec 9> "${XDG_RUNTIME_DIR:-/tmp}/zwift-update.lock"
if ! flock -n 9; then
    echo "[*] Another update is running, waiting for it to finish..."
    notify normal "Waiting for a running Zwift update to finish..."
    flock 9
fi

if [[ ${interactive} -eq 1 ]]; then
    "${ZWIFT_SRC}/src/update-patched-image.sh"
    update_status=$?
else
    start_line="$(($(wc -l < "${log_file}") + 1))"
    "${ZWIFT_SRC}/src/update-patched-image.sh" &
    update_pid=$!
    for _ in {1..10}; do
        kill -0 "${update_pid}" 2> /dev/null || break
        sleep 0.5
    done
    if kill -0 "${update_pid}" 2> /dev/null; then
        show_progress "${update_pid}" "${start_line}"
    fi
    wait "${update_pid}"
    update_status=$?
fi
if [[ ${update_status} -ne 0 ]]; then
    notify critical "Updating the Zwift image failed, see ${log_file}"
    if [[ ${interactive} -eq 1 ]]; then
        read -rp "Updating the Zwift image failed. Press Enter to close." _
    fi
    exit 1
fi
flock -u 9

exec "${ZWIFT_LAUNCHER}" "$@"
