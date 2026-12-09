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
