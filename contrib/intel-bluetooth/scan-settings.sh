#!/usr/bin/env bash
# Lowers the LE scan duty cycle in /etc/bluetooth/main.conf, so the Intel 3168 keeps enough radio
# time for its connections while scanning (values in units of 0.625 ms). Restarts bluetooth.
# Run with: sudo bash contrib/intel-bluetooth/scan-settings.sh        Undo with: sudo bash contrib/intel-bluetooth/scan-settings.sh remove
set -euo pipefail
readonly conf=/etc/bluetooth/main.conf
declare -A values=(
    [ScanIntervalDiscovery]=0x00a0 # 100 ms
    [ScanWindowDiscovery]=0x0018   # 15 ms
    [ScanIntervalConnect]=0x0060   # 60 ms
    [ScanWindowConnect]=0x0018     # 15 ms
    [ScanIntervalAutoConnect]=0x0060
    [ScanWindowAutoConnect]=0x0018
)

[[ -f ${conf}.orig ]] || cp -p "${conf}" "${conf}.orig"
for key in "${!values[@]}"; do
    if [[ ${1:-} == remove ]]; then
        sed -i "s/^${key}=.*/#${key}=/" "${conf}"
    else
        sed -i "s/^#\?${key}=.*/${key}=${values[${key}]}/" "${conf}"
    fi
done
grep -E "^#?Scan(Interval|Window)(Discovery|Connect|AutoConnect)=" "${conf}"
systemctl restart bluetooth
echo "bluetooth restarted"
