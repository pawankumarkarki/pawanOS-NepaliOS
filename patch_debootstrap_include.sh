#!/bin/bash
set -e
F=/usr/lib/live/build/bootstrap_debootstrap
if grep -q "include=ca-certificates" "$F"; then
  echo "already patched"
else
  sudo sed -i '77a DEBOOTSTRAP_OPTIONS="${DEBOOTSTRAP_OPTIONS} --include=ca-certificates,gnupg"' "$F"
  echo "patch applied"
fi
echo "--- context ---"
sed -n '74,80p' "$F"
