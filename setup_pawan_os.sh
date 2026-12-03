#!/bin/bash
set -euo pipefail
cd ~/pawan-os
sudo lb clean --purge 2>/dev/null || true
sudo rm -rf config *.iso *.log auto local 2>/dev/null || true

echo "== lb config (current Debian live-build 1:20230502, not Ubuntu's ancient bundled 3.0~a57) =="
lb config \
  --mode debian \
  --architectures amd64 \
  --distribution bookworm \
  --parent-distribution bookworm \
  --archive-areas "main contrib non-free non-free-firmware" \
  --parent-archive-areas "main contrib non-free non-free-firmware" \
  --mirror-bootstrap "http://deb.debian.org/debian" \
  --mirror-binary "http://deb.debian.org/debian" \
  --bootloaders "grub-efi syslinux" \
  --uefi-secure-boot disable \
  --linux-packages "linux-image linux-headers" \
  --linux-flavours "surface" \
  --binary-images iso-hybrid \
  --bootappend-live "boot=live components quiet splash locales=en_US.UTF-8 keyboard-layouts=us" \
  --iso-application "PawanOS - Nepali OS for Surface Pro 4 (v0)" \
  --iso-publisher "Pawan Kumar Karki" \
  --iso-volume "PAWANOS_NEPALI_V0"

sudo chown -R "$(id -u):$(id -g)" ~/pawan-os
mkdir -p config/archives config/package-lists config/includes.chroot/etc config/hooks/live

echo "== ca-certificates/gnupg must exist before the first chroot apt-update (archives stage) =="
echo "   (this version of live-build dropped the old LB_BOOTSTRAP_INCLUDE mechanism entirely -"
echo "   fixed instead via a one-time patch to /usr/lib/live/build/bootstrap_debootstrap"
echo "   adding --include=ca-certificates,gnupg to its debootstrap call; see"
echo "   scratchpad/patch_debootstrap_include.sh)"

echo "== linux-surface repo =="
echo "deb [arch=amd64] https://pkg.surfacelinux.com/debian release main" > config/archives/linux-surface.list.chroot
wget -qO- https://raw.githubusercontent.com/linux-surface/linux-surface/master/pkg/keys/surface.asc | gpg --dearmor > config/archives/linux-surface.key.chroot

echo "== package lists =="
# install pass (runs FIRST, before the big desktop download): the kernel
# (linux-image-surface / linux-headers-surface) is already scheduled here
# natively via --linux-packages/--linux-flavours above. initramfs-tools
# must land in this SAME early pass/transaction too - the kernel's postinst
# needs `update-initramfs` at install time to generate the initrd, and
# normally initramfs-tools only arrives later via the live-boot dependency
# chain in the "live" pass, which would be too late.
# This same early-pass placement also sidesteps a separate, confirmed issue:
# the linux-surface apt repo serves .debs via short-lived signed GitHub
# Releases URLs that can expire if a slow, unrelated download (like the
# full desktop environment) happens first in the same apt transaction.
cat > config/package-lists/surface.list.chroot_install <<'EOF'
initramfs-tools
EOF

# live pass (second, bulk desktop + language packages)
cat > config/package-lists/desktop.list.chroot_live <<'EOF'
xfce4
xfce4-goodies
lightdm
onboard
network-manager
network-manager-gnome
dconf-cli
dconf-gsettings-backend
openssh-server
firefox-esr
EOF

cat > config/package-lists/nepali.list.chroot_live <<'EOF'
locales
fonts-deva
fonts-lohit-deva
fonts-noto-core
ibus
ibus-m17n
m17n-db
hunspell-ne
EOF

echo "== branding / locale defaults =="
mkdir -p config/includes.chroot/etc/default
cat > config/includes.chroot/etc/default/locale <<'EOF'
LANG=en_US.UTF-8
EOF

# libinput disables tap-to-click (and multi-finger-tap gestures, e.g.
# two-finger-tap for right-click) by default - this is a system-wide X11
# config drop-in, not a per-user desktop setting, so it applies regardless
# of which user logs in and isn't dependent on /etc/skel being copied.
mkdir -p config/includes.chroot/etc/X11/xorg.conf.d
cat > config/includes.chroot/etc/X11/xorg.conf.d/40-libinput-tapping.conf <<'EOF'
Section "InputClass"
    Identifier "libinput touchpad tapping"
    MatchIsTouchpad "on"
    MatchDevicePath "/dev/input/event*"
    Driver "libinput"
    Option "Tapping" "on"
    Option "TappingButtonMap" "lrm"
    Option "NaturalScrolling" "true"
EndSection
EOF

# NOTE: this version of live-build only scans config/hooks/normal/*.chroot
# and config/hooks/live/*.chroot (populated by lb config with its own
# built-in hooks as symlinks) - a flat config/hooks/*.chroot file, as used
# under the old live-build, is silently never executed.
cat > config/hooks/live/0100-pawan-os-branding.hook.chroot <<'EOF'
#!/bin/sh
set -e

# Force initrd generation for every installed kernel, explicitly, rather than
# relying on dpkg trigger ordering during the package-install passes. Root
# cause confirmed from build.log: dpkg configured linux-image-surface BEFORE
# initramfs-tools (no ordering guarantee between unrelated packages in one
# apt transaction), so the kernel's postinst had nothing to build an initrd
# with. The subsequent deferred initramfs-tools triggers fired (visible in
# the log) but never actually produced /boot/initrd.img-* in this chroot -
# by the time THIS hook runs (after all install/live passes), both the
# kernel and initramfs-tools are fully configured, so this is unambiguous.
for kv in /lib/modules/*; do
    kv="$(basename "$kv")"
    if [ -e "/boot/initrd.img-$kv" ]; then
        update-initramfs -u -k "$kv"
    else
        update-initramfs -c -k "$kv"
    fi
done
ls -la /boot/initrd.img-* || { echo "FATAL: no initrd was generated"; exit 1; }

# Locale: enable Nepali + keep en_US as fallback.
# /etc/locale.gen doesn't exist at all in a noninteractive debootstrap chroot
# (the locales package only populates it when debconf is answered) - write it
# directly rather than assuming/editing an existing template.
cat > /etc/locale.gen <<'LOCGEN'
en_US.UTF-8 UTF-8
ne_NP.UTF-8 UTF-8
LOCGEN
locale-gen

# OS identity (os-release, lsb-release) - "Pawan OS", not a NepaLinux fork/rebrand
cat > /etc/os-release <<'OSR'
PRETTY_NAME="PawanOS - Nepali OS for Surface Pro 4 (v0)"
NAME="PawanOS"
VERSION_ID="0"
VERSION="v0 (Sagarmatha)"
VERSION_CODENAME=sagarmatha
ID=pawanos
ID_LIKE=debian
HOME_URL="https://pawankumarkarki.com.np"
OSR
# Note: /etc/os-release is already a symlink to /usr/lib/os-release on
# usr-merged Debian, so writing to it above already updated both - no cp needed.

cat > /etc/lsb-release <<'LSB'
DISTRIB_ID=PawanOS
DISTRIB_RELEASE=v0
DISTRIB_CODENAME=sagarmatha
DISTRIB_DESCRIPTION="PawanOS - Nepali OS for Surface Pro 4 (v0)"
LSB

echo "pawan-os" > /etc/hostname

# Pre-load English + Nepali (m17n traditional) ibus engines system-wide.
# Exact m17n table name should be confirmed on first boot via `ibus-setup`
# (Preferences > Input Method) if "m17n:ne:trad" isn't listed as-is.
mkdir -p /etc/dconf/db/local.d
cat > /etc/dconf/db/local.d/00-ibus-nepali <<'DCONF'
[org/freedesktop/ibus/general]
preload-engines=['xkb:us::eng', 'm17n:ne:trad']
engines-order=['xkb:us::eng', 'm17n:ne:trad']
DCONF
dconf update || true

# Surface Pro 4's panel is 2736x1824 packed into 12.3" (~267 PPI) - at
# default 1x/96dpi scaling that's an unusably tiny UI. XFCE doesn't
# auto-detect HiDPI, so pre-seed a 2x window-scaling default (GTK apps +
# fonts) into /etc/skel so any new user profile (including the live
# session's default "user" account, whose home is copied from /etc/skel
# at first login) starts out at a comfortable effective resolution
# instead of requiring manual display-settings adjustment after boot.
mkdir -p /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'XSETTINGS'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Gdk" type="empty">
    <property name="WindowScalingFactor" type="int" value="2"/>
  </property>
  <property name="Xft" type="empty">
    <property name="DPI" type="int" value="192"/>
  </property>
</channel>
XSETTINGS

echo "Pawan OS branding hook complete."
EOF
chmod +x config/hooks/live/0100-pawan-os-branding.hook.chroot

echo "== scaffold complete =="
find config -maxdepth 4 -type f | sort
