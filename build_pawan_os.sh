#!/bin/bash
set -e
cd ~/pawan-os
# NOTE: do NOT `lb clean --purge` here - setup_pawan_os.sh already does that
# right before `lb config`. Cleaning again here would wipe the .build/config
# stagefile lb config just created, causing later stages to fail with
# "the following stage is required to be done first: config".
# Cap mksquashfs's memory/thread usage - its default (xz compression, one
# thread per core) was spiking host memory badly enough to get this
# background process OOM-killed by the harness on an 8GB-capped WSL VM.
sudo MKSQUASHFS_OPTIONS="-mem 512M -processors 2" lb build 2>&1 | tee build.log
echo "BUILD_EXIT:${PIPESTATUS[0]}"
ls -la *.iso 2>&1 || echo "NO_ISO_YET"
