#!/usr/bin/env bash
#
# Arch Linux Gaming-Setup — Teil 2 (nach dem ersten Boot)
# =======================================================
# Als NORMALER BENUTZER ausführen (nicht als root!):
#     bash ~/02-post-boot.sh
#
# Installiert: paru (AUR-Helfer), ProtonUp-Qt, MangoHud-Konfiguration.
#
set -euo pipefail

[[ $EUID -ne 0 ]] || { echo "FEHLER: Bitte als normaler Benutzer ausführen, nicht als root."; exit 1; }

echo "==> Installiere paru (aus dem CachyOS-Repo)..."
if ! command -v paru &>/dev/null; then
    if sudo pacman -S --noconfirm --needed paru 2>/dev/null; then
        echo "    paru aus dem CachyOS-Repo installiert."
    else
        echo "    CachyOS-Paket nicht verfügbar — baue paru aus dem AUR..."
        tmpdir=$(mktemp -d)
        git clone https://aur.archlinux.org/paru.git "$tmpdir/paru"
        ( cd "$tmpdir/paru" && makepkg -si --noconfirm )
        rm -rf "$tmpdir"
    fi
else
    echo "    paru ist schon installiert."
fi

echo "==> Installiere ProtonUp-Qt (AUR)..."
paru -S --noconfirm --needed --skipreview protonup-qt

echo "==> Schreibe MangoHud-Konfiguration..."
mkdir -p ~/.config/MangoHud
if [[ ! -f ~/.config/MangoHud/MangoHud.conf ]]; then
    cat > ~/.config/MangoHud/MangoHud.conf <<'EOF'
fps
frametime
gpu_temp
cpu_temp
gpu_stats
cpu_stats
ram
vram
frame_timing
EOF
    echo "    ~/.config/MangoHud/MangoHud.conf erstellt."
else
    echo "    MangoHud.conf existiert schon — nicht überschrieben."
fi

echo
echo "=============================================================="
echo " Fertig! Letzte Handgriffe (einmalig, per Klick):"
echo ""
echo " 1. Steam starten und einloggen."
echo " 2. ProtonUp-Qt starten → Ziel 'Steam' → Add version →"
echo "    Proton-GE → neueste Version → Install."
echo " 3. Steam neu starten → Einstellungen → Kompatibilität →"
echo "    'Steam Play für alle anderen Titel aktivieren' →"
echo "    GE-Proton auswählen."
echo ""
echo " Startoptionen pro Spiel (Rechtsklick → Eigenschaften):"
echo "    gamemoderun mangohud %command%"
echo ""
echo " CoreCtrl: einmal starten → Einstellungen →"
echo "    'Bei Systemstart starten' aktivieren."
echo "=============================================================="
