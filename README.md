# Personalize Omarchy 🛠️

My personal customization and automation tool for customizes Omarchy with additional packages and my personal dotfiles configuration. This extends the base [Omarchy](https://manuals.omamix.org/2/the-omarchy-manual) setup with my preferred tools and configurations.

## Inspiration

This project is inspired by [Crucible](https://github.com/typecraft-dev/crucible) by [typecraft](https://x.com/typecraft_dev)

## Tool Ownership

Crucible owns OS packages, desktop apps, services, and Omarchy setup. Dotfiles
owns configuration, skills, and a separate mise manifest for personally managed
portable CLIs. Do not add a tool to both installation lists.

The shared policy and inventory live in
[dotfiles: tool management](https://github.com/martinmose/.dotfiles/blob/main/docs/tool-management.md)
(locally: `~/.dotfiles/docs/tool-management.md`). After dotfiles deployment,
inspect `mise ls --current` and run `mise install` to install the declared tools;
for only Agent Browser, use `mise install npm:agent-browser`.

## Prerequisites

- Omarchy 4.0 or later (see installation guide below)

## Arch Linux + Omarchy Installation

First, install Arch Linux and Omarchy following the [Getting Started guide](https://manuals.omamix.org/2/the-omarchy-manual/50/getting-started). This will give you the base Omarchy system.

Once you have Omarchy running, this tool adds my personal customizations and additional packages on top of that foundation.

## Setup

### Cloning Repository

1. Authenticate with GitHub:
```bash
gh auth login
```

2. Clone this repository:
```bash
gh repo clone martinmose/crucible-omarchy
```

3. Navigate to the directory:
```bash
cd crucible-omarchy
```

4. Once everything is set up, switch to SSH for git operations:
```bash
git remote set-url origin git@github.com:martinmose/crucible-omarchy.git
```

5. Also switch the dotfiles repository to SSH:
```bash
cd ~/.dotfiles
git remote set-url origin git@github.com:martinmose/.dotfiles.git
```

### Running the Setup

1. Run the main setup script:

```bash
./run.sh
```

This interactive script will let you choose what to do:
- **Full setup**: Remove unwanted defaults + install additions + plugins + dotfiles + keyd
- **Remove defaults only**: Clean up Omarchy packages you don't want
- **Install additions only**: Add your preferred packages
- **Install plugins only**: Add and enable the Omarchy shell plugins listed in `plugins.conf`
- **Setup dotfiles only**: Configure personal dotfiles (managed with [chezmoi](https://www.chezmoi.io/))
- **Setup keyd only**: Install the keyd config for Danish character shortcuts (see [keyd-setup.md](docs/keyd-setup.md))

## Post-Setup Configuration

#### Secure Boot + Windows Dual-Boot

If you use Omarchy with Windows and want Secure Boot enabled for both, see `docs/secure-boot-omarchy-dualboot.md`.

### 1Password Setup

After installation, complete the 1Password configuration:

1. **Login to 1Password**: Sign in with your account credentials
2. **Enable SSH Agent**: 
   - Go to **Settings** → **Developer**
   - Enable **Use the SSH agent**
   - Optionally enable **Display key names when authorizing connections**
3. **Enable CLI Access**: 
   - Go to **Settings** → **Developer**
   - Enable **Connect with 1Password CLI**

This allows you to store SSH keys in 1Password and use them automatically for Git operations, plus enables CLI integration for password management.

### Brave Browser Setup

After installation, set up Brave sync to synchronize your browser data:

1. Open Brave Browser
2. Go to **Settings** → **Sync**
3. Set up sync and enable synchronization for:
   - Extensions
   - History
   - Settings
   - Open tabs
   - Saved tab groups

### Atuin Setup

The dotfiles turn on `auto_sync` for Atuin, but shell history only syncs after you log in:

1. On a machine that already syncs, print the encryption key:
```bash
atuin key
```
2. On the new machine, log in. It asks for your password and that key:
```bash
atuin login -u <username>
atuin sync
```

Without the same key, the history from your other machines can't be decrypted.

### Obsidian Setup

After installation, remember to login to Obsidian to sync your notes:

1. Open Obsidian
2. Sign in with your Obsidian account
3. Enable sync to access your existing vaults and notes

### Tailscale Setup

After installation, configure Tailscale for secure remote access:

1. Start and authenticate Tailscale with SSH access in one command:
```bash
sudo tailscale up --ssh && sudo tailscale status
```
   Or if you just want to enable SSH:
```bash
sudo tailscale up --ssh
```
2. Follow the authentication link in your terminal
3. Sign in with your Tailscale account to connect this device to your network

### Containers (Podman and Docker)

`install-additions.sh` asks which container engines a machine gets: Podman only, Docker only, or both (the default). Podman runs as your user without sudo or the docker group, so agents can use it; Podman Desktop provides the GUI. Docker is Omarchy's own, kept behind sudo, for setups that must behave like servers running Docker. Choosing Podman only removes Omarchy's Docker. See [podman-setup.md](docs/podman-setup.md) for the socket, compose, GPU and Docker details.

### FIDO2 Security Keys (YubiKey)

If you opted into FIDO2 during setup, `sudo` and polkit prompts accept a touch of the registered key or your password. Omarchy's setup registers one key; see [fido2-setup.md](docs/fido2-setup.md) for adding backup keys, verifying and removing it.

### Danish Character Setup

For Danish character shortcuts using Alt key combinations, see [keyd-setup.md](docs/keyd-setup.md) for configuration details.

### Python Tooling (uv)

`uv` is installed instead of `pip`, and Neovim uses `basedpyright` via Mason. See [python-tooling.md](docs/python-tooling.md) for the migration steps on an existing machine.

### Elgato Stream Deck and XLR (OpenDeck, OpenXLR)

If you opted into Elgato tools during setup, OpenDeck (Stream Deck) and OpenXLR (Wave XLR / XLR Dock) are installed, the OpenXLR daemon is enabled and its Stream Deck plugin is registered with OpenDeck. See [elgato-setup.md](docs/elgato-setup.md) for the manual steps and the replug note.

### WireView Pro II (GPU Power Monitor)

If you opted into WireView tools during setup, `wireviewd` is enabled and the `wireview_hwmon` module exposes per-pin voltage, current, power and temperatures to `sensors` and `/sys/class/hwmon`. See [wireview-setup.md](docs/wireview-setup.md) for the manual steps and security notes.

### Cooling (liquidctl, LACT, CoolerControl)

If you opted into cooling tools during setup, liquidctl, LACT and CoolerControl are installed and the `lactd` and `coolercontrold` daemons are enabled. CoolerControl opens as a web app (https://localhost:11987) because its native window does not render on NVIDIA under Wayland. See [cooling-setup.md](docs/cooling-setup.md) for the packaging details, manual steps and removal.

### Mosh over Tailscale (Moshi on iOS)

If you opted into mosh during setup, `sshd` runs with key-only logins, SSH and mosh are open on `tailscale0` only, and Tailscale SSH is turned off once `~/.ssh/authorized_keys` has a key, because Moshi cannot start `mosh-server` through Tailscale SSH. Add one public key per client device to `authorized_keys` before relying on it. Clients that used Tailscale SSH before will see a changed host key. To go back, run `sudo tailscale set --ssh=true`.

## Customization

### Adding Web Apps

You can add custom web applications that will be installed as desktop applications. Web apps are defined in the `additional-packages.conf` file in the `WEBAPPS` array.

**Format:**
```bash
WEBAPPS=(
  "App Name|URL|Icon URL"
  "App Name|URL|Icon URL|Custom launch command"
)
```

The optional fourth field replaces the default `omarchy-launch-webapp <url>` launch command, e.g. `webapp-brave <url>` to open the app in a specific browser.

**Example:**
```bash
WEBAPPS=(
  "Proton Mail|https://mail.proton.me|https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/proton-mail.png"
  ...
)
```

**Finding Icons:**
Icons can be found at [Dashboard Icons](https://dashboardicons.com/). Use the CDN URL format: `https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/[icon-name].png`

### Omarchy Plugins

Omarchy 4 has a plugin system for the shell (bar widgets, panels, services). The plugins to install are listed in `plugins.conf` and installed by `./scripts/install-plugins.sh` (also part of the full setup).

**Format:**
```bash
PLUGINS=(
  "plugin-id|git-url|scope|post-install"
)
```

- `plugin-id`: the `id` from the plugin's `manifest.json`. Used to detect an existing install under `~/.config/omarchy/plugins/<id>`.
- `git-url`: the repo passed to `omarchy plugin add`.
- `scope`: `all` installs on every machine without asking. `optional` prompts with `[y/N]` so a machine can skip it.
- `post-install`: optional script inside the plugin directory to run once after a fresh install (for example `setup`). Leave empty for none.

**Example:**
```bash
PLUGINS=(
  "zeru.portwatch|https://github.com/ZerubbabelT/portwatch.git|all|"
  "io.github.thisisgm.omapods|https://github.com/thisisgm/omarchy-pods.git|optional|setup"
)
```

Plugins are enabled after install and placed in the bar section their manifest declares as default. The script is idempotent: plugins already present are left alone, only re-enabled if needed. Update installed plugins with `omarchy plugin update` and remove one with `omarchy plugin remove <id>`.

Currently configured:
- [Port Watch](https://github.com/ZerubbabelT/portwatch): listening ports and dev servers in the bar, with a kill button per row. Installed everywhere.
- [AirPods](https://github.com/thisisgm/omarchy-pods): per-pod and case battery plus listening modes. Optional, since it only makes sense on machines with Bluetooth and AirPods. Its `setup` script builds the bundled librepods daemon into `~/.local` and enables `librepods.service`.

## Known Issues

### 1Password Developer Mode
The current version doesn't support the rich approval prompt which is enabled by default. If you experience issues with 1Password SSH agent authentication, try disabling the rich approval prompt in 1Password settings under **Settings** → **Developer** → **Rich approval prompt**.

### OBS with Nvidia Blackwell GPUs
If you experience issues with OBS on Nvidia Blackwell GPUs, this can likely be fixed by installing the open-source Nvidia drivers:

```bash
sudo pacman -S nvidia-open linux linux-headers nvidia-utils nvtop
```

**Important:** Use HDMI instead of DisplayPort for better compatibility.

If issues persist, check the Omarchy Discord for additional troubleshooting steps.

## TODO

- Check if wl-clipboard is already installed by default in Omarchy before adding to packages
