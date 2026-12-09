#!/usr/bin/env bash
set -euo pipefail

if (( EUID == 0 )); then
    echo "Run chezmoi as your regular user. The Flow Z13 hook uses sudo where needed." >&2
    exit 1
fi

product_name=/sys/class/dmi/id/product_name
if [[ ! -r $product_name || $(<"$product_name") != "ROG Flow Z13 GZ302"* ]]; then
    echo "This setup requires an ASUS ROG Flow Z13 GZ302 (Strix Halo)." >&2
    exit 1
fi

# shellcheck source=/dev/null
source /etc/os-release
if [[ ${ID:-} != cachyos ]]; then
    echo "This setup uses CachyOS packages." >&2
    exit 1
fi

if ! command -v z13ctl >/dev/null; then
    echo "z13ctl is missing. Run the CachyOS package hook through chezmoi apply first." >&2
    exit 1
fi

if command -v virsh >/dev/null && [[ -d /etc/libvirt ]]; then
    # Respect an explicit firewall backend instead of adding a duplicate.
    network_config=/etc/libvirt/network.conf
    if ! grep -Eq '^[[:space:]]*firewall_backend[[:space:]]*=' "$network_config" 2>/dev/null; then
        printf '\nfirewall_backend = "iptables"\n' | sudo tee -a "$network_config" >/dev/null
    fi

    images_dir=/var/lib/libvirt/images
    sudo mkdir -p "$images_dir"
    if [[ $(findmnt -n -o FSTYPE -T "$images_dir") == btrfs ]]; then
        read -r attributes _ < <(lsattr -d "$images_dir") || attributes=
        if [[ $attributes != *C* ]]; then
            sudo chattr +C "$images_dir" || true
        fi
    fi

    sudo systemctl enable --now libvirtd.service libvirtd.socket || true
    if network_info=$(sudo env LC_ALL=C virsh -c qemu:///system net-info default 2>/dev/null); then
        if ! grep -Eq '^Active:[[:space:]]+yes' <<< "$network_info"; then
            sudo virsh -c qemu:///system net-start default || true
        fi
        if ! grep -Eq '^Autostart:[[:space:]]+yes' <<< "$network_info"; then
            sudo virsh -c qemu:///system net-autostart default || true
        fi
    fi
fi

if getent group libvirt >/dev/null && [[ " $(id -nG) " != *" libvirt "* ]]; then
    sudo usermod -aG libvirt "$(id -un)"
fi

# Persist the module only after it loads and the settings apply.
smu_config=/etc/modules-load.d/ryzen_smu.conf
if ! grep -qxF ryzen_smu "$smu_config" 2>/dev/null; then
    sudo modprobe ryzen_smu
    z13ctl batterylimit --set 60
    z13ctl apply --color gold --brightness low
    z13ctl profile --set performance
    z13ctl autoswitch --ac performance
    printf '%s\n' ryzen_smu | sudo tee -a "$smu_config" >/dev/null
fi

# Append missing arguments and refresh Limine's boot entries.
limine_config=/etc/default/limine
limine_refresh_pending=${XDG_STATE_HOME:-$HOME/.local/state}/chezmoi/limine-refresh-pending
if [[ -f $limine_config ]]; then
    if ! limine_cmdline=$(
        declare -A KERNEL_CMDLINE=()
        # Read the shell config in a subshell as the current user.
        # shellcheck source=/dev/null
        source "$limine_config" || exit 1
        printf '%s' "${KERNEL_CMDLINE[default]:-}"
    ); then
        echo "Could not read $limine_config." >&2
        exit 1
    fi

    read -ra limine_args <<< "${limine_cmdline//$'\n'/ }"
    current_args=" ${limine_args[*]} "
    missing_args=()
    for arg in amd_iommu=off amdgpu.gttsize=57344 \
        ttm.pages_limit=14680064 ttm.page_pool_size=14680064; do
        if [[ $current_args == *" $arg "* ]]; then
            continue
        fi
        if [[ $current_args == *" ${arg%%=*}="* ]]; then
            printf 'Keeping the existing Limine value for %s.\n' "${arg%%=*}" >&2
        else
            missing_args+=("$arg")
        fi
    done

    if (( ${#missing_args[@]} )); then
        # Keep the refresh pending until it succeeds, including across retries.
        mkdir -p "$(dirname "$limine_refresh_pending")"
        touch "$limine_refresh_pending"
        printf '\nKERNEL_CMDLINE[default]+=" %s"\n' "${missing_args[*]}" |
            sudo tee -a "$limine_config" >/dev/null
        echo "Updated $limine_config."
    fi

    if [[ -f $limine_refresh_pending ]]; then
        echo "Refreshing Limine boot entries."
        if ! sudo limine-mkinitcpio; then
            echo "Limine boot entry refresh failed. Rerun chezmoi apply to retry." >&2
            exit 1
        fi
        rm -- "$limine_refresh_pending"
    fi
fi

echo "Flow Z13 setup complete."
