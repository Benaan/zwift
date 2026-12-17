#!/usr/bin/env bash
# Installs the patched Bluetooth module (avoids LE Connection Update) with DKMS.
# Run with: sudo bash contrib/intel-bluetooth/install-dkms.sh        Remove with: sudo bash contrib/intel-bluetooth/install-dkms.sh remove
set -euo pipefail
readonly name=bluetooth-connparam version=4
src_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/dkms"

installed_versions() {
    dkms status "${name}" | sed -n "s#^${name}/\([^,]*\),.*#\1#p" | sort -u
}

for old in $(installed_versions); do
    dkms remove "${name}/${old}" --all
done

if [[ ${1:-} == remove ]]; then
    depmod -a
    echo "Removed, reboot to load the stock bluetooth module."
    exit 0
fi

cp -rT "${src_dir}" "/usr/src/${name}-${version}"
kernel="$(uname -r)"
dkms install "${name}/${version}" -k "${kernel}"
echo
modinfo -n bluetooth
echo "Installed. Reboot to load it."
