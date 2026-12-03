# Docker Setup

Docker is Omarchy's own (base packages `docker`, `docker-buildx`,
`docker-compose`, `ufw-docker`, with `docker.socket` enabled). Crucible keeps it
and makes it **sudoless**. Podman is not used and is removed by
`uninstall-defaults.sh`.

## Sudoless Docker

Omarchy keeps users out of the `docker` group because the group is
root-equivalent: the daemon runs as root, so any process running as you could
`docker run -v /:/host ...` and rewrite the host. Crucible adds you to it
anyway, deliberately, so agents and scripts can run containers without a
prompt.

`install-additions.sh` runs `sudo usermod -aG docker "$USER"` and sets Omarchy's
`reboot-required` flag, the same as Omarchy's
`omarchy-setup-security-sudoless-docker` after its confirmation. The group
takes effect after a reboot. To undo it:

```bash
omarchy-remove-security-sudoless-docker
```

With the group in place, Omarchy's Docker TUI (Super+Shift+D, the Docker app
entry) runs lazydocker directly instead of through a polkit prompt.

## GPU containers

On NVIDIA machines the install script adds `nvidia-container-toolkit` and
registers its runtime with Docker:

```bash
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
docker run --rm --gpus all docker.io/library/ubuntu nvidia-smi
```

Compose files request GPUs with `deploy.resources.reservations.devices`
(`driver: nvidia`) or `gpus: all`.

## Firewall

`ufw-docker` and the `allow-docker-dns` rules in `/etc/ufw/after.rules` (from
Omarchy's install) stop published container ports from bypassing ufw. They
survive a removal of the packages, so a reinstall needs nothing extra.

## Moving a machine from Podman

Podman's images, containers and volumes live in `~/.local/share/containers`
and are not touched by the package removal. Before running
`uninstall-defaults.sh`:

1. Recreate anything you need under Docker (`docker compose up -d` from the
   same compose file). Copy data out of Podman volumes first if it matters
   (`podman volume inspect <name>` shows the path).
2. Free the storage: `podman system reset`.

Then run Crucible: `uninstall-defaults.sh` disables Podman's user units and
removes `podman`, `podman-compose` and `podman-desktop`, and
`install-additions.sh` restores Docker, adds the group and registers the NVIDIA
runtime. Reboot for the group. The dotfiles no longer ship Podman config or the
`docker` alias.

## Servers

Servers run Docker too, so compose files, images and the mental model are the
same here and there.
