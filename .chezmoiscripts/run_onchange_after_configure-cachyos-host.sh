#!/bin/bash
set -euo pipefail

if (( EUID == 0 )); then
    echo "Run chezmoi as your regular user. Host setup uses sudo where needed." >&2
    exit 1
fi

current_user=$(id -un)

if [[ -f /etc/ly/config.ini ]]; then
    sudo sed -i -e 's/^animation = .*/animation = matrix/' \
        -e 's/^bigclock = .*/bigclock = en/' /etc/ly/config.ini
fi

# Switch the boot login without interrupting the current session.
ly_unit=ly@tty2.service
display_manager_link=/etc/systemd/system/display-manager.service
display_manager_unit=
if [[ -L $display_manager_link && -e $display_manager_link && ! $display_manager_link -ef /dev/null ]]; then
    display_manager_unit=$(systemctl show --property=Id --value display-manager.service)
    if [[ $display_manager_unit != *.service || $display_manager_unit == *@.service ||
        $display_manager_unit == display-manager.service ]]; then
        printf 'Could not identify the unit behind %s.\n' "$display_manager_link" >&2
        exit 1
    fi
fi

sudo systemctl enable "$ly_unit"
sudo systemctl disable getty@tty2.service
if [[ -n $display_manager_unit && $display_manager_unit != "$ly_unit" ]]; then
    sudo systemctl disable -- "$display_manager_unit"
fi

# Configure GTK dark theme via gsettings.
if command -v gsettings >/dev/null; then
    if [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]]; then
        gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark' || true
        gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
    elif command -v dbus-run-session >/dev/null; then
        dbus-run-session -- sh -c "
            gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
            gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
        " || true
    fi
fi

# Install EasyEffects presets once, for either supported data layout.
if command -v easyeffects >/dev/null &&
    ! compgen -G "${XDG_DATA_HOME:-$HOME/.local/share}/easyeffects/output/*.json" >/dev/null &&
    ! compgen -G "${XDG_CONFIG_HOME:-$HOME/.config}/easyeffects/output/*.json" >/dev/null; then
    preset_url=https://raw.githubusercontent.com/JackHack96/EasyEffects-Presets/master/install.sh
    if preset_script=$(curl -fsSL "$preset_url") && [[ -n $preset_script ]]; then
        bash -c "$preset_script" <<< 1 || true
    fi
fi

read -ra user_groups <<< "$(id -nG "$current_user")"
missing_groups=()
for group in render audio video realtime; do
    if getent group "$group" >/dev/null &&
        [[ " ${user_groups[*]} " != *" $group "* ]]; then
        missing_groups+=("$group")
    fi
done
if (( ${#missing_groups[@]} )); then
    groups_csv=$(IFS=,; echo "${missing_groups[*]}")
    sudo usermod -aG "$groups_csv" "$current_user"
fi

echo "CachyOS host setup complete."
