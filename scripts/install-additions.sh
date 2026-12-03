#!/bin/bash

print_logo() {
    cat <<"EOF"
    ______                _ __    __     
   / ____/______  _______(_) /_  / /__   
  / /   / ___/ / / / ___/ / __ \/ / _ \  
 / /___/ /  / /_/ / /__/ / /_/ / /  __/  Omarchy Additional Tool
 \____/_/   \__,_/\___/_/_.___/_/\___/   by: martinmose 

EOF
}

# Clear screen and show logo
clear
print_logo

# Exit on any error
set -euo pipefail

source "$(dirname "$0")/utils.sh"

if [ ! -f "$(dirname "$0")/../additional-packages.conf" ]; then
    echo "Error: additional-packages.conf not found!"
    exit 1
fi

source "$(dirname "$0")/../additional-packages.conf"

required_omarchy_commands=(
    omarchy-webapp-install
    omarchy-theme-set
    omarchy-font-set
    omarchy-install-terminal
    omarchy-mise-install
    omarchy-pkg-add
)

for command in "${required_omarchy_commands[@]}"; do
    if ! command -v "$command" &>/dev/null; then
        echo "Error: Required Omarchy command not found: $command"
        exit 1
    fi
done

echo "Starting system setup..."

legacy_packages=()
for package in "${LEGACY_PACKAGES[@]}"; do
    if is_exact_package_installed "$package"; then
        legacy_packages+=("$package")
    fi
done

if [ ${#legacy_packages[@]} -gt 0 ]; then
    echo "Removing packages replaced by Omarchy 4 equivalents: ${legacy_packages[*]}"
    sudo pacman -Rns --noconfirm "${legacy_packages[@]}"
fi

echo "Updating system..."
omarchy update -y

echo "Installing system utilities..."
install_packages "${SYSTEM_UTILS[@]}"

# Change default shell to ZSH if it's installed and not already default
if is_installed "zsh" && [ "$SHELL" != "$(which zsh)" ]; then
    echo "Changing default shell to ZSH..."
    chsh -s $(which zsh) || echo "Warning: Failed to change shell to ZSH. You may need to run: chsh -s \$(which zsh)"
else
    echo "ZSH is already the default shell or not installed"
fi

echo "Installing ai tools..."

# Omarchy declares node as a lazy mise tool, so a clean machine has none
# installed. mise will not install it as a dependency of an npm: tool (fails
# with "failed to resolve configured install dependency 'node@latest' ...
# while offline"), so install it explicitly first.
echo "Installing mise-managed node (needed by npm: tools)..."
mise install node

for entry in "${MISE_AI_TOOLS[@]}"; do
    read -r package command <<<"$entry"
    command=${command:-$package}
    echo "Installing mise-managed AI tool: $package (as $command)"
    omarchy-mise-install "$package" "$command"
    MISE_MINIMUM_RELEASE_AGE=0 mise use -g "$package"
done

echo "Installing development tools..."
echo "  - Language tools..."
install_packages "${DEV_TOOLS_LANGUAGES[@]}"

# Setup Rust after installing rustup
if is_installed "rustup" && ! rustup show &>/dev/null; then
    echo "Setting up Rust toolchain..."
    rustup default stable
fi

echo "  - Neovim tools..."
install_packages "${DEV_TOOLS_NVIM[@]}"

# Container engines: Podman (rootless, what agents use), Omarchy's Docker
# (behind sudo, matches the servers), or both. See docs/podman-setup.md.
echo ""
echo "Container engines:"
echo "  1) Podman only (rootless; removes Omarchy's Docker)"
echo "  2) Docker only (Omarchy's, needs sudo)"
echo "  3) Both"
read -p "Which container engines? [1-3, default 3]: " container_choice
case "${container_choice:-3}" in
1) use_podman=true; use_docker=false ;;
2) use_podman=false; use_docker=true ;;
*) use_podman=true; use_docker=true ;;
esac

if [ "$use_podman" = true ]; then
    echo "  - Podman..."
    install_packages "${CONTAINER_TOOLS[@]}"

    # Configure rootless Podman: user API socket (Podman Desktop and the dotfiles'
    # lazydocker-podman talk to it), restart unit (honours restart policies on boot)
    # and linger (user units run without an active login session).
    echo "Configuring rootless Podman..."

    # Rootless Podman needs a subordinate UID/GID range. useradd normally
    # creates one (login.defs SUB_UID_COUNT), so this only fires on accounts
    # that predate that default.
    if ! grep -q "^$USER:" /etc/subuid 2>/dev/null || ! grep -q "^$USER:" /etc/subgid 2>/dev/null; then
        echo "Adding subordinate UID/GID range for $USER..."
        sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$USER" || echo "Warning: Failed to add subuid/subgid range"
    fi

    systemctl --user enable --now podman.socket || echo "Warning: Failed to enable podman.socket"
    systemctl --user enable podman-restart.service || echo "Warning: Failed to enable podman-restart.service"
    loginctl enable-linger "$USER" || echo "Warning: Failed to enable linger for $USER"
fi

if [ "$use_docker" = true ]; then
    # Omarchy installs Docker as a base package; this restores it where an
    # earlier Podman-only run removed it. No docker group: it is root-equivalent,
    # so Docker stays behind sudo as Omarchy intends.
    echo "  - Docker..."
    install_packages "${DOCKER_TOOLS[@]}"
    sudo systemctl enable --now docker.socket || echo "Warning: Failed to enable docker.socket"
else
    docker_installed=()
    for pkg in "${DOCKER_TOOLS[@]}"; do
        if is_exact_package_installed "$pkg"; then
            docker_installed+=("$pkg")
        fi
    done
    if [ ${#docker_installed[@]} -gt 0 ]; then
        # Stop the units first so pacman leaves no dangling sockets.target.wants links.
        echo "Removing Omarchy's Docker: ${docker_installed[*]}"
        sudo systemctl disable --now docker.socket docker.service 2>/dev/null || true
        yay -Rns --noconfirm "${docker_installed[@]}"
    fi
fi

# GPU access inside containers. The Arch package ships a pacman hook that
# generates the CDI spec /etc/cdi/nvidia.yaml (Podman: --device
# nvidia.com/gpu=0) on install and on every driver update. Docker's
# `--gpus` and compose GPU reservations also need the runtime registered.
if command -v nvidia-smi &>/dev/null; then
    echo "NVIDIA GPU detected, installing container toolkit..."
    install_packages nvidia-container-toolkit
    if [ "$use_docker" = true ]; then
        sudo nvidia-ctk runtime configure --runtime=docker
        sudo systemctl restart docker || echo "Warning: Failed to restart docker"
    fi
fi

echo "Installing applications..."
install_packages "${APPLICATIONS[@]}"

# Brave and Brave Origin: no Cast discovery, so no mDNS listener on :5353.
# Root-owned, so Omarchy's policy refresh (it purges non-root files) keeps it.
echo "Disabling Brave Media Router (Cast)..."
sudo install -d -m 0755 /etc/brave/policies/managed
echo '{"EnableMediaRouter": false}' | sudo tee /etc/brave/policies/managed/media-router.json >/dev/null

# Optional installs
echo ""
echo "Optional packages:"
echo "-------------------"

# Optional: Android development tools
if [ ${#DEV_TOOLS_ANDROID[@]} -gt 0 ]; then
    read -p "Would you like to install Android development tools (Android Studio, ktlint, cargo-ndk)? [y/N]: " install_android
    if [[ "$install_android" =~ ^[Yy]$ ]]; then
        echo "Installing Android development tools..."
        install_packages "${DEV_TOOLS_ANDROID[@]}"
        CARGO_PACKAGES+=("${DEV_TOOLS_ANDROID_CARGO[@]}") # installed by the cargo step below
    else
        echo "Skipping Android development tools."
    fi
fi

# Optional: Elgato tools (Stream Deck via OpenDeck, XLR interfaces via OpenXLR)
if [ ${#ELGATO_TOOLS[@]} -gt 0 ]; then
    read -p "Would you like to install Elgato tools (OpenDeck for Stream Deck, OpenXLR for Wave XLR / XLR Dock)? [y/N]: " install_elgato
    if [[ "$install_elgato" =~ ^[Yy]$ ]]; then
        echo "Installing Elgato tools..."
        install_packages "${ELGATO_TOOLS[@]}"

        if is_installed "openxlr"; then
            echo "Enabling OpenXLR daemon..."
            systemctl --user enable --now openxlr-daemon || echo "Warning: Failed to enable user service openxlr-daemon"

            # OpenXLR ships a Stream Deck plugin that OpenDeck only picks up
            # from its user plugin directory.
            openxlr_plugin="/usr/share/openxlr/com.emaspa.openxlr.sdPlugin"
            opendeck_plugins="$HOME/.config/opendeck/plugins"
            if is_installed "opendeck" && [ -d "$openxlr_plugin" ] && [ ! -d "$opendeck_plugins/$(basename "$openxlr_plugin")" ]; then
                echo "Installing OpenXLR plugin for OpenDeck..."
                mkdir -p "$opendeck_plugins"
                cp -r "$openxlr_plugin" "$opendeck_plugins/" || echo "Warning: Failed to copy OpenXLR plugin for OpenDeck"
            fi

            echo "Note: replug the Elgato XLR interface once so the udev rule applies."
        fi
    else
        echo "Skipping Elgato tools."
    fi
fi

# Optional: Cooling tools (fan/pump control)
if [ ${#COOLING_TOOLS[@]} -gt 0 ]; then
    read -p "Would you like to install cooling tools (liquidctl, LACT, CoolerControl)? [y/N]: " install_cooling
    if [[ "$install_cooling" =~ ^[Yy]$ ]]; then
        echo "Installing cooling tools..."
        install_packages "${COOLING_TOOLS[@]}"

        if is_installed "lact"; then
            echo "Enabling LACT daemon..."
            sudo systemctl enable --now lactd || echo "Warning: Failed to enable lactd"
        fi

        if [ ${#COOLERCONTROL_TOOLS[@]} -gt 0 ]; then
            echo "Installing CoolerControl..."
            if pacman -Si "${COOLERCONTROL_TOOLS[@]}" &>/dev/null; then
                install_packages "${COOLERCONTROL_TOOLS[@]}"
            else
                # Omarchy's stable mirror is a dated Arch snapshot that predates
                # CoolerControl in extra. Install the signed packages straight
                # from Arch; pacman verifies them with archlinux-keyring, and the
                # mirror's copy takes over once the snapshot moves past it.
                missing=()
                for pkg in "${COOLERCONTROL_TOOLS[@]}"; do
                    is_installed "$pkg" || missing+=("https://archlinux.org/packages/extra/x86_64/$pkg/download/")
                done
                if [ ${#missing[@]} -gt 0 ]; then
                    echo "  Not in the Omarchy mirror yet; installing from archlinux.org..."
                    sudo pacman -U --needed --noconfirm "${missing[@]}" ||
                        echo "Warning: Failed to install CoolerControl from archlinux.org"
                fi
            fi
            if is_installed "coolercontrold"; then
                echo "Enabling CoolerControl daemon..."
                sudo systemctl enable --now coolercontrold || echo "Warning: Failed to enable coolercontrold"
            fi

            # The native GUI embeds Qt WebEngine, which renders garbage (Vulkan
            # fallback, no GBM) or a blank window on NVIDIA under Wayland. The
            # daemon serves the same UI, so point the launcher at it instead.
            if is_installed "coolercontrol"; then
                echo "Pointing the CoolerControl launcher at the daemon's web UI..."
                mkdir -p "$HOME/.local/share/applications"
                cat >"$HOME/.local/share/applications/org.coolercontrol.CoolerControl.desktop" <<'DESKTOP'
[Desktop Entry]
Name=CoolerControl
Comment=Monitor and control your cooling device
Exec=omarchy-launch-webapp https://localhost:11987/
Terminal=false
Type=Application
Icon=org.coolercontrol.CoolerControl
Categories=Utility;
Keywords=cooling;fan control;pump control
StartupNotify=true
DESKTOP
            fi
        fi
    else
        echo "Skipping cooling tools."
    fi
fi

# Optional: WireView Pro II (GPU power monitor exposed through hwmon)
if [ ${#WIREVIEW_TOOLS[@]} -gt 0 ]; then
    read -p "Would you like to install WireView tools (Thermal Grizzly WireView Pro II GPU power monitor)? [y/N]: " install_wireview
    if [[ "$install_wireview" =~ ^[Yy]$ ]]; then
        echo "Installing WireView tools..."
        install_packages "${WIREVIEW_TOOLS[@]}"

        # The unit loads the wireview_hwmon module before the daemon starts.
        if is_installed "wireview-hwmon"; then
            echo "Enabling WireView daemon..."
            sudo systemctl enable --now wireviewd || echo "Warning: Failed to enable wireviewd"
        fi
    else
        echo "Skipping WireView tools."
    fi
fi

# Optional: mosh over Tailscale (OpenSSH with keys replaces Tailscale SSH)
if [ ${#MOSH_TOOLS[@]} -gt 0 ]; then
    read -p "Would you like to set up mosh over Tailscale (OpenSSH with keys instead of Tailscale SSH, e.g. for Moshi on iOS)? [y/N]: " install_mosh
    if [[ "$install_mosh" =~ ^[Yy]$ ]]; then
        echo "Installing mosh tools..."
        install_packages "${MOSH_TOOLS[@]}"

        # Key-only logins; Arch's sshd allows passwords by default.
        echo "Configuring sshd for key-only logins..."
        printf '%s\n' \
            "# Written by crucible-omarchy: key-only logins, ufw limits port 22 to the tailnet" \
            "PasswordAuthentication no" \
            "PermitRootLogin no" | sudo tee /etc/ssh/sshd_config.d/50-local.conf >/dev/null
        sudo ssh-keygen -A

        # SSH and mosh from the tailnet only; Omarchy's ufw drops other input.
        if command -v ufw &>/dev/null; then
            sudo ufw allow in on tailscale0 to any port 22 proto tcp comment "ssh over tailnet"
            sudo ufw allow in on tailscale0 to any port 60000:61000 proto udp comment "mosh over tailnet"
        fi

        if sudo sshd -t; then
            sudo systemctl enable --now sshd || echo "Warning: Failed to enable sshd"
        else
            echo "Warning: sshd config test failed, not starting sshd"
        fi

        # Tailscale SSH answers port 22 on the tailnet ahead of sshd. Turn it off
        # only when a key can log in, so the machine stays reachable.
        if [ -s "$HOME/.ssh/authorized_keys" ]; then
            sudo tailscale set --ssh=false || echo "Warning: Failed to turn off Tailscale SSH"
        else
            echo "Note: add client public keys to ~/.ssh/authorized_keys, then run: sudo tailscale set --ssh=false"
        fi
    else
        echo "Skipping mosh tools."
    fi
fi

# Optional: FIDO2 security key (e.g. YubiKey) for sudo and polkit. Omarchy's
# setup installs libfido2 and pam-u2f, registers the plugged-in key and adds it
# as sufficient auth, so the password still works. It registers one key; see
# docs/fido2-setup.md for adding more.
read -p "Would you like to set up a FIDO2 security key (e.g. YubiKey) for sudo and polkit? Plug it in first. [y/N]: " setup_fido2
if [[ "$setup_fido2" =~ ^[Yy]$ ]]; then
    echo "Setting up FIDO2 security key..."
    omarchy-setup-security-fido2 || echo "Warning: FIDO2 setup failed. Plug in the key and run: omarchy setup security fido2"
else
    echo "Skipping FIDO2 security key."
fi

# Install pnpm global packages
if [ ${#PNPM_PACKAGES[@]} -gt 0 ] && command -v pnpm &>/dev/null; then
    echo "Installing pnpm global packages..."
    export PNPM_HOME="${PNPM_HOME:-$HOME/.local/share/pnpm}"
    export PATH="$PNPM_HOME:$PNPM_HOME/bin:$PATH"
    export PNPM_CONFIG_GLOBAL_BIN_DIR="$PNPM_HOME"
    for package in "${PNPM_PACKAGES[@]}"; do
        echo "Installing pnpm package: $package"
        pnpm add -g "$package" || echo "Warning: Failed to install pnpm package $package"
    done
fi

# Install Cargo packages
if [ ${#CARGO_PACKAGES[@]} -gt 0 ] && command -v cargo &>/dev/null; then
    echo "Installing Cargo packages..."
    for package in "${CARGO_PACKAGES[@]}"; do
        echo "Installing cargo package: $package"
        cargo install "$package" || echo "Warning: Failed to install cargo package $package"
    done
fi

# Enable and start services
if [ ${#SERVICES[@]} -gt 0 ]; then
    echo "Enabling and starting services..."
    for service in "${SERVICES[@]}"; do
        echo "Enabling service: $service"
        sudo systemctl enable --now "$service" || echo "Warning: Failed to enable $service"
    done
fi

# Enable and start user services
if [ ${#USER_SERVICES[@]} -gt 0 ]; then
    echo "Enabling and starting user services..."
    for service in "${USER_SERVICES[@]}"; do
        if is_installed "${service}" || is_installed "${service}-bin"; then
            echo "Enabling user service: $service"
            systemctl --user enable --now "$service" || echo "Warning: Failed to enable user service $service"
        fi
    done
fi

# Install web apps using web2app
if [ ${#WEBAPPS[@]} -gt 0 ]; then
    echo "Installing web apps..."
    for webapp in "${WEBAPPS[@]}"; do
        # Parse pipe-separated format: AppName|AppURL|IconURL[|CustomExec]
        IFS='|' read -r app_name app_url icon_url custom_exec <<<"$webapp"

        if [ -n "$app_name" ] && [ -n "$app_url" ] && [ -n "$icon_url" ]; then
            echo "Installing web app: $app_name"
            omarchy-webapp-install "$app_name" "$app_url" "$icon_url" "$custom_exec" || echo "Warning: Failed to install $app_name"
        else
            echo "Warning: Invalid webapp format: $webapp"
        fi
    done
fi

# Initialize gnome-keyring if it was installed
# This creates a default keyring with no password (auto-unlock on login)
# If you want password protection, you can manually reinitialize later with:
# secret-tool store --label="test" test test (and set a password in the dialog)
# secret-tool clear test test
if is_installed "gnome-keyring"; then
    echo "Initializing gnome-keyring..."
    if command -v secret-tool &>/dev/null; then
        # Create keyring with no password (auto-unlock)
        echo "test" | secret-tool store --label="test" test test 2>/dev/null || true
        secret-tool clear test test 2>/dev/null || true
        echo "Keyring initialized (auto-unlock on login)"
    fi
fi

# Add a Nord background as a user-owned Gruvbox override
nord_bg="${OMARCHY_PATH:-/usr/share/omarchy}/themes/nord/backgrounds/1-city-view.png"
gruvbox_bg_dir="$HOME/.config/omarchy/backgrounds/gruvbox"
gruvbox_nord_bg="$gruvbox_bg_dir/1-city-view.png"

if [ -f "$nord_bg" ] && [ ! -f "$gruvbox_nord_bg" ]; then
    echo "Adding Nord background to Gruvbox theme..."
    mkdir -p "$gruvbox_bg_dir"
    cp "$nord_bg" "$gruvbox_nord_bg" || echo "Warning: Failed to copy Nord background"
else
    echo "Nord background already exists in Gruvbox theme or source not found"
fi

# Set Omarchy theme
echo "Setting Gruvbox theme..."
omarchy-theme-set Gruvbox || echo "Warning: Failed to set theme"

# Set Omarchy font
echo "Setting FiraCode font..."
if [[ $(fc-match -f '%{family}\n' monospace | head -n1) != "FiraCode Nerd Font" ]]; then
    omarchy-font-set "FiraCode Nerd Font" || echo "Warning: Failed to set font"
else
    echo "FiraCode is already the default font."
fi

# Install Ghostty terminal as the last step
echo "Checking Ghostty terminal..."
if [[ ! -f "$HOME/.config/xdg-terminals.list" ]] ||
    ! grep -Fxq "com.mitchellh.ghostty.desktop" "$HOME/.config/xdg-terminals.list"; then
    echo "Installing and setting Ghostty as default terminal..."
    omarchy-install-terminal ghostty || echo "Warning: Failed to install Ghostty terminal"
else
    echo "Ghostty is already the default terminal, skipping installation prompt."
    # Just ensure the package is installed without changing settings
    omarchy-pkg-add ghostty 2>/dev/null || true
fi

echo "Setup complete! You may want to reboot your system."
