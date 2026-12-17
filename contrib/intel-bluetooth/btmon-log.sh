#!/usr/bin/env bash
# Installs a service that records all Bluetooth HCI traffic to /var/log/btmon, so a firmware
# crash of the Bluetooth chip can be analysed afterwards. Logs older than 14 days are removed.
# Run with: sudo bash contrib/intel-bluetooth/btmon-log.sh        Remove with: sudo bash contrib/intel-bluetooth/btmon-log.sh remove
set -euo pipefail

unit=/etc/systemd/system/btmon-log.service

if [[ ${1:-} == remove ]]; then
    systemctl disable --now btmon-log.service || true
    rm -f "${unit}"
    systemctl daemon-reload
    echo "btmon-log removed (logs kept in /var/log/btmon)"
    exit 0
fi

install -d -m 755 /var/log/btmon
cat > "${unit}" << 'UNIT'
[Unit]
Description=Record Bluetooth HCI traffic for debugging adapter crashes
After=bluetooth.service

[Service]
UMask=0022
StandardOutput=null
ExecStartPre=/usr/bin/find /var/log/btmon -name '*.snoop' -mtime +14 -delete
ExecStart=/bin/sh -c 'exec /usr/bin/btmon --no-pager -w /var/log/btmon/$(date +%%Y-%%m-%%d_%%H-%%M-%%S).snoop'
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now btmon-log.service
sleep 1
systemctl --no-pager --lines=0 status btmon-log.service
ls -l /var/log/btmon
