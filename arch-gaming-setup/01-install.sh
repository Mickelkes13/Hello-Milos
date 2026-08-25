#!/usr/bin/env bash
#
# Arch Linux Gaming-Setup — Vollautomatische Installation (Teil 1)
# ================================================================
# Vom Arch-Live-ISO ausführen. Erledigt automatisch:
#   Partitionierung (GPT: EFI + Btrfs), Btrfs-Subvolumes,
#   CachyOS-Repo + linux-cachyos, Basissystem, GRUB,
#   Snapper + snap-pac, grub-btrfs, Grafiktreiber (Auto-Erkennung),
#   KDE Plasma 6 (Wayland) + xdg-desktop-portal-kde,
#   Steam, MangoHud, Gamemode, CoreCtrl, zram-Swap.
#
# Nach dem Reboot: 02-post-boot.sh als normaler Benutzer ausführen
# (installiert paru + ProtonUp-Qt).
#
# ⚠️  DIE GEWÄHLTE FESTPLATTE WIRD KOMPLETT GELÖSCHT! ⚠️
#
set -euo pipefail

# ----------------------------------------------------------------
# Konfiguration — bei Bedarf anpassen
# ----------------------------------------------------------------
USERNAME="milos"
HOSTNAME="arch-gaming"
TIMEZONE="Europe/Berlin"
KEYMAP="de-latin1"
LOCALE="de_DE.UTF-8"

# ----------------------------------------------------------------
# Vorab-Checks
# ----------------------------------------------------------------
[[ $EUID -eq 0 ]] || { echo "FEHLER: Bitte als root ausführen (im Live-ISO bist du das automatisch)."; exit 1; }

if [[ ! -d /sys/firmware/efi ]]; then
    echo "FEHLER: Kein UEFI-Boot erkannt. Bitte den USB-Stick im UEFI-Modus booten."
    exit 1
fi

loadkeys "$KEYMAP" || true

echo "==> Prüfe Internetverbindung..."
if ! ping -c 2 -W 5 archlinux.org &>/dev/null; then
    echo "FEHLER: Kein Internet. LAN-Kabel anschließen oder WLAN mit 'iwctl' verbinden, dann Skript neu starten."
    exit 1
fi

timedatectl set-ntp true

# ----------------------------------------------------------------
# Festplatte auswählen
# ----------------------------------------------------------------
echo
echo "Verfügbare Festplatten:"
lsblk -d -o NAME,SIZE,MODEL,TYPE | grep -E 'disk'
echo
read -rp "Ziel-Festplatte eingeben (z.B. nvme0n1 oder sda): " DISKNAME
DISK="/dev/${DISKNAME}"
[[ -b $DISK ]] || { echo "FEHLER: $DISK existiert nicht."; exit 1; }

# NVMe/eMMC brauchen ein "p" vor der Partitionsnummer
if [[ $DISKNAME == nvme* || $DISKNAME == mmcblk* ]]; then
    PART="${DISK}p"
else
    PART="${DISK}"
fi

echo
echo "⚠️  ALLE DATEN AUF $DISK WERDEN UNWIDERRUFLICH GELÖSCHT! ⚠️"
lsblk "$DISK"
echo
read -rp "Zum Bestätigen exakt LOESCHEN eintippen: " CONFIRM
[[ $CONFIRM == "LOESCHEN" ]] || { echo "Abgebrochen."; exit 1; }

# ----------------------------------------------------------------
# Passwörter abfragen (einzige weitere Eingaben)
# ----------------------------------------------------------------
ask_password() {
    local prompt=$1 p1 p2
    while true; do
        read -rsp "$prompt: " p1; echo >&2
        read -rsp "$prompt (wiederholen): " p2; echo >&2
        [[ $p1 == "$p2" && -n $p1 ]] && { printf '%s' "$p1"; return; }
        echo "Passwörter leer oder ungleich — nochmal." >&2
    done
}
ROOT_PW=$(ask_password "Root-Passwort")
USER_PW=$(ask_password "Passwort für Benutzer '$USERNAME'")

# ----------------------------------------------------------------
# CPU-Microcode & GPU automatisch erkennen
# ----------------------------------------------------------------
CPU_VENDOR=$(grep -m1 vendor_id /proc/cpuinfo | awk '{print $3}')
if [[ $CPU_VENDOR == "AuthenticAMD" ]]; then
    UCODE="amd-ucode"
else
    UCODE="intel-ucode"
fi
echo "==> CPU: $CPU_VENDOR → $UCODE"

GPU_LINE=$(lspci | grep -Ei 'vga|3d|display' || true)
GPU_PKGS="mesa lib32-mesa"
GPU_KIND="unbekannt"
if grep -qi nvidia <<<"$GPU_LINE"; then
    GPU_KIND="nvidia"
    GPU_PKGS="nvidia-open-dkms nvidia-utils lib32-nvidia-utils"
elif grep -qiE 'amd|radeon|advanced micro' <<<"$GPU_LINE"; then
    GPU_KIND="amd"
    GPU_PKGS="mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon"
elif grep -qi intel <<<"$GPU_LINE"; then
    GPU_KIND="intel"
    GPU_PKGS="mesa lib32-mesa vulkan-intel lib32-vulkan-intel"
fi
echo "==> GPU erkannt: $GPU_KIND ($GPU_LINE)"

# ----------------------------------------------------------------
# Partitionieren & Formatieren
# ----------------------------------------------------------------
echo "==> Partitioniere $DISK..."
wipefs -af "$DISK"
sgdisk --zap-all "$DISK"
sgdisk -n 1:0:+1G -t 1:ef00 -c 1:"EFI"  "$DISK"
sgdisk -n 2:0:0   -t 2:8300 -c 2:"ROOT" "$DISK"
partprobe "$DISK"
sleep 2

echo "==> Formatiere..."
mkfs.fat -F 32 -n EFI "${PART}1"
mkfs.btrfs -f -L ROOT "${PART}2"

# ----------------------------------------------------------------
# Btrfs-Subvolumes
# ----------------------------------------------------------------
echo "==> Erstelle Btrfs-Subvolumes..."
mount "${PART}2" /mnt
for sv in @ @home @snapshots @log @cache @tmp; do
    btrfs subvolume create "/mnt/$sv"
done
umount /mnt

MOPTS="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -o "$MOPTS,subvol=@" "${PART}2" /mnt
mkdir -p /mnt/{home,.snapshots,var/log,var/cache,var/tmp,boot}
mount -o "$MOPTS,subvol=@home"      "${PART}2" /mnt/home
mount -o "$MOPTS,subvol=@snapshots" "${PART}2" /mnt/.snapshots
mount -o "$MOPTS,subvol=@log"       "${PART}2" /mnt/var/log
mount -o "$MOPTS,subvol=@cache"     "${PART}2" /mnt/var/cache
mount -o "$MOPTS,subvol=@tmp"       "${PART}2" /mnt/var/tmp
mount "${PART}1" /mnt/boot

# ----------------------------------------------------------------
# CachyOS-Repo im Live-System (für linux-cachyos via pacstrap)
# ----------------------------------------------------------------
echo "==> Richte CachyOS-Repo im Live-System ein..."
pacman-key --init
pacman -Sy --noconfirm --needed curl
cd /tmp
curl -fLO https://mirror.cachyos.org/cachyos-repo.tar.xz
tar xf cachyos-repo.tar.xz
cd cachyos-repo
./cachyos-repo.sh
cd /

# ----------------------------------------------------------------
# Basissystem installieren
# ----------------------------------------------------------------
echo "==> Installiere Basissystem (das dauert eine Weile)..."
pacstrap -K /mnt \
    base base-devel \
    linux-cachyos linux-cachyos-headers linux-firmware \
    "$UCODE" \
    btrfs-progs \
    grub efibootmgr \
    networkmanager \
    nano vim git \
    man-db man-pages \
    zram-generator

genfstab -U /mnt >> /mnt/etc/fstab

# ----------------------------------------------------------------
# Konfigurations-Skript für den chroot erzeugen
# ----------------------------------------------------------------
echo "==> Konfiguriere das installierte System..."
cat > /mnt/root/chroot-setup.sh <<CHROOT_EOF
#!/usr/bin/env bash
set -euo pipefail

USERNAME="$USERNAME"
HOSTNAME="$HOSTNAME"
TIMEZONE="$TIMEZONE"
KEYMAP="$KEYMAP"
LOCALE="$LOCALE"
GPU_KIND="$GPU_KIND"
GPU_PKGS="$GPU_PKGS"

# --- Zeitzone, Locale, Hostname ---
ln -sf "/usr/share/zoneinfo/\$TIMEZONE" /etc/localtime
hwclock --systohc
sed -i "s/^#\${LOCALE}/\${LOCALE}/" /etc/locale.gen
sed -i 's/^#en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=\$LOCALE"   > /etc/locale.conf
echo "KEYMAP=\$KEYMAP" > /etc/vconsole.conf
echo "\$HOSTNAME"      > /etc/hostname

# --- Benutzer & sudo ---
useradd -m -G wheel -s /bin/bash "\$USERNAME"
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel

# --- CachyOS-Repo im Zielsystem ---
pacman -Sy --noconfirm --needed curl
cd /tmp
curl -fLO https://mirror.cachyos.org/cachyos-repo.tar.xz
tar xf cachyos-repo.tar.xz
cd cachyos-repo && ./cachyos-repo.sh && cd / && rm -rf /tmp/cachyos-repo*

# --- Multilib aktivieren (für Steam) ---
sed -i '/^#\[multilib\]/,/^#Include = \/etc\/pacman.d\/mirrorlist/ s/^#//' /etc/pacman.conf
sed -i 's/^#Color/Color/' /etc/pacman.conf
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
pacman -Syu --noconfirm

# --- Netzwerk & zram ---
systemctl enable NetworkManager
cat > /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
EOF

# --- GRUB ---
grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB

# AMD: volle Kontrolle für CoreCtrl freischalten
if [[ "\$GPU_KIND" == "amd" ]]; then
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="/&amdgpu.ppfeaturemask=0xffffffff /' /etc/default/grub
fi
grub-mkconfig -o /boot/grub/grub.cfg

# --- Snapper + snap-pac ---
pacman -S --noconfirm --needed snapper snap-pac
umount /.snapshots
rm -rf /.snapshots
snapper --no-dbus -c root create-config /
btrfs subvolume delete /.snapshots
mkdir /.snapshots
mount /.snapshots
chmod 750 /.snapshots
chown :wheel /.snapshots

CFG=/etc/snapper/configs/root
sed -i 's/^ALLOW_GROUPS=.*/ALLOW_GROUPS="wheel"/'                       "\$CFG"
sed -i 's/^TIMELINE_CREATE=.*/TIMELINE_CREATE="yes"/'                   "\$CFG"
sed -i 's/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY="5"/'         "\$CFG"
sed -i 's/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY="7"/'           "\$CFG"
sed -i 's/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY="0"/'         "\$CFG"
sed -i 's/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY="0"/'       "\$CFG"
sed -i 's/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY="0"/'         "\$CFG"
sed -i 's/^NUMBER_LIMIT=.*/NUMBER_LIMIT="20"/'                          "\$CFG"
sed -i 's/^NUMBER_LIMIT_IMPORTANT=.*/NUMBER_LIMIT_IMPORTANT="10"/'      "\$CFG"
systemctl enable snapper-timeline.timer snapper-cleanup.timer

# --- grub-btrfs ---
pacman -S --noconfirm --needed grub-btrfs inotify-tools
systemctl enable grub-btrfsd
grub-mkconfig -o /boot/grub/grub.cfg

# --- Grafiktreiber ---
pacman -S --noconfirm --needed \$GPU_PKGS

# --- KDE Plasma 6 (Wayland) + Portale + Audio ---
pacman -S --noconfirm --needed \
    plasma-meta \
    xdg-desktop-portal-kde xdg-desktop-portal \
    konsole dolphin ark spectacle kate \
    sddm \
    pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber
systemctl enable sddm

# --- Gaming: Steam, MangoHud, Gamemode, CoreCtrl ---
pacman -S --noconfirm --needed \
    steam \
    mangohud lib32-mangohud \
    gamemode lib32-gamemode \
    corectrl \
    vulkan-tools
usermod -aG gamemode "\$USERNAME"

cat > /etc/polkit-1/rules.d/90-corectrl.rules <<'EOF'
polkit.addRule(function(action, subject) {
    if ((action.id == "org.corectrl.helper.init" ||
         action.id == "org.corectrl.helperkiller.init") &&
        subject.local == true &&
        subject.active == true &&
        subject.isInGroup("wheel")) {
            return polkit.Result.YES;
    }
});
EOF

echo "==> chroot-Konfiguration abgeschlossen."
CHROOT_EOF

chmod 700 /mnt/root/chroot-setup.sh
arch-chroot /mnt /bin/bash /root/chroot-setup.sh

# Passwörter setzen (nicht im Skript-File speichern)
printf 'root:%s\n' "$ROOT_PW" | arch-chroot /mnt chpasswd
printf '%s:%s\n' "$USERNAME" "$USER_PW" | arch-chroot /mnt chpasswd

# 02-post-boot.sh ins Home des Benutzers legen, falls daneben vorhanden
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [[ -f "$SCRIPT_DIR/02-post-boot.sh" ]]; then
    cp "$SCRIPT_DIR/02-post-boot.sh" "/mnt/home/$USERNAME/02-post-boot.sh"
    arch-chroot /mnt chown "$USERNAME:$USERNAME" "/home/$USERNAME/02-post-boot.sh"
    arch-chroot /mnt chmod +x "/home/$USERNAME/02-post-boot.sh"
fi

rm -f /mnt/root/chroot-setup.sh

echo
echo "=============================================================="
echo " Installation abgeschlossen!"
echo ""
echo " 1. reboot  →  USB-Stick abziehen"
echo " 2. Als '$USERNAME' in KDE Plasma anmelden"
echo " 3. Konsole öffnen und ausführen:  bash ~/02-post-boot.sh"
echo "    (installiert paru + ProtonUp-Qt)"
echo "=============================================================="
