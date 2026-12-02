# PawanOS — Nepali OS for Surface Pro 4

**PawanOS** is a free, open-source **Nepali OS** built for the Microsoft Surface Pro 4 — a Debian GNU/Linux live system with Nepali language support built in from first boot, running the [linux-surface](https://github.com/linux-surface/linux-surface) kernel for full Surface hardware support.

If you're looking for a **Nepali operating system** that gets touchscreen, pen, Type Cover, and WiFi/Bluetooth working out of the box on a Surface Pro 4, this is it.

## Features

- **Base:** Debian 12 (bookworm)
- **Kernel:** [linux-surface](https://github.com/linux-surface/linux-surface) — the same kernel family that gives full native hardware support (touchscreen, Surface Pen, Type Cover, internal WiFi + Bluetooth) on Surface devices under Linux
- **Desktop:** XFCE (lightweight, touch-friendly, includes an on-screen keyboard for tablet use)
- **Nepali language support, preinstalled:**
  - Nepali locale (`ne_NP.UTF-8`)
  - Devanagari fonts (fonts-deva, Lohit Devanagari, Noto)
  - Nepali input method via `ibus-m17n` (Traditional Nepali layout)
  - Nepali spell-checking (`hunspell-ne`)

## Download

Grab the latest ISO from the [Releases page](https://github.com/pawankumarkarki/pawanOS-NepaliOS/releases). Each release includes a `SHA256SUMS` file — verify your download before flashing:

```bash
sha256sum -c SHA256SUMS
```

## Writing the ISO to a USB drive

Use [Rufus](https://rufus.ie/) (Windows), [balenaEtcher](https://etcher.balena.io/) (Windows/macOS/Linux), or on Linux/macOS directly:

```bash
sudo dd if=PawanOS-Nepali-OS-SurfacePro4-v0.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

Replace `/dev/sdX` with your actual USB drive — **double-check this**, the wrong target will destroy data on that disk.

## Building from source

This repository holds the full [live-build](https://wiki.debian.org/LiveBuild) configuration used to produce the ISO — nothing hidden, fully reproducible.

```bash
sudo apt-get install live-build debootstrap
git clone https://github.com/pawankumarkarki/pawanOS-NepaliOS.git
cd pawanOS-NepaliOS
sudo lb build
```

See `config/` for the full package lists, hooks, and bootloader setup.

## Status

This is the **v0** release — the first ISO build produced from this configuration. It builds cleanly and the same kernel/package set is proven on other Surface Pro 4 hardware in the field, but this specific image has not yet been flash-tested end-to-end on physical Surface Pro 4 hardware. If you try it, please [open an issue](https://github.com/pawankumarkarki/pawanOS-NepaliOS/issues) with what worked and what didn't.

## License

The build configuration and scripts in this repository are MIT licensed — see [LICENSE](LICENSE). The resulting OS image bundles Debian GNU/Linux and the linux-surface kernel, each under their own (mostly GPL) licenses.

## Credits

- [Debian](https://www.debian.org/) and the [live-build](https://wiki.debian.org/LiveBuild) project
- [linux-surface](https://github.com/linux-surface/linux-surface) for Surface hardware support on Linux
- Built and maintained by Pawan Kumar Karki
