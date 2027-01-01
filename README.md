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
| EasyEffects | If EasyEffects is installed and neither of the user’s EasyEffects output directories contains a JSON preset, downloads and runs the upstream EasyEffects Presets installer from its `master` branch. The hook passes `1` as the installer’s input. |
| Group membership | Adds the current user to any of `render`, `audio`, `video`, and `realtime` that exist and are missing from their memberships. Start a new login session to pick up group changes. |

Some host setup steps report an error or skip a change while the hook continues. Check the output for the specific command if a setting is missing after apply.

## Desktop startup and displays

Niri starts Noctalia and sets the GTK dark-mode and theme preferences (`prefer-dark`, `adw-gtk3-dark`) through `gsettings` at session startup. All commands are in [`cfg/autostart.kdl`](dot_config/niri/cfg/autostart.kdl). Noctalia's configuration is templated at [`dot_config/noctalia/config.toml.tmpl`](dot_config/noctalia/config.toml.tmpl) so the wallpaper directory resolves from `.chezmoi.homeDir`.

Niri detects connected displays and chooses their preferred modes. Run `niri msg outputs` from the session to check the selected refresh rate and scale. The shared configuration leaves these choices to Niri.

## Flow Z13 hardware setup

On CachyOS, chezmoi checks the DMI product name and selects the [hardware hook](.chezmoiscripts/run_onchange_after_setup-flow-z13.sh) for a ROG Flow Z13 GZ302. The hook runs after the shared setup and dotfiles on the first apply, when the script changes, or when a previous run failed.

- The package hook installs Radeon Vulkan, Z13 tools, and QEMU/libvirt packages in the same run as the shared package list.
- When `virsh` and `/etc/libvirt` are present, sets the libvirt firewall backend to `iptables` if unset, creates `/var/lib/libvirt/images`, and attempts to set `+C` on it on Btrfs. Enables the libvirt service and socket and attempts to start and enable autostart for the existing `default` network. Adds the current user to the `libvirt` group if it exists. Start a new login session to pick up group membership changes.
- Loads `ryzen_smu` and sets the 60% battery charge limit, gold lighting at low brightness, and the performance profile on AC. A pre-existing `ryzen_smu` entry in `/etc/modules-load.d/ryzen_smu.conf` skips this block.
- Runs `flow-z13-undervolt.service` when the systemd user manager starts, including at a console login. Chezmoi links the unit to the user `default.target`. To apply the undervolt in an already running session after deployment, run `systemctl --user daemon-reload && systemctl --user start flow-z13-undervolt.service`.
- On Limine systems, appends missing `amd_iommu=off`, `amdgpu.gttsize=57344`, `ttm.pages_limit=14680064`, and `ttm.page_pool_size=14680064` arguments and refreshes boot entries. The hardware hook preserves existing values for those keys. If the refresh fails, rerun `chezmoi apply` before rebooting.

## Set up llama-swap

Chezmoi deploys the `llama-swap` configuration, model definitions, updater scripts, and systemd user service on a detected Flow Z13 GZ302.

After applying the dotfiles, install `llama-swap` and build the llama.cpp backends as your regular user, then enable the service:

```bash
~/.local/bin/update-llama-swap &&
    ~/.local/bin/update-strix-llama &&
    ~/.local/bin/update-llama-mainline &&
    systemctl --user daemon-reload &&
    systemctl --user enable --now llama-swap.service
```

| Script | Source / release | Installs to |
| --- | --- | --- |
| [`update-llama-swap`](private_dot_local/bin/executable_update-llama-swap) | Latest `mostlygeek/llama-swap` GitHub release | `~/.local/bin/llama-swap` |
| [`update-strix-llama`](private_dot_local/bin/executable_update-strix-llama) | `halo-box/strix-llama.cpp` (built with CMake/Ninja/Vulkan) | `~/.local/opt/strix-llama` (checkout in `~/.local/src/strix-llama.cpp`) |
| [`update-llama-mainline`](private_dot_local/bin/executable_update-llama-mainline) | `ggml-org/llama.cpp` (built with CMake/Ninja/Vulkan) | `~/.local/opt/llama-mainline` (checkout in `~/.local/src/llama.cpp`) |

The [`llama-swap.service`](dot_config/systemd/user/llama-swap.service) unit listens on `127.0.0.1:8080` with `--watch-config`, loading [`config.yaml`](dot_config/llama-swap/config.yaml) and per-model definitions from `dot_config/llama-swap/models.d/`. GGUF files live in `~/.local/share/models` (defined via the `models-dir` macro in `config.yaml`).

- **`large` group** (`qwen4-35b`, `agnes-3.1-flash`, `muse-glimmer-30b`, `nemochonk-95b`): swaps models on demand with only one large model loaded at a time across both `strix-llama` and mainline `llama.cpp`.
- **`small` group** (`glm-ocr`): persistent utility model that stays loaded alongside the active large model.

Use `~/.local/bin/update-strix-llama` (supports `--force` and `--clean`), `~/.local/bin/update-llama-mainline`, and `~/.local/bin/update-llama-swap` for later updates. Both `update-strix-llama` and `update-llama-swap` stop and restart `llama-swap.service` automatically if it is running.

Use these commands to check the service status and read its recent logs:

```bash
systemctl --user status llama-swap.service
journalctl --user -u llama-swap.service -n 50 --no-pager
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
| [`dot_config/`](dot_config/) | `~/.config/` settings for Niri, Noctalia, Foot, Git, llama-swap, and systemd user units |
| [`dot_pi/`](dot_pi/) | `~/.pi/` agent settings, including the Helium connection for Puppeteer |
| [`private_dot_local/bin/`](private_dot_local/bin/) | `~/.local/bin/update-llama-swap`, `update-strix-llama`, and `update-llama-mainline` |
| [`Pictures/Wallpapers/`](Pictures/Wallpapers/) | `~/Pictures/Wallpapers/` |
