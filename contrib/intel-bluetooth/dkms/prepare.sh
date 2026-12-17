#!/bin/sh
# Usage: prepare.sh <kernelver>, e.g. 7.3.8-zen1-1-zen. Run by dkms in the build directory.
set -eu
kernelver="$1"
version="${kernelver%%-*}"
zen="$(echo "${kernelver}" | grep -o "zen[0-9]*" | head -n 1)"
tag="v${version}-${zen}"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

git clone -q --depth 1 --filter=blob:none --sparse -b "${tag}" https://github.com/zen-kernel/zen-kernel.git "${tmp}/src"
git -C "${tmp}/src" sparse-checkout set net/bluetooth
git -C "${tmp}/src" apply "${PWD}/reject-conn-param-update.patch"
rm -rf net
mkdir -p net
cp -r "${tmp}/src/net/bluetooth" net/
