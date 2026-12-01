# Cooling Setup (liquidctl, LACT, CoolerControl)

Fan, pump and GPU tuning tools, bundled as one optional group because they only make sense on machines with the hardware. The install script prompts for them; `lm_sensors` and `nvtop` are not part of this group and are installed on every machine.

| Tool | What it does | Package | Service |
|------|--------------|---------|---------|
| [liquidctl](https://github.com/liquidctl/liquidctl) | CLI for USB AIO coolers, fan/RGB hubs and some PSUs (NZXT, Corsair, ...) | `liquidctl` (extra) | none |
| [LACT](https://github.com/ilya-zlobintsev/LACT) | GPU fan curves, power limits and clocks (AMD, NVIDIA) | `lact` (extra) | `lactd` |
| [CoolerControl](https://gitlab.com/coolercontrol/coolercontrol) | Fan and pump curves for motherboard headers, AIOs and GPUs, with a web UI | `coolercontrol` + `coolercontrold` (extra) | `coolercontrold` |

## Installation

The install script asks: `Would you like to install cooling tools (liquidctl, LACT, CoolerControl)? [y/N]`. Answering yes installs all three, enables `lactd` and `coolercontrold`, and points the CoolerControl launcher at the web UI (see below).

To set it up manually:

```bash
sudo pacman -S liquidctl lact
sudo systemctl enable --now lactd
```

CoolerControl, see the next section for why it may need `pacman -U`:

```bash
sudo pacman -S coolercontrol coolercontrold    # once the Omarchy mirror has it
# or, until then, the signed packages straight from Arch:
sudo pacman -U https://archlinux.org/packages/extra/x86_64/coolercontrold/download/ \
               https://archlinux.org/packages/extra/x86_64/coolercontrol/download/
sudo systemctl enable --now coolercontrold
```

## CoolerControl packaging

- `coolercontrol-bin` was deleted from the AUR. Only `-git` builds remain there; don't use them.
- CoolerControl is now in Arch `extra` as `coolercontrol` (GUI) and `coolercontrold` (daemon), added 2026-10-31.
- Omarchy installs from `stable-mirror.omarchy.org`, a dated Arch snapshot. Running `omarchy update` does **not** move that snapshot forward, so the package is missing until Omarchy advances it. Check with `pacman -Si coolercontrol`.
- Until then, the install script falls back to `pacman -U` against archlinux.org. pacman verifies the packages with `archlinux-keyring`, and the mirror's copy takes over on a later update once the snapshot catches up.
- Before relying on the fallback for a new version, check that the binaries resolve against the local libraries (they need `qt6-webengine`, `libdrm` and glibc), e.g. extract the package and run `ldd -r` on `usr/bin/coolercontrol*`. 5.1.1-2 resolved cleanly against the 2026-10-22 snapshot.

## Use the web UI, not the native window

The native `coolercontrol` window embeds Qt WebEngine, which is broken on NVIDIA under Wayland:

- Default: corrupted blocks. The log shows `GBM is not supported with the current configuration. Fallback to Vulkan rendering in Chromium.`
- `QTWEBENGINE_CHROMIUM_FLAGS=--disable-gpu`: a solid blue window.

The daemon serves the same UI at **https://localhost:11987** (self-signed certificate, accept it once), and that renders fine in the browser. The install script writes `~/.local/share/applications/org.coolercontrol.CoolerControl.desktop`, which overrides the package's launcher and opens the web UI as an app window:

```ini
Exec=omarchy-launch-webapp https://localhost:11987/
```

Fan curves are applied by `coolercontrold`, so they keep working with no window open. Using the web UI loses the native app's tray icon and desktop alerts.

## Verify

```bash
systemctl is-active coolercontrold lactd
curl -sk -o /dev/null -w '%{http_code}\n' https://localhost:11987/   # 200
liquidctl list
sensors
```

## Removal

```bash
sudo systemctl disable --now coolercontrold lactd
sudo pacman -Rns coolercontrol coolercontrold lact liquidctl
rm -f ~/.local/share/applications/org.coolercontrol.CoolerControl.desktop
```
