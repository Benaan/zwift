---
title: Patched Wine
parent: Advanced
nav_order: 6
---

# Patched Wine

`src/Dockerfile.patched-wine` builds an image on top of `docker.io/netbrain/zwift:latest` with a patched Wine. By
default it matches the Wine version of that image: the build reads `wine --version` from it and patches the same
release. A full build (`WINE_BLE=1`) can pin its own version instead, see [Automatic updates](#automatic-updates).

- `src/wine-patches/video`: video screenshots (mid ride video recordings) no longer leak memory and crash Zwift.
  Quick to build, it only replaces 4 dlls.
- `src/wine-patches/ble`: native bluetooth, pair your trainer, heart rate monitor and controllers in Zwift without the
  Companion App. This is a full Wine build, expect 30 minutes or more.

## Build the image

```console
foo@bar:~$ src/build-patched-image.sh                 # video screenshots only
foo@bar:~$ WINE_BLE=1 src/build-patched-image.sh      # video screenshots and bluetooth
```

Then add this to `~/.config/zwift/config`:

```bash
IMAGE=localhost/zwift-patched
VERSION=latest
DONT_UPDATE=1          # the image is local, don't pull it from docker hub
DISABLE_BLUETOOTH=0    # only with WINE_BLE=1, passes the host bluetooth to the container
```

`DONT_UPDATE=1` also stops automatic updates. When a new `netbrain/zwift` image is released, run the build script
again; it pulls the new base image first. Or let it happen on every start, see below.

The image also updates the Wine prefix at build time (the container is recreated on every launch, so otherwise Wine
updates the prefix on every start) and links `Documents/Zwift` to `AppData/Local/Zwift`, so settings and paired
devices are kept in the Zwift volume.

## Automatic updates

Zwift refuses to start when it is out of date, so the patched image has to be rebuilt for every Zwift release.
`src/update-patched-image.sh` pulls `netbrain/zwift` and rebuilds the patched image only when it changed:

```console
foo@bar:~$ WINE_BLE=1 WINE_VERSION=11.21 src/update-patched-image.sh
```

- `WINE_VERSION` pins the Wine release of a full build. The Wine build stage then no longer depends on the base image
  and comes from the build cache, so a rebuild for a new Zwift release takes minutes instead of an hour. Only the
  first build, or a new `WINE_VERSION`, compiles Wine.
- Without a network connection, or when the rebuild fails, the current image is kept so Zwift still starts.

`bin/zwift-patched.sh` runs this check before the launcher. Install it in place of the `zwift` command:

```console
foo@bar:~$ git clone -b patched-wine-video-ble https://github.com/Benaan/zwift.git ~/zwift-src
foo@bar:~$ mv ~/.local/bin/zwift ~/.local/bin/zwift-launcher
foo@bar:~$ install -m 755 ~/zwift-src/bin/zwift-patched.sh ~/.local/bin/zwift
```

## Video screenshots

Zwift records clips with Media Foundation's sink writer (`MFCreateSinkWriterFromURL`, NV12 frames in, H.264 MP4 out).
In stock Wine:

1. `IMFSinkWriter::WriteSample` never runs the encoder and the MP4 sink never requests samples, so every frame stays queued.
2. `IMFSinkWriter::Finalize` is not implemented, so Zwift reports `IMFSinkWriter::Finalize failed, hr=-2147467263`.
3. The output file stays open, so the next clip fails with `CreateSinkWriter failed, hr=-2147024864` (sharing violation).
4. Zwift keeps retrying and allocating pixel buffers until the system runs out of memory ([#438]).

The patches implement encoding and `Finalize` in `mfreadwrite`, sample requests in the `winegstreamer` MP4 sink,
scaling in the `msvproc` video processor (Zwift encodes at half the capture size) and `IMFByteStream::Close` in
`mfplat`. Encoding uses the OpenH264 encoder that is already in the image.

## Bluetooth

The bluetooth patch is the Bluetooth LE stack by [purm](https://github.com/purm/wine-with-ble), see [#188]. It is a large
patch that is not part of upstream Wine, so treat it as experimental.

- Bluetooth is passed to the container through the host's D-Bus system bus, so `bluetoothd` has to run on the host.
- Wine does not bond devices. If a device needs an encrypted connection, pair it once on the host before starting
  Zwift. A device that asks for pairing itself (a Polar H10 after its firmware update does) is otherwise refused and
  disconnects. Pair it with an agent that accepts:

  ```bash
  bluetoothctl
  agent NoInputNoOutput
  default-agent
  pair XX:XX:XX:XX:XX:XX
  ```

- When the adapter resets (it disappears and comes back), Wine keeps scanning and reconnects the devices, so Zwift
  picks them up again without a restart. After a device reconnects, Wine waits for its services instead of failing.
- Older Intel cards can reset or drop devices because of a firmware bug, see
  [contrib/intel-bluetooth](https://github.com/Benaan/zwift/tree/patched-wine-video-ble/contrib/intel-bluetooth).
- Some built in Realtek adapters have trouble with the Zwift Ride controllers; a USB bluetooth dongle helps.

## Faster loading

The container is recreated on every launch, so the GPU driver's shader cache and the GStreamer registry in
`~/.cache` start empty every time and Zwift stutters until the first menu. Keep them in a volume:

```bash
CONTAINER_EXTRA_ARGS=(-v zwift-cache:/home/user/.cache -e __GL_SHADER_DISK_CACHE_SIZE=4294967296)
```

`__GL_SHADER_DISK_CACHE_SIZE` raises the nvidia shader cache limit; it is ignored on other GPUs.

## Troubleshooting

- Check which patches an image has: `docker run --rm --entrypoint cat localhost/zwift-patched /opt/wine-devel/PATCHED`
- Video capture is logged in Zwift's `Log.txt` with `[VIDEO_CAPTURE]`, see
  [ZWIFT_LOG_DIR](../../configuration/options/#zwift_log_dir).
- Media Foundation details: start Zwift with `CONTAINER_EXTRA_ARGS=(--env WINEDEBUG=warn+mfplat)`.
- Bluetooth details: start Zwift with `CONTAINER_EXTRA_ARGS=(--env WINEDEBUG=+bluetooth,+winebth)`.

[#188]: https://github.com/netbrain/zwift/issues/188
[#438]: https://github.com/netbrain/zwift/issues/438
