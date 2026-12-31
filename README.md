# Desktop dotfiles

This chezmoi repository manages user dotfiles for CachyOS and NixOS desktops and detects the ASUS ROG Flow Z13 with AMD Strix Halo for hardware-specific setup. It includes Bash, Niri, Noctalia, Foot, Git, Pi agent settings, wallpapers, and systemd user units. On CachyOS, it also manages system packages and host setup; on NixOS, system packages and host configuration are expected to live in a separate NixOS configuration.

## Install on CachyOS

Use your regular account in an interactive terminal with `sudo` access. The package hook installs Niri and the other desktop packages from your configured Pacman repositories and uses `paru` for missing AUR packages.

```bash
sudo pacman -S --needed chezmoi git
chezmoi init danno99
chezmoi diff
chezmoi apply
```

Review the [package manifest](#package-manifest) and [host setup](#cachyos-host-setup) before applying on another machine. The package hook runs a full system upgrade. To deploy only the dotfiles, use `chezmoi apply --exclude=scripts`. Chezmoi skips the CachyOS hooks on other distributions. On a detected Flow Z13 GZ302, normal apply also runs the [hardware setup](#flow-z13-hardware-setup).

To deploy a single file, pass its destination path to `chezmoi apply`.

```bash
chezmoi diff ~/.bashrc
chezmoi apply ~/.bashrc
```

## Install on NixOS

Manage system packages, DNS, display manager, libvirt, kernel modules, and Flow Z13 boot parameters in your separate NixOS configuration. Chezmoi automatically skips all CachyOS package, host, and hardware scripts on NixOS while deploying the shared dotfiles and Flow Z13 user units.

```bash
chezmoi init danno99
chezmoi diff
chezmoi apply
```

## Package manifest

Edit [`.chezmoidata/packages.yaml`](.chezmoidata/packages.yaml) to manage packages under `packages.cachyos`. Use the published package names.

| Key | Behavior |
| --- | --- |
| `install` | Runs `sudo pacman -Syu --noconfirm` when the list is nonempty. Installs packages that resolve in the configured repositories with `pacman -S --needed`, then uses `paru` for missing packages outside those repositories. Packages already installed from outside the repositories are skipped by this step. |
| `flowZ13` | Adds the Z13 hardware tools, Strix Llama build dependencies, and QEMU/libvirt packages to `install` on a detected Flow Z13 GZ302. |

The [package hook](.chezmoiscripts/run_onchange_before_install-packages.sh.tmpl) runs before chezmoi updates managed dotfiles. It runs on the first apply and when its rendered contents change, including changes to the selected package lists. Use `chezmoi cat` to preview the rendered script.

```bash
chezmoi cat "$HOME/.chezmoiscripts/install-packages.sh"
```

## CachyOS host setup

The [DNS hook](.chezmoiscripts/run_onchange_after_configure-cachyos-dns.sh) and [host setup hook](.chezmoiscripts/run_onchange_after_configure-cachyos-host.sh) run after the dotfiles, with DNS first. Each hook reruns when its own contents change. The new DNS hook runs once on the first apply of this layout.

The DNS hook uses the local `systemd-resolved` stub with Quad9, DNS-over-TLS, and DNSSEC on every connection. It requires `systemd` and a running NetworkManager service. It stops NetworkManager from supplying per-connection DNS, including VPN DNS, and links `/etc/resolv.conf` to the local stub. The bootstrap and package installer run before DNS setup and need working DNS to download packages.

| Area | Behavior |
| --- | --- |
| Ly | Enables `ly@tty2.service` and disables the TTY 2 getty and any other display manager registered as `display-manager.service` for the next boot. Updates existing `animation` and `bigclock` assignments to `matrix` and `en`. The package manifest includes `wayland`. Select a Wayland session in Ly if your desktop provides one. |
| GTK theme | If `gsettings` is installed, sets `gtk-theme` to `adw-gtk3-dark` and `color-scheme` to `prefer-dark` (using `dbus-run-session` when no session bus is active). |
| EasyEffects | If EasyEffects is installed and neither of the user’s EasyEffects output directories contains a JSON preset, downloads and runs the upstream EasyEffects Presets installer from its `master` branch. The hook passes `1` as the installer’s input. |
| Group membership | Adds the current user to any of `render`, `audio`, `video`, and `realtime` that exist and are missing from their memberships. Start a new login session to pick up group changes. |

Some host setup steps report an error or skip a change while the hook continues. Check the output for the specific command if a setting is missing after apply.

## Desktop startup and displays

Niri starts Noctalia and sets the GTK dark-mode preference through `gsettings` at session startup. Both commands are in [`cfg/autostart.kdl`](dot_config/niri/cfg/autostart.kdl). Noctalia's configuration is templated at [`dot_config/noctalia/config.toml.tmpl`](dot_config/noctalia/config.toml.tmpl) so the wallpaper directory resolves from `.chezmoi.homeDir`.

Niri detects connected displays and chooses their preferred modes. Run `niri msg outputs` from the session to check the selected refresh rate and scale. The shared configuration leaves these choices to Niri.

## Flow Z13 hardware setup

On CachyOS, chezmoi checks the DMI product name and selects the [hardware hook](.chezmoiscripts/run_onchange_after_setup-flow-z13.sh) for a ROG Flow Z13 GZ302. The hook runs after the shared setup and dotfiles on the first apply, when the script changes, or when a previous run failed.

- The package hook installs Radeon Vulkan, Z13 tools, and QEMU/libvirt packages in the same run as the shared package list.
- When `virsh` and `/etc/libvirt` are present, sets the libvirt firewall backend to `iptables` if unset, creates `/var/lib/libvirt/images`, and attempts to set `+C` on it on Btrfs. Enables the libvirt service and socket and attempts to start and enable autostart for the existing `default` network. Adds the current user to the `libvirt` group if it exists. Start a new login session to pick up group membership changes.
- Loads `ryzen_smu` and sets the 60% battery charge limit, gold lighting at low brightness, and the performance profile on AC. A pre-existing `ryzen_smu` entry in `/etc/modules-load.d/ryzen_smu.conf` skips this block.
- Runs `flow-z13-undervolt.service` when the systemd user manager starts, including at a console login. Chezmoi links the unit to the user `default.target`. To apply the undervolt in an already running session after deployment, run `systemctl --user daemon-reload && systemctl --user start flow-z13-undervolt.service`.
- On Limine systems, appends missing `amd_iommu=off`, `amdgpu.gttsize=57344`, `ttm.pages_limit=14680064`, and `ttm.page_pool_size=14680064` arguments and refreshes boot entries. The hardware hook preserves existing values for those keys. If the refresh fails, rerun `chezmoi apply` before rebooting.

## Set up the llama routers

Chezmoi deploys the Strix Llama updater, model presets, and router services on a detected Flow Z13 GZ302.

After applying the dotfiles, build Strix Llama as your regular user. The updater uses CMake and Ninja to build with Vulkan, native CPU optimizations, and OpenSSL. It keeps its checkout in `~/.local/src/strix-llama.cpp` and installs to `~/.local/opt/strix-llama`.

```bash
~/.local/bin/update-strix-llama &&
    systemctl --user daemon-reload &&
    systemctl --user enable --now llama-router.service llama-router-small.service
```

The package hook leaves router activation to this step. Both units' CPU affinity and presets' Vulkan and memory settings are tuned for Strix Halo:

| Service | Listen address | Models directory | Preset | Max loaded | CPU affinity |
| --- | --- | --- | --- | --- | --- |
| [`llama-router.service`](dot_config/systemd/user/llama-router.service) | `127.0.0.1:8080` | `~/.local/share/models` | [`router.ini`](dot_config/llama-server/router.ini) | 1 | CCX 0 (`0-7,16-23`) |
| [`llama-router-small.service`](dot_config/systemd/user/llama-router-small.service) | `127.0.0.1:8081` | `~/.local/share/models-small` | [`router-small.ini`](dot_config/llama-server/router-small.ini) | 4 | CCX 1 (`8-15,24-31`) |

Each router discovers GGUF files in its models directory. Put each model and its companion GGUF files in a subdirectory named after the corresponding section in its preset file. To use a different directory for a service, run `systemctl --user edit <service>` and add a drop-in like this.

```ini
[Service]
Environment="LLAMA_ARG_MODELS_DIR=/mnt/models"
```

For a manual launch, pass the directory and preset to the router.

```bash
llama-server --models-dir "$HOME/.local/share/models" \
    --models-preset "$HOME/.config/llama-server/router.ini" --models-max 1
```

Use `~/.local/bin/update-strix-llama` for later updates. It records the revision after a successful install, so rerunning after a build or install failure retries the update. If the updater stopped an active router, it attempts to start it again after the install step, including when that step fails. Use `--force` to rebuild the installed revision or `--clean` to clear the build directory and reconfigure.

Use these commands to check the service status and read its recent logs.

```bash
systemctl --user status llama-router.service llama-router-small.service
journalctl --user -u llama-router.service -u llama-router-small.service -n 50 --no-pager
```

## Set up Helium for Pi

Chezmoi deploys the Pi agent settings, Bash shortcuts, and Pi-specific Helium units only on the Flow Z13. The regular Helium browser is a shared desktop package. After applying the dotfiles on the Z13, enable the socket from your graphical session.

```bash
systemctl --user daemon-reload &&
    systemctl --user enable --now pi-helium.socket
```

Pi connects to `127.0.0.1:9222`, which starts Helium on demand. After the last connection closes, the proxy waits one minute before exiting and systemd stops Helium. The socket stays available for the next connection.

## Repository layout

| Source | Destination or purpose |
| --- | --- |
| [`.chezmoidata/packages.yaml`](.chezmoidata/packages.yaml) | CachyOS package preferences |
| [`.chezmoiscripts/`](.chezmoiscripts/) | Package installation, DNS, shared host setup, and Flow Z13 setup hooks |
| [`.chezmoiignore`](.chezmoiignore) and [`.chezmoitemplates/`](.chezmoitemplates/) | Deployment rules and shared machine detection |
| [`dot_bashrc.tmpl`](dot_bashrc.tmpl) | `~/.bashrc`, including Pi settings on the Flow Z13 |
| [`dot_config/`](dot_config/) | `~/.config/` settings for Niri, Noctalia, Foot, Git, llama-server, and systemd user units |
| [`dot_pi/`](dot_pi/) | `~/.pi/` agent settings, including the Helium connection for Puppeteer |
| [`private_dot_local/bin/executable_update-strix-llama`](private_dot_local/bin/executable_update-strix-llama) | `~/.local/bin/update-strix-llama` |
| [`Pictures/Wallpapers/`](Pictures/Wallpapers/) | `~/Pictures/Wallpapers/` |
