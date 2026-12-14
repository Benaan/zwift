#!/usr/bin/env bash
# Builds localhost/zwift-patched:latest on top of docker.io/netbrain/zwift:latest, see docs/advanced/patched-wine.md.
#
#   WINE_BLE=1                Also build native bluetooth support (full Wine build, takes a while)
#   WINE_VERSION=11.21        Pin the Wine version (needs WINE_BLE=1), so rebuilds for a new base image reuse
#                             the cached Wine build and take minutes instead of an hour
#   SKIP_PULL=1               Do not pull BASE_IMAGE first (it was pulled already)
#   BASE_IMAGE=...            Image to patch (default: docker.io/netbrain/zwift:latest)
#   PATCHED_IMAGE=...         Name of the resulting image (default: localhost/zwift-patched:latest)
#   CONTAINER_TOOL=docker     Force docker or podman
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" > /dev/null 2>&1 && pwd)"
readonly SCRIPT_DIR
readonly WINE_BLE="${WINE_BLE:-0}"
readonly WINE_VERSION="${WINE_VERSION:-}"
readonly SKIP_PULL="${SKIP_PULL:-0}"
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

if [[ ${SKIP_PULL} -ne 1 ]]; then
    echo "[*] Pulling ${BASE_IMAGE}"
    "${container_tool}" pull "${BASE_IMAGE}"
fi

# Recorded on the patched image, so update-patched-image.sh can tell whether it is built from the current base image
base_image_id="$("${container_tool}" image inspect --format '{{.Id}}' "${BASE_IMAGE}")"
readonly base_image_id

echo "[*] Building ${PATCHED_IMAGE} (WINE_BLE=${WINE_BLE}, WINE_VERSION=${WINE_VERSION:-from base image})"
"${container_tool}" build \
    --file "${SCRIPT_DIR}/Dockerfile.patched-wine" \
    --build-arg "BASE_IMAGE=${BASE_IMAGE}" \
    --build-arg "WINE_BLE=${WINE_BLE}" \
    --build-arg "WINE_VERSION=${WINE_VERSION}" \
    --label "zwift.patched.base-image-id=${base_image_id}" \
    --tag "${PATCHED_IMAGE}" \
    "${SCRIPT_DIR}"

echo
echo "[✓] ${PATCHED_IMAGE} is ready. Add this to ~/.config/zwift/config to use it:"
echo "    IMAGE=${PATCHED_IMAGE%:*}"
echo "    VERSION=${PATCHED_IMAGE##*:}"
echo "    DONT_UPDATE=1"
if [[ ${WINE_BLE} -eq 1 ]]; then
    echo "    DISABLE_BLUETOOTH=0"
fi
