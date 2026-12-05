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

  sudo lb build

  See config/ for the full package lists, hooks, and bootloader setup.

  Status

  v7 — current, codename Kharipati. History:
  - v0: BIOS-only (isolinux) bootloader — never booted, Surface Pro 4 is UEFI-only
  - v1: switched to current Debian live-build with real hybrid BIOS+UEFI boot — confirmed booting to a live desktop on
    real hardware
  - v2: fixed a boot parameter that had forced Nepali as the entire physical keyboard layout instead of an opt-in input
    method
  - v3: added openssh-server for remote access
  - v4: added Firefox (no browser was included before), fixed the system locale defaulting to Nepali everywhere (same
    class of bug as the v2 keyboard issue — garbled terminal/app text), enabled touchpad tap-to-click and
    two-finger-tap-for-right-click (off by default upstream), and pre-seeded 2x HiDPI display scaling for the Surface
    Pro 4's 2736×1824 panel
  - v5: reverted v4's 2x window/icon scaling (felt oversized for everyday use on real hardware) to a lighter font-only
    DPI bump; fixed os-release/lsb-release version strings, which had been stuck at v0 since the first release
  - v6: added the Calamares installer for installing PawanOS to the internal hard disk (standalone or dual-boot
    alongside an existing OS); made GRUB/EFI tooling (grub-efi-amd64, grub-pc-bin, os-prober, efibootmgr) a permanent
    part of the live system instead of build-time-only, since the installer runs grub-install against the target disk
    from the live session; fixed HOME_URL in /etc/os-release to point at this repo
  - v7: codename changed to Kharipati; fixed a Plymouth (quiet splash) black-screen hang on real hardware, confirmed on
    both the live USB boot menu and an installed system's GRUB config; SSH host keys now auto-generate on first boot if
    missing — installed systems previously shipped with none at all, since live-build's own cleanup strips them and only
    live sessions were regenerating them; added Synaptic as a software center and systemd-timesyncd for clock sync (a
    wrong system clock was silently breaking HTTPS/TLS, which looked like "the browser won't open"); LightDM's login
    screen is now scaled 2x for the Surface Pro 4's HiDPI panel; increased panel icon size and added a working
    single-line clock to the top panel (previously missing entirely, alongside 4 dead quick-launch icons — both traced
    to a stray live-session panel config that had leaked into the default template)

  If you try it, please open an issue (https://github.com/pawankumarkarki/pawanOS-NepaliOS/issues) with what worked and
  what didn't.

  License

  The build configuration and scripts in this repository are MIT licensed — see LICENSE. The resulting OS image bundles
  Debian GNU/Linux and the linux-surface kernel, each under their own (mostly GPL) licenses.

  Credits

  - Debian (https://www.debian.org/) and the live-build (https://wiki.debian.org/LiveBuild) project
  - linux-surface (https://github.com/linux-surface/linux-surface) for Surface hardware support on Linux
  - Built and maintained by Pawan Kumar Karki

  And for the **Release description box** (when you get to the `releases/new` page), paste this:

  Seventh release — codename Kharipati.

  What's fixed since v6:
  - Plymouth (quiet splash) black-screen hang on real Surface Pro 4 hardware on normal boot — fixed on both the live USB
    boot menu and an installed system's GRUB config
  - SSH host keys now auto-generate on first boot if missing — installed systems previously shipped with none at all
  - Added Synaptic as a software center and systemd-timesyncd for clock sync (a wrong clock was silently breaking HTTPS,
    which looked like "the browser won't open")
  - LightDM's login screen scaled 2x for the HiDPI panel
  - Bigger panel icons and a working single-line clock on the top panel (previously missing entirely, alongside 4 dead
    quick-launch icons)

  Download: PawanOS-Nepali-OS-SurfacePro4-v7.iso — verify with SHA256SUMS-v7 (sha256sum -c SHA256SUMS-v7)
