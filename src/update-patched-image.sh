#!/usr/bin/env bash
# Keeps the patched image up to date with docker.io/netbrain/zwift, see docs/advanced/patched-wine.md.
#
# Pulls the base image and rebuilds the patched image only when the base image changed (a new Zwift
# release) or the patched image is missing. Meant to run right before the zwift launcher, e.g.:
#
#   WINE_BLE=1 WINE_VERSION=11.21 /path/to/src/update-patched-image.sh; zwift
#
# When the pull fails (offline, registry down) the existing patched image is kept, so Zwift still starts.
# Takes the same variables as build-patched-image.sh.
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" > /dev/null 2>&1 && pwd)"
readonly SCRIPT_DIR
readonly BASE_IMAGE="${BASE_IMAGE:-docker.io/netbrain/zwift:latest}"
readonly PATCHED_IMAGE="${PATCHED_IMAGE:-localhost/zwift-patched:latest}"

if [[ -n ${CONTAINER_TOOL:-} ]]; then
    container_tool="${CONTAINER_TOOL}"
elif command -v podman > /dev/null 2>&1; then
    container_tool="podman"
else
    container_tool="docker"
fi
readonly container_tool

patched_base_id="$("${container_tool}" image inspect --format '{{ index .Config.Labels "zwift.patched.base-image-id" }}' "${PATCHED_IMAGE}" 2> /dev/null || true)"
old_patched_id="$("${container_tool}" image inspect --format '{{.Id}}' "${PATCHED_IMAGE}" 2> /dev/null || true)"

echo "[*] Checking for a new ${BASE_IMAGE}"
if ! "${container_tool}" pull --quiet "${BASE_IMAGE}" > /dev/null; then
    if [[ -n ${patched_base_id} ]]; then
        echo "[!] Could not pull ${BASE_IMAGE}, starting with the current ${PATCHED_IMAGE}"
        exit 0
    fi
    echo "[✗] Could not pull ${BASE_IMAGE} and there is no usable ${PATCHED_IMAGE}" >&2
    exit 1
fi

base_id="$("${container_tool}" image inspect --format '{{.Id}}' "${BASE_IMAGE}")"
if [[ ${base_id} == "${patched_base_id}" ]]; then
    echo "[✓] ${PATCHED_IMAGE} is up to date"
    exit 0
fi

echo "[*] New Zwift image found, rebuilding ${PATCHED_IMAGE} (usually a few minutes)"
if ! SKIP_PULL=1 "${SCRIPT_DIR}/build-patched-image.sh"; then
    if [[ -n ${patched_base_id} ]]; then
        echo "[!] Rebuild failed, starting with the current ${PATCHED_IMAGE} (Zwift may ask for an update)" >&2
        exit 0
    fi
    echo "[✗] Rebuild failed and there is no usable ${PATCHED_IMAGE}" >&2
    exit 1
fi

# Remove the previous patched and base image. Not "image prune": that would also remove the untagged
# Wine build stage, which is the build cache that keeps the next rebuild fast. Removing an image that is
# still tagged or in use fails, which is fine.
for old_id in "${old_patched_id}" "${patched_base_id}"; do
    [[ -n ${old_id} ]] && "${container_tool}" rmi "${old_id}" > /dev/null 2>&1
done
echo "[✓] ${PATCHED_IMAGE} rebuilt for the new Zwift image"
