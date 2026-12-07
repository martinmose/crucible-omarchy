# WireView Setup (wireview-hwmon)

[wireview-hwmon](https://github.com/emaspa/wireview-hwmon) is an unofficial Linux driver for the Thermal Grizzly WireView Pro II GPU power monitor (standard and Noctua Edition), by the same author as OpenXLR. `wireviewd` reads the device over USB serial (`0483:5740`) and serves per-pin voltage, current and power, temperatures, fan duty and fault alarms on its socket and on an HTTP listener. It is an AUR package in the optional `WIREVIEW_TOOLS` group in `additional-packages.conf`, because it only makes sense on machines with the hardware.

The project's `wireview_hwmon` kernel module (`wireview-hwmon-dkms`), which would put the readings in `sensors` and `/sys/class/hwmon`, is not installed. It is an unsigned DKMS module, so Omarchy's Secure Boot (kernel lockdown) refuses it, and `omarchy-boot-secure` won't enable while it is installed. The bar widget (`martinmose.wireview`) reads the daemon's listener instead.

Running without the module needs a `wireviewd` newer than 1.9.0, with [emaspa/wireview-hwmon#3](https://github.com/emaspa/wireview-hwmon/pull/3). The 1.9.0 daemon connects no device without the module. Until a release has the change, build the daemon package from the fork branch [martinmose/wireview-hwmon `run-without-hwmon`](https://github.com/martinmose/wireview-hwmon/tree/run-without-hwmon). In a clone of it:

```bash
mkdir /tmp/wv-pkg && cp aur/PKGBUILD aur/wireview-hwmon.{sysusers,tmpfiles} /tmp/wv-pkg/
git archive --format=tar.gz --prefix=wireview-hwmon-1.9.0.r1/ \
    -o /tmp/wv-pkg/wireview-hwmon-1.9.0.r1.tar.gz run-without-hwmon
cd /tmp/wv-pkg
# Daemon only, version 1.9.0.r1, the local tarball (checksum SKIP).
sed -i -e "s/^pkgver=.*/pkgver=1.9.0.r1/" -e "s/^pkgname=.*/pkgname=('wireview-hwmon')/" \
    -e 's|^source=("$pkgbase-$pkgver.tar.gz::.*|source=("$pkgbase-$pkgver.tar.gz"|' \
    -e "0,/^sha256sums=('[0-9a-f]*'/s//sha256sums=('SKIP'/" PKGBUILD
makepkg -f && sudo pacman -U wireview-hwmon-1.9.0.r1-1-x86_64.pkg.tar.zst
```

`1.9.0.r1` sorts after 1.9.0 and before the next release, so `yay` replaces it with the AUR package once one is out. Check that release has the change first.

## Installation

The install script will prompt you to optionally install WireView tools. If you prefer to set it up manually:

1. Install the package:
```bash
yay -S wireview-hwmon
```

2. Enable and start the daemon, then turn on its listener for this machine only:
```bash
sudo systemctl enable --now wireviewd
sudo wireviewctl config set remote_enabled=1 bind=127.0.0.1
```

## Verify

```bash
wireviewctl info                         # edition, firmware build
wireviewctl --host 127.0.0.1 sensors     # readings over the listener
wireviewctl top --host 127.0.0.1         # live terminal dashboard
```

`journalctl -u wireviewd` shows the device as `(no hwmon)` and one line saying the readings go to the socket and HTTP only.

## Notes

- Reading sensors needs no group. Privileged commands (`flash`, `nvm`, `write-config`, `bootloader`) need root or the `wireview` group. The package rewrites the udev rule to Arch's `uucp` serial group, which only matters for direct serial access over SSH (e.g. the GUI app).
- The listener is bound to `127.0.0.1`, so only this machine reaches it. Keep it that way: it serves sensor and config reads without auth over plain HTTP, and with `bind=` empty it listens on every interface. No `secret` is set, so remote writes stay off.
- The command socket `/run/wireviewd.sock` is mode `0666`, so any local user can clear the device's fault status and log, read its config and switch its screen.
- `wireviewctl flash` uses the bundled Thermal Grizzly image by default. Only flash that image or a trusted file on disk, never a pipe or process substitution.
- The optional GUI is `wireview-linux-bin` (1.3.0.0+ for the Noctua Edition).
