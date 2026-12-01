#!/usr/bin/env bash
set -euo pipefail

print_logo() {
    cat <<"EOF"
    ______                _ __    __     
   / ____/______  _______(_) /_  / /__   
  / /   / ___/ / / / ___/ / __ \/ / _ \  
 / /___/ /  / /_/ / /__/ / /_/ / /  __/  Dotfiles Setup Tool
 \____/_/   \__,_/\___/_/_.___/_/\___/   by: martinmose 

EOF
}

clear
print_logo

REPO_USER="martinmose"
REPO_NAME=".dotfiles"
DOTFILES_DIR="$HOME/$REPO_NAME"

echo "Setting up personal dotfiles..."

# Ensure chezmoi is installed
if ! command -v chezmoi >/dev/null 2>&1; then
    echo "Installing chezmoi..."
    yay -S --noconfirm chezmoi
fi

# Clone or update the dotfiles repository
if [[ -d "$DOTFILES_DIR" ]]; then
    echo "Repository '$REPO_NAME' already exists. Pulling latest changes..."
    git -C "$DOTFILES_DIR" pull origin main
else
    echo "Cloning dotfiles repository..."
    gh repo clone "$REPO_USER/$REPO_NAME" "$DOTFILES_DIR"
fi

# Create chezmoi config pointing to the repo
mkdir -p "$HOME/.config/chezmoi"
if [[ ! -f "$HOME/.config/chezmoi/chezmoi.toml" ]]; then
    cat > "$HOME/.config/chezmoi/chezmoi.toml" << 'EOF'
sourceDir = "~/.dotfiles"
EOF
    echo "Created chezmoi config at ~/.config/chezmoi/chezmoi.toml"
fi

# Secrets the templates need. They live in the gitignored ~/.dotfiles/.env
# (zsh sources it via conf.d/env.zsh), so a fresh clone has none and chezmoi
# fails rendering e.g. the Pi web-search config. Load .env, and ask for any
# missing key once, storing it in .env (mode 0600) for later applies and shells.
ENV_FILE="$DOTFILES_DIR/.env"
REQUIRED_SECRETS=(ZELDOC_API_KEY)

if [[ -f "$ENV_FILE" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
fi

for name in "${REQUIRED_SECRETS[@]}"; do
    if [[ -z "${!name:-}" ]]; then
        echo ""
        echo "$name is not set (needed by the dotfiles templates)."
        read -rsp "Enter $name (input hidden): " value
        echo ""
        if [[ -z "$value" ]]; then
            echo "Error: $name is required. Add it to $ENV_FILE and re-run."
            exit 1
        fi
        (umask 077 && printf 'export %s=%q\n' "$name" "$value" >>"$ENV_FILE")
        export "$name=$value"
        echo "Saved $name to $ENV_FILE"
    fi
done
chmod 600 "$ENV_FILE" 2>/dev/null || true

# Apply dotfiles
echo "Applying dotfiles with chezmoi..."
chezmoi apply -v

echo ""
echo "Dotfiles installed successfully!"
echo ""
