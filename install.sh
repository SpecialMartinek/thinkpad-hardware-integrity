#!/bin/bash
set -euo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if [[ $EUID -ne 0 ]]; then
    echo "Uruchom:"
    echo "  sudo ./install.sh"
    exit 1
fi

missing=0

for cmd in python3 dmidecode lscpu lsblk lspci tpm_takeownership tpm_sealdata tpm_unsealdata; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Brakuje programu: $cmd"
        missing=1
    fi
done

if ! python3 - <<'PY' >/dev/null 2>&1
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
PY
then
    echo "Brakuje modułu Python: cryptography"
    missing=1
fi

if (( missing )); then
    echo
    echo "Wymagane na Arch Linux:"
    echo "  sudo pacman -S dmidecode pciutils util-linux python-cryptography trousers"
    echo "  + tpm-tools (TPM 1.2; zwykle AUR/Chaotic-AUR)"
    exit 1
fi

if [[ ! -e /dev/tpm0 ]]; then
    echo "Brak /dev/tpm0 — TPM nie jest dostępny."
    exit 1
fi

TPM_MAJOR="$(cat /sys/class/tpm/tpm0/tpm_version_major 2>/dev/null || true)"
if [[ "$TPM_MAJOR" != "1" ]]; then
    echo "Ta wersja nightly wymaga TPM 1.2. Wykryto: ${TPM_MAJOR:-nieznane}"
    exit 1
fi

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

mkdir -p /run/t440p-integrity
chmod 700 /run/t440p-integrity

systemctl daemon-reload

if systemctl cat tcsd.service >/dev/null 2>&1; then
    systemctl enable --now tcsd.service
else
    echo "Nie znaleziono tcsd.service (pakiet trousers)."
    exit 1
fi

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
echo "✓ T440p Integrity Nightly zainstalowany"
echo "✓ TPM backend: 1.2 / TrouSerS / tpm-tools"
echo "✓ Baseline: AES-256-GCM + klucz sealed w TPM"
echo
echo "Pierwsze uruchomienie po wyczyszczeniu TPM:"
echo "  sudo t440p-integrity tpm-init"
echo "  sudo t440p-integrity enroll"
echo "  sudo t440p-integrity check"
