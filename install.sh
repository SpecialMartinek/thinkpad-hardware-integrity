#!/bin/bash
set -euo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if [[ $EUID -ne 0 ]]; then
    echo "Uruchom:"
    echo "  sudo ./install.sh"
    exit 1
fi

for cmd in python3 dmidecode lscpu lsblk lspci; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Brakuje programu: $cmd"
        echo "Na Arch Linux:"
        echo "  sudo pacman -S dmidecode pciutils util-linux"
        exit 1
    fi
done

install -Dm755 \
    "$DIR/t440p-integrity" \
    /usr/local/bin/t440p-integrity

install -Dm755 \
    "$DIR/t440p-integrity-shell-alert" \
    /usr/local/bin/t440p-integrity-shell-alert

install -Dm644 \
    "$DIR/t440p-integrity.service" \
    /etc/systemd/system/t440p-integrity.service

mkdir -p /var/lib/t440p-integrity
chmod 700 /var/lib/t440p-integrity

systemctl daemon-reload
systemctl enable t440p-integrity.service

TARGET_USER="${SUDO_USER:-}"

if [[ -n "$TARGET_USER" && "$TARGET_USER" != "root" ]]; then
    TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    BASHRC="$TARGET_HOME/.bashrc"

    touch "$BASHRC"
    chown "$TARGET_USER:$TARGET_USER" "$BASHRC"

    if ! grep -q 't440p-integrity-shell-alert' "$BASHRC"; then
        cat >> "$BASHRC" <<'HOOK'

# T440p hardware integrity alert
if [[ -x /usr/local/bin/t440p-integrity-shell-alert ]]; then
    /usr/local/bin/t440p-integrity-shell-alert
fi
HOOK
    fi
fi

echo
echo "✓ T440p Integrity zainstalowany"
echo
echo "Teraz wykonaj:"
echo "  sudo t440p-integrity enroll"
echo "  sudo t440p-integrity check"
