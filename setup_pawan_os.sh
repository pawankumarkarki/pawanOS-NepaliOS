  #!/bin/bash
  set -euo pipefail

  # Single source of truth for version/codename - interpolated below into both
  # the outer lb config flags (plain bash, direct $VAR works) and the chroot
  # branding hook (quoted heredoc, so placeholder tokens + sed instead - see
  # the hook's closing EOF below). Fixes the recurring bug where the version
  # string got bumped in some places but not others across v5/v6.
  PAWANOS_VERSION="7"
  PAWANOS_CODENAME="Kharipati"
  PAWANOS_CODENAME_LOWER="kharipati"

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
    --bootappend-live "boot=live components locales=en_US.UTF-8 keyboard-layouts=us" \
    --iso-application "PawanOS - Nepali OS for Surface Pro 4 (v${PAWANOS_VERSION})" \
    --iso-publisher "Pawan Kumar Karki" \
    --iso-volume "PAWANOS_NEPALI_V${PAWANOS_VERSION}"

  sudo chown -R "$(id -u):$(id -g)" ~/pawan-os
  mkdir -p config/archives config/package-lists config/includes.chroot/etc config/hooks/live

  echo "== ca-certificates/gnupg must exist before the first chroot apt-update (archives stage) =="
  echo "   (this version of live-build dropped the old LB_BOOTSTRAP_INCLUDE mechanism entirely -"
  echo "   fixed instead via a one-time patch to /usr/lib/live/build/bootstrap_debootstrap"
  echo "   adding --include=ca-certificates,gnupg to its debootstrap call; see"
  echo "   scratchpad/patch_debootstrap_include.sh)"

  echo "== linux-surface repo =="
  echo "deb [arch=amd64] https://pkg.surfacelinux.com/debian release main" > config/archives/linux-surface.list.chroot
  wget -qO- https://raw.githubusercontent.com/linux-surface/linux-surface/master/pkg/keys/surface.asc | gpg --dearmor >
  config/archives/linux-surface.key.chroot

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
  lightdm-gtk-greeter
  onboard
  network-manager
  network-manager-gnome
  dconf-cli
  dconf-gsettings-backend
  openssh-server
  firefox-esr
  systemd-timesyncd
  synaptic
  EOF

  # Calamares installer, for installing PawanOS to the internal hard disk
  # (dual-boot alongside an existing OS, or standalone). calamares-settings-
  # debian ships ready-made module configs (partition/bootloader/users/etc)
  # for Debian-based systems, rather than needing to write these from scratch.
  #
  # grub-efi-amd64/grub-pc-bin/os-prober/efibootmgr must be PERSISTENT here
  # (not just transiently installed during ISO build, which is what we had
  # before) - Calamares's bootloader module runs `grub-install` against the
  # TARGET disk from within the running live session, so these tools need
  # to actually be part of the live filesystem, not removed after the ISO's
  # own boot files were generated. os-prober is what lets the installer
  # detect an existing OS (e.g. macOS/Hackintosh) and offer "install
  # alongside" for a real dual-boot setup instead of only offering to erase
  # the whole disk.
  cat > config/package-lists/installer.list.chroot_live <<'EOF'
  calamares
  calamares-settings-debian
  grub-efi-amd64
  grub-pc-bin
  os-prober
  efibootmgr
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

  # LightDM's greeter runs as its own session (the "lightdm" system user) before
  # any desktop login, so it never sees the per-user xfsettingsd DPI tweaks
  # below - it needs its own HiDPI setting. User-tested/confirmed: double the
  # stock 96 DPI default.
  mkdir -p config/includes.chroot/etc/lightdm
  cat > config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf <<'EOF'
  [greeter]
  xft-dpi=192
  EOF

  # Plymouth ("quiet splash") hangs on a black screen on real Surface Pro 4
  # hardware on normal boot - confirmed interactively (recovery mode boots
  # fine; removing "quiet splash" at the GRUB prompt boots fine). This file
  # becomes part of the installed system's own rootfs (Calamares copies the
  # live squashfs to the target disk and reruns update-grub against it), so
  # fixing it here covers every future install - removing "quiet splash" from
  # --bootappend-live above only covers booting the ISO itself from USB.
  mkdir -p config/includes.chroot/etc/default
  cat > config/includes.chroot/etc/default/grub <<'EOF'
  GRUB_DEFAULT=0
  GRUB_TIMEOUT=5
  GRUB_DISTRIBUTOR=`lsb_release -i -s 2> /dev/null || echo Debian`
  GRUB_CMDLINE_LINUX_DEFAULT=""
  GRUB_CMDLINE_LINUX=""
  GRUB_DISABLE_OS_PROBER=false
  EOF

  # SSH host keys: openssh-server's postinst normally generates them once at
  # package-install time, but live-build's own cleanup strips them from the
  # squashfs (so every live boot doesn't share one baked-in identity) - live-
  # boot/live-config then regenerate fresh ones on every LIVE boot. A Calamares
  # install copies the squashfs straight to disk, which never runs that live-
  # only regeneration step, so installed systems ended up with NO host keys at
  # all and sshd refused to start. This oneshot unit covers the install case
  # (and is a harmless no-op on live boots, since live-config already runs
  # first and leaves real keys in place).
  mkdir -p config/includes.chroot/etc/systemd/system
  cat > config/includes.chroot/etc/systemd/system/pawanos-ssh-host-keys.service <<'EOF'
  [Unit]
  Description=Generate SSH host keys if missing
  Before=ssh.service
  ConditionPathExists=!/etc/ssh/ssh_host_rsa_key

  [Service]
  Type=oneshot
  ExecStart=/usr/bin/ssh-keygen -A
  RemainAfterExit=yes

  [Install]
  WantedBy=multi-user.target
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
  # Placeholder tokens below get substituted by the outer setup script right
  # after this heredoc closes (single source of truth: PAWANOS_VERSION/
  # PAWANOS_CODENAME at the top of setup_pawan_os.sh) - fixes the recurring
  # bug where the version string got bumped in some of these spots but not
  # all of them across past releases.
  cat > /etc/os-release <<'OSR'
  PRETTY_NAME="PawanOS - Nepali OS for Surface Pro 4 (v__PAWANOS_VERSION__)"
  NAME="PawanOS"
  VERSION_ID="__PAWANOS_VERSION__"
  VERSION="v__PAWANOS_VERSION__ (__PAWANOS_CODENAME__)"
  VERSION_CODENAME=__PAWANOS_CODENAME_LOWER__
  ID=pawanos
  ID_LIKE=debian
  HOME_URL="https://github.com/pawankumarkarki/pawanOS-NepaliOS"
  OSR
  # Note: /etc/os-release is already a symlink to /usr/lib/os-release on
  # usr-merged Debian, so writing to it above already updated both - no cp needed.

  cat > /etc/lsb-release <<'LSB'
  DISTRIB_ID=PawanOS
  DISTRIB_RELEASE=v__PAWANOS_VERSION__
  DISTRIB_CODENAME=__PAWANOS_CODENAME_LOWER__
  DISTRIB_DESCRIPTION="PawanOS - Nepali OS for Surface Pro 4 (v__PAWANOS_VERSION__)"
  LSB

  echo "pawan-os" > /etc/hostname

  # Regenerate SSH host keys on boot if missing (see the unit file dropped in
  # via config/includes.chroot above) - covers Calamares-installed systems,
  # which never got real host keys baked in.
  systemctl enable pawanos-ssh-host-keys.service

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
  # default 1x/96dpi that's an unusably tiny UI. XFCE doesn't auto-detect
  # HiDPI, so pre-seed a moderate font-only DPI bump into /etc/skel (GDK
  # WindowScalingFactor stays 1 - icons/windows at normal size - only Xft
  # DPI goes up) so any new user profile (including the live session's
  # default "user" account, whose home is copied from /etc/skel at first
  # login) starts out reasonably readable without manual adjustment.
  # NOTE: an earlier attempt used WindowScalingFactor=2 (full icon/window
  # doubling) - confirmed via live user feedback that this felt oversized
  # ("zoomed") for everyday use, hence the lighter DPI-only approach here.
  mkdir -p /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
  cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'XSETTINGS'
  <?xml version="1.0" encoding="UTF-8"?>
  <channel name="xsettings" version="1.0">
    <property name="Gdk" type="empty">
      <property name="WindowScalingFactor" type="int" value="1"/>
    </property>
    <property name="Xft" type="empty">
      <property name="DPI" type="int" value="144"/>
    </property>
  </channel>
  XSETTINGS

  # Panel config below is just the stock XFCE defaults, written explicitly
  # as a baseline (rather than relying on XFCE's own built-in defaults) so
  # future scaling tweaks have a known starting point to adjust from. The
  # v4 build's WindowScalingFactor=2 attempt needed the panel doubled too
  # (clock/systray text was overflowing the panel height) - not needed at
  # this lighter DPI-only setting, so reverted back to stock here.
  # Reference - a live v4 session's actual xfce4-panel.xml defaults were:
  # panel-1 size=26/icon-size=16, panel-2 size=48) - doubling both here.
  cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml <<'PANELXML'
  <?xml version="1.0" encoding="UTF-8"?>

  <channel name="xfce4-panel" version="1.0">
    <property name="configver" type="int" value="2"/>
    <property name="panels" type="array">
      <value type="int" value="1"/>
      <value type="int" value="2"/>
      <property name="dark-mode" type="bool" value="true"/>
      <property name="panel-1" type="empty">
        <property name="position" type="string" value="p=6;x=0;y=0"/>
        <property name="length" type="uint" value="100"/>
        <property name="position-locked" type="bool" value="true"/>
        <property name="icon-size" type="uint" value="28"/>
        <property name="size" type="uint" value="38"/>
        <property name="plugin-ids" type="array">
          <value type="int" value="1"/>
          <value type="int" value="2"/>
          <value type="int" value="3"/>
          <value type="int" value="4"/>
          <value type="int" value="5"/>
          <value type="int" value="6"/>
          <value type="int" value="8"/>
          <value type="int" value="9"/>
          <value type="int" value="10"/>
          <value type="int" value="11"/>
          <value type="int" value="12"/>
          <value type="int" value="13"/>
          <value type="int" value="14"/>
        </property>
      </property>
      <property name="panel-2" type="empty">
        <property name="autohide-behavior" type="uint" value="1"/>
        <property name="position" type="string" value="p=10;x=0;y=0"/>
        <property name="length" type="uint" value="1"/>
        <property name="position-locked" type="bool" value="true"/>
        <property name="size" type="uint" value="48"/>
        <property name="plugin-ids" type="array">
          <value type="int" value="15"/>
          <value type="int" value="16"/>
          <value type="int" value="17"/>
          <value type="int" value="18"/>
          <value type="int" value="19"/>
          <value type="int" value="20"/>
          <value type="int" value="21"/>
          <value type="int" value="22"/>
        </property>
      </property>
    </property>
    <property name="plugins" type="empty">
      <property name="plugin-1" type="string" value="applicationsmenu"/>
      <property name="plugin-2" type="string" value="tasklist">
        <property name="grouping" type="uint" value="1"/>
      </property>
      <property name="plugin-3" type="string" value="separator">
        <property name="expand" type="bool" value="true"/>
        <property name="style" type="uint" value="0"/>
      </property>
      <property name="plugin-4" type="string" value="pager"/>
      <property name="plugin-5" type="string" value="separator">
        <property name="style" type="uint" value="0"/>
      </property>
      <property name="plugin-6" type="string" value="systray">
        <property name="square-icons" type="bool" value="true"/>
      </property>
      <property name="plugin-8" type="string" value="pulseaudio">
        <property name="enable-keyboard-shortcuts" type="bool" value="true"/>
        <property name="show-notifications" type="bool" value="true"/>
      </property>
      <property name="plugin-9" type="string" value="power-manager-plugin"/>
      <property name="plugin-10" type="string" value="notification-plugin"/>
      <property name="plugin-11" type="string" value="separator">
        <property name="style" type="uint" value="0"/>
      </property>
      <property name="plugin-12" type="string" value="clock">
        <property name="digital-format" type="string" value="%a %d %b, %I:%M %p"/>
      </property>
      <property name="plugin-13" type="string" value="separator">
        <property name="style" type="uint" value="0"/>
      </property>
      <property name="plugin-14" type="string" value="actions"/>
      <property name="plugin-15" type="string" value="showdesktop"/>
      <property name="plugin-16" type="string" value="separator"/>
      <property name="plugin-17" type="string" value="launcher">
        <property name="items" type="array">
          <value type="string" value="firefox-esr.desktop"/>
        </property>
      </property>
      <property name="plugin-18" type="string" value="launcher">
        <property name="items" type="array">
          <value type="string" value="thunar.desktop"/>
        </property>
      </property>
      <property name="plugin-19" type="string" value="launcher">
        <property name="items" type="array">
          <value type="string" value="xfce4-terminal.desktop"/>
        </property>
      </property>
      <property name="plugin-20" type="string" value="launcher">
        <property name="items" type="array">
          <value type="string" value="xfce-settings-manager.desktop"/>
        </property>
      </property>
      <property name="plugin-21" type="string" value="separator"/>
      <property name="plugin-22" type="string" value="directorymenu">
        <property name="base-directory" type="string" value="/home/user"/>
      </property>
    </property>
  </channel>
  PANELXML

  mkdir -p /etc/skel/.config/xfce4/panel/launcher-17 /etc/skel/.config/xfce4/panel/launcher-18
  /etc/skel/.config/xfce4/panel/launcher-19 /etc/skel/.config/xfce4/panel/launcher-20
  cp /usr/share/applications/firefox-esr.desktop /etc/skel/.config/xfce4/panel/launcher-17/
  cp /usr/share/applications/thunar.desktop /etc/skel/.config/xfce4/panel/launcher-18/
  cp /usr/share/applications/xfce4-terminal.desktop /etc/skel/.config/xfce4/panel/launcher-19/
  cp /usr/share/applications/xfce-settings-manager.desktop /etc/skel/.config/xfce4/panel/launcher-20/

  echo "Pawan OS branding hook complete."
  EOF
  sed -i \
    -e "s/__PAWANOS_VERSION__/${PAWANOS_VERSION}/g" \
    -e "s/__PAWANOS_CODENAME_LOWER__/${PAWANOS_CODENAME_LOWER}/g" \
    -e "s/__PAWANOS_CODENAME__/${PAWANOS_CODENAME}/g" \
    config/hooks/live/0100-pawan-os-branding.hook.chroot
  chmod +x config/hooks/live/0100-pawan-os-branding.hook.chroot

  echo "== scaffold complete =="
  find config -maxdepth 4 -type f | sort

  Next message will have the README.md contents.

✻ Cogitated for 1m 19s · done 2:16 PM

● Background command "Download v7 ISO and checksum using POSIX-style destination path" completed (exit code 0)

● The ISO download finished. Let me verify it landed correctly.

  Read 1 file, listed 2 directories (ctrl+o to expand)

● Both files are in C:\Users\admin\Downloads\:
  - PawanOS-Nepali-OS-SurfacePro4-v7.iso (1.37GB)
  - SHA256SUMS-v7

  Ready to drag into the GitHub Release page whenever you get there. Now here's the README.md to paste in:

  Read 1 file (ctrl+o to expand)

● Bash(MSYS_NO_PATHCONV=1 wsl -d Ubuntu -- bash -c "cat ~/pawan-os/README.md")
  ⎿  # PawanOS — Nepali OS for Surface Pro 4

     **PawanOS** is a free, open-source **Nepali OS** built for the Microsoft Surface Pro 4 — a Debian GNU/Linux li
     … +82 lines (ctrl+o to expand)
  ⎿  Allowed by auto mode classifier

● Here's the full README.md — paste this in to replace the entire file:

  # PawanOS — Nepali OS for Surface Pro 4

  **PawanOS** is a free, open-source **Nepali OS** built for the Microsoft Surface Pro 4 — a Debian GNU/Linux live
  system with Nepali language support built in from first boot, running the
  [linux-surface](https://github.com/linux-surface/linux-surface) kernel for full Surface hardware support.

  If you're looking for a **Nepali operating system** that gets touchscreen, pen, Type Cover, and WiFi/Bluetooth working
  out of the box on a Surface Pro 4, this is it.

  ## Features

  - **Base:** Debian 12 (bookworm)
  - **Kernel:** [linux-surface](https://github.com/linux-surface/linux-surface) — the same kernel family that gives full
  native hardware support (touchscreen, Surface Pen, Type Cover, internal WiFi + Bluetooth) on Surface devices under
  Linux
  - **Desktop:** XFCE (lightweight, touch-friendly, includes an on-screen keyboard for tablet use)
  - **Nepali language support, preinstalled:**
    - Nepali locale (`ne_NP.UTF-8`)
    - Devanagari fonts (fonts-deva, Lohit Devanagari, Noto)
    - Nepali input method via `ibus-m17n` (Traditional Nepali layout)
    - Nepali spell-checking (`hunspell-ne`)

  ## Download

  Grab the latest ISO from the [Releases page](https://github.com/pawankumarkarki/pawanOS-NepaliOS/releases). Each
  release includes a `SHA256SUMS` file — verify your download before flashing:

  ```bash
  sha256sum -c SHA256SUMS

  Writing the ISO to a USB drive

  Use Rufus (https://rufus.ie/) (Windows), balenaEtcher (https://etcher.balena.io/) (Windows/macOS/Linux), or on
  Linux/macOS directly:

  sudo dd if=PawanOS-Nepali-OS-SurfacePro4-v7.iso of=/dev/sdX bs=4M status=progress conv=fsync

  Replace /dev/sdX with your actual USB drive — double-check this, the wrong target will destroy data on that disk.

  Building from source

  This repository holds the full live-build (https://wiki.debian.org/LiveBuild) configuration used to produce the ISO —
  nothing hidden, fully reproducible.

  # Needs Debian's current live-build (1:20230502+), not an older distro's
  # bundled version - older releases (e.g. Ubuntu's) hardcode BIOS-only
  # isolinux boot for ISO images and cannot produce a UEFI-bootable image,
  # which Surface Pro 4 requires (no legacy/CSM boot support).
  sudo apt-get install debootstrap debian-archive-keyring
  curl -sO http://deb.debian.org/debian/pool/main/l/live-build/live-build_20230502_all.deb
  sudo dpkg -i live-build_20230502_all.deb

  git clone https://github.com/pawankumarkarki/pawanOS-NepaliOS.git
  cd pawanOS-NepaliOS

  # One-time host patch: this live-build version dropped the old mechanism
  # for injecting extra packages into the debootstrap base system, which is
  # needed to get ca-certificates/gnupg present before the chroot stage
  # fetches the HTTPS linux-surface repo.
  sudo bash patch_debootstrap_include.sh
