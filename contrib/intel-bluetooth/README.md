# Intel Bluetooth fixes

Fixes for Bluetooth LE trainers and sensors dropping out on older Intel combo cards, found on an Intel Wireless 3168
(`8087:0aa7`) with an Arch Linux zen kernel. They are meant for the [patched Wine](../../docs/advanced/patched-wine.md)
image, but nothing here depends on Zwift.

## The problem

Every now and then the kernel log shows this, and all Bluetooth devices disconnect:

```text
Bluetooth: hci0: command 0x2013 tx timeout
Bluetooth: hci0: Resetting usb device.
```

`0x2013` is HCI LE Connection Update. A peripheral (a Wahoo KICKR here) asks for other connection parameters, Linux
accepts and sends the command, and the controller firmware never answers, so after 2 seconds the kernel resets it.
The same PC works fine on Windows, whose driver handles this differently.

Separately, the card scans 50% of the time while discovering and 100% while connecting by default. With a few
devices connected it then misses connection events, and a new connection can drop right away with
`Connection Failed to be Established (0x3e)`.

## What is here

- `dkms/` and `install-dkms.sh`: a DKMS package with a patched `bluetooth` kernel module that never sends LE Connection
  Update. A parameter request from a peripheral is accepted without an update when the current interval is already in
  the requested range, and rejected otherwise; the requested parameters are stored so the next connection uses them.
  Parameter updates requested by `bluetoothd` are stored but not applied, and new connections limit their maximum
  interval to 100 ms, since the controller picks the highest allowed interval.
- `scan-settings.sh`: lowers the LE scan duty cycle in `/etc/bluetooth/main.conf` to 15 to 25%. Keeps a copy of the
  original as `main.conf.orig`.
- `btmon-log.sh`: a service that records all Bluetooth traffic to `/var/log/btmon`, to see what happened after a
  dropout. Logs older than 14 days are removed.

## Install

```bash
sudo bash contrib/intel-bluetooth/install-dkms.sh
sudo bash contrib/intel-bluetooth/scan-settings.sh
sudo reboot
```

Each script takes `remove` to undo it. Check that the patched module is loaded:

```bash
cat /sys/module/bluetooth/parameters/reject_conn_param_update
```

The module parameters can be changed at runtime:

- `reject_conn_param_update` (default `Y`): `N` restores the stock behaviour.
- `conn_max_interval_cap` (default `80`, in units of 1.25 ms): highest connection interval to connect with, `0` for no
  limit.

## Kernel updates

The DKMS build fetches the Bluetooth sources of the kernel it builds for from the
[zen kernel](https://github.com/zen-kernel/zen-kernel) repository and applies the patch, so it needs internet access
and only builds for `-zen` kernels. When fetching or patching fails the build fails and the stock module is used. For
another kernel, change the source in `dkms/prepare.sh` and `BUILD_EXCLUSIVE_KERNEL` in `dkms/dkms.conf`.

## Notes

- A peripheral whose parameter request gets rejected may disconnect after a few tries (a Polar H10 does after 2
  minutes). This happens once: the next connection uses the parameters it asked for.
- A USB Bluetooth dongle is the simpler fix if you have one.
