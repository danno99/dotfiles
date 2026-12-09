#!/bin/bash
set -euo pipefail

if (( EUID == 0 )); then
    echo "Run chezmoi as your regular user. DNS setup uses sudo where needed." >&2
    exit 1
fi

write_dns_dropin() (
    local target=$1 temporary
    if [[ -L $target || ( -e $target && ! -f $target ) ]]; then
        printf 'Cannot write DNS configuration to %s.\n' "$target" >&2
        return 1
    fi

    sudo mkdir -p -- "${target%/*}" || return
    temporary=$(sudo mktemp -- "${target%/*}/.chezmoi-dns.XXXXXX") || return
    trap 'sudo rm -f -- "$temporary"' EXIT
    sudo tee -- "$temporary" >/dev/null || return
    if ! sudo cmp -s -- "$target" "$temporary"; then
        sudo chmod 0644 -- "$temporary" && sudo mv -fT -- "$temporary" "$target"
    fi
)

# Start and test the resolver before handing it system DNS.
write_dns_dropin /etc/systemd/resolved.conf.d/90-chezmoi-quad9.conf <<'EOF'
[Resolve]
DNS=
DNS=9.9.9.9#dns.quad9.net 149.112.112.112#dns.quad9.net 2620:fe::fe#dns.quad9.net 2620:fe::9#dns.quad9.net
Domains=~.
FallbackDNS=
DNSSEC=yes
DNSOverTLS=yes
DNSStubListener=yes
EOF
sudo systemctl enable systemd-resolved.service
sudo systemctl restart systemd-resolved.service
resolvectl --cache=no --protocol=dns query cachyos.org >/dev/null

stub_resolv_conf=/run/systemd/resolve/stub-resolv.conf
if ! grep -Eq '^nameserver[[:space:]]+127\.0\.0\.53([[:space:]]|$)' "$stub_resolv_conf"; then
    echo 'systemd-resolved did not produce a resolver file for the local DNS stub.' >&2
    exit 1
fi

if [[ -e /etc/resolv.conf && ! -f /etc/resolv.conf && ! -L /etc/resolv.conf ]]; then
    echo 'Cannot replace /etc/resolv.conf because it is neither a regular file nor a symlink.' >&2
    exit 1
fi

# Keep IPv4 and IPv6 DNS from all NetworkManager connections out of the resolver.
write_dns_dropin /etc/NetworkManager/conf.d/90-chezmoi-resolved.conf <<'EOF'
[main]
dns=none
systemd-resolved=false
EOF
sudo nmcli general reload conf,dns-full
if [[ $(readlink -f /etc/resolv.conf) != "$stub_resolv_conf" ]]; then
    sudo ln -sfnT -- "$stub_resolv_conf" /etc/resolv.conf
fi
getent -s dns ahosts cachyos.org >/dev/null
