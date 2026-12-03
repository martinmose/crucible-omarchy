# Podman Setup

[Podman](https://podman.io/) is a daemonless, rootless container engine. It is used on this machine next to Omarchy's Docker so that container commands work as a normal user without `sudo` or membership in the `docker` group (which is effectively passwordless root). This matters when AI agents need to spin up and test containers. See [Docker next to Podman](#docker-next-to-podman).

Podman, Podman Desktop and podman-compose are all Apache 2.0 licensed and hosted by the CNCF.

## Installation

`scripts/install-additions.sh` asks which container engines to install: `1` Podman only (removes Omarchy's Docker), `2` Docker only, `3` both (default). Podman comes from the `CONTAINER_TOOLS` array in `additional-packages.conf`, Docker from `DOCKER_TOOLS`. For Podman the script then enables the user socket, the restart unit and linger; for Docker it enables `docker.socket` and, on NVIDIA machines, registers the NVIDIA runtime.

Manual install if needed:

```bash
yay -S podman podman-compose podman-desktop
systemctl --user enable --now podman.socket
systemctl --user enable podman-restart.service
loginctl enable-linger "$USER"
```

The dotfiles provide the rest:

- `~/.config/containers/registries.conf` sets `docker.io` as the default registry, so short image names like `jellyfin/jellyfin` resolve without an interactive prompt (a prompt would break agents and scripts).
- `lazydocker-podman` (Super+Shift+D) runs lazydocker against the Podman user socket. `docker` is the real Docker CLI and talks to the root daemon.

## GPU containers

On machines with an NVIDIA GPU the install script also adds `nvidia-container-toolkit`. Its pacman hook generates the CDI spec at `/etc/cdi/nvidia.yaml` on install and regenerates it on every driver update. Pass the GPU with the same flag under Podman and Docker:

```bash
podman run --rm --device nvidia.com/gpu=0 docker.io/library/ubuntu nvidia-smi
```

The dotfiles `serve.sh` (SGLang profile) uses this flag and picks Podman automatically when it is installed.

## Rootless prerequisites

Rootless Podman needs a subordinate UID/GID range for your user. `useradd` creates one by default on Arch, and the install script adds one if it is missing. Verify with:

```bash
grep "$USER" /etc/subuid /etc/subgid
```

If either line is missing:

```bash
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$USER"
podman system migrate
```

## Daily use

```bash
# Same commands as Docker
podman ps
podman logs -f <container>
podman compose -f compose.yaml up -d
podman compose -f compose.yaml down -v

# Quick look at an image without any files
podman run --rm -p 8080:8080 docker.io/searxng/searxng

# Clean up stopped containers, dangling images and unused volumes
podman system prune
```

Persistent services live in `~/dev/containers`, one directory per service with a `compose.yaml`, driven by `manage-containers.sh`.

## GUI and TUI

- **Podman Desktop**: launch from the app menu. It connects to the user socket automatically.
- **lazydocker**: `lazydocker-podman` (Super+Shift+D) for Podman; `sudo lazydocker` for Docker.

## Useful Commands

```bash
# Socket and restart unit status
systemctl --user status podman.socket
systemctl --user status podman-restart.service

# Verify the socket answers
podman --remote info

# Fix host file ownership for a rootless bind mount (runs inside the user namespace)
podman unshare chown -R 1000:1000 ./config
```

## Gotchas

- **Ports below 1024** are not bindable rootless by default. Only needed for services on 80/443:
  ```bash
  echo 'net.ipv4.ip_unprivileged_port_start=80' | sudo tee /etc/sysctl.d/99-podman-ports.conf
  sudo sysctl --system
  ```
- **Bind-mount ownership**: files written by root inside a container appear owned by your user on the host. Files written by another in-container UID appear as high UIDs from the subuid range. Use `podman unshare` to inspect or fix them, or add `:U` to the volume mount.
- **Compose files that mount `/var/run/docker.sock`** (Traefik, Portainer) must point at `$XDG_RUNTIME_DIR/podman/podman.sock` instead.
- **`restart: unless-stopped` on boot** only works because `podman-restart.service` and linger are enabled. Without them, rootless containers stay down after a reboot.
- **Do not install `podman-docker`**. It conflicts with the `docker` package.

## Docker next to Podman

Omarchy's Docker stays installed. Podman is for everyday containers and agents;
Docker is for setups that must behave like the servers, which run Docker (for
example the local inference playground, whose compose files follow Zeldoc's).

Omarchy deliberately keeps the user out of the `docker` group because the group
is root-equivalent, and gates Docker behind sudo or a polkit prompt instead. Keep
it that way: `docker` needs `sudo`, and nothing running as your user gets root
through it. Do not use Setup > Security > Sudoless Docker.

| Omarchy piece | Behaviour |
| --- | --- |
| `docker.socket` enabled | Socket-activated root daemon; `sudo docker ...` starts it on first use. |
| `ufw-docker` + DNS rules in `after.rules` | Stops Docker containers from bypassing the firewall. Rootless Podman uses pasta, so its published ports hit the host like any process and ufw's default deny applies; expose a service on the LAN with `sudo ufw allow <port>`. |
| Super+Shift+D | Rebound in the dotfiles (`hypr/bindings.lua`) to `lazydocker-podman`, which points lazydocker at the Podman socket. |
| Docker app entry | `Docker.desktop` (lazydocker as root against Docker) is in the `WEBAPPS` removal list; the post-update hook removes it again after `omarchy-refresh-applications` re-creates it. |

GPUs in Docker need the NVIDIA runtime registered with the daemon, which
Omarchy's NVIDIA setup does on install:

```bash
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
sudo docker run --rm --gpus all docker.io/library/ubuntu nvidia-smi
```

Nothing in Omarchy touches `~/.config/containers` or the Podman user units.

### Restoring Docker on a machine where Crucible removed it

Crucible used to uninstall Docker. On such a machine, reinstall Omarchy's
packages, re-enable the socket and register the NVIDIA runtime:

```bash
sudo pacman -S --needed docker docker-buildx docker-compose ufw-docker
sudo systemctl enable --now docker.socket
sudo nvidia-ctk runtime configure --runtime=docker   # NVIDIA machines only
sudo systemctl restart docker
```

`/etc/docker/daemon.json` and the `ufw-docker` rules in `/etc/ufw/after.rules`
survive the removal, so they are already in place.

## Handing Jellyfin over to Podman

Directories previously written by the Docker daemon are owned by root. Hand them back to your user before starting the service under Podman:

```bash
sudo chown -R "$USER:$USER" ~/dev/containers/jellyfin/config ~/dev/containers/jellyfin/cache
```

## Servers

Servers running GPU workloads keep Docker. Compose files, images and the mental model are the same, so a service prototyped here deploys there unchanged. The tool follows the machine, the compose file follows the project.
