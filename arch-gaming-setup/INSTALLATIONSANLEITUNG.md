# Arch Linux Gaming-Setup — Komplette Installationsanleitung

Schritt-für-Schritt-Anleitung für eine Arch-Installation mit:

1. Btrfs mit Subvolumes
2. Kernel `linux-cachyos`
3. `snapper` (Snapshots)
4. `grub-btrfs` (Snapshots im Bootmenü)
5. KDE Plasma 6 mit `xdg-desktop-portal-kde` (Wayland)
6. Steam + ProtonUp-Qt (Proton-GE)
7. MangoHud
8. Gamemode (Feral)
9. CoreCtrl
10. `paru` (AUR-Helfer)

> **Hinweis zur Reihenfolge:** `paru` (Punkt 10) wird hier schon direkt nach dem
> ersten Boot installiert, weil ProtonUp-Qt aus dem AUR kommt und paru dafür
> gebraucht wird. Inhaltlich ändert sich nichts an deiner Liste.

---

## Voraussetzungen & Annahmen

- **UEFI-System** (praktisch jeder PC der letzten 10 Jahre). Prüfen im Live-System:
  `cat /sys/firmware/efi/fw_platform_size` → gibt `64` aus? Dann UEFI, alles gut.
- **Eine leere Ziel-Festplatte**, hier `/dev/nvme0n1`.
  ⚠️ **Bei dir kann der Name anders sein** (`/dev/sda`, `/dev/nvme1n1`, …).
  Mit `lsblk -d -o NAME,SIZE,MODEL` nachschauen und **überall in dieser Anleitung ersetzen**.
  ⚠️ **Die Platte wird komplett gelöscht!**
- Aktuelles [Arch-ISO](https://archlinux.org/download/) auf USB-Stick
  (z.B. mit [Ventoy](https://www.ventoy.net/) oder `dd`).
- Internet per LAN-Kabel (am einfachsten). WLAN geht auch, siehe Schritt 1.2.
- Beispiel-Benutzername in dieser Anleitung: `milos` — beliebig ersetzen.

---

## Teil A — Live-System (vom USB-Stick gebootet)

### 1.1 Tastatur & Schrift

```bash
loadkeys de-latin1        # deutsches Tastaturlayout
setfont ter-132b          # optional: größere Schrift auf 4K-Monitoren
```

### 1.2 Internet prüfen / WLAN verbinden

```bash
ping -c 3 archlinux.org
```

Nur falls WLAN nötig:

```bash
iwctl
# in der iwctl-Shell:
device list
station wlan0 scan
station wlan0 get-networks
station wlan0 connect "DEIN-WLAN-NAME"
exit
```

### 1.3 Systemuhr

```bash
timedatectl set-ntp true
```

### 1.4 Partitionieren

Zwei Partitionen: EFI (1 GiB) + Rest für Btrfs.
Kein separates Swap nötig — wir nutzen später ein Swapfile bzw. zram.

```bash
lsblk -d -o NAME,SIZE,MODEL     # Ziel-Platte identifizieren!

sgdisk --zap-all /dev/nvme0n1
sgdisk -n 1:0:+1G   -t 1:ef00 -c 1:"EFI"  /dev/nvme0n1
sgdisk -n 2:0:0     -t 2:8300 -c 2:"ROOT" /dev/nvme0n1
```

> Bei einer SATA-Platte (`/dev/sda`) heißen die Partitionen `sda1`/`sda2`,
> bei NVMe `nvme0n1p1`/`nvme0n1p2`.

### 1.5 Formatieren

```bash
mkfs.fat -F 32 -n EFI /dev/nvme0n1p1
mkfs.btrfs -f -L ROOT /dev/nvme0n1p2
```

### 1.6 Btrfs-Subvolumes anlegen

Layout ist auf Snapper + grub-btrfs abgestimmt (`@` = Root, `@snapshots`
getrennt, damit Rollbacks sauber funktionieren):

```bash
mount /dev/nvme0n1p2 /mnt

btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@snapshots
btrfs subvolume create /mnt/@log
btrfs subvolume create /mnt/@cache
btrfs subvolume create /mnt/@tmp

umount /mnt
```

### 1.7 Subvolumes mounten

```bash
MOPTS="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"

mount -o $MOPTS,subvol=@          /dev/nvme0n1p2 /mnt
mkdir -p /mnt/{home,.snapshots,var/log,var/cache,var/tmp,boot}
mount -o $MOPTS,subvol=@home      /dev/nvme0n1p2 /mnt/home
mount -o $MOPTS,subvol=@snapshots /dev/nvme0n1p2 /mnt/.snapshots
mount -o $MOPTS,subvol=@log       /dev/nvme0n1p2 /mnt/var/log
mount -o $MOPTS,subvol=@cache     /dev/nvme0n1p2 /mnt/var/cache
mount -o $MOPTS,subvol=@tmp       /dev/nvme0n1p2 /mnt/var/tmp
mount /dev/nvme0n1p1 /mnt/boot
```

### 1.8 CachyOS-Repository schon im Live-System einbinden (für linux-cachyos)

Der Kernel `linux-cachyos` kommt aus dem offiziellen CachyOS-Repo — so kannst
du ihn direkt mit `pacstrap` mitinstallieren:

```bash
pacman-key --init
pacman -Sy --noconfirm curl

curl -O https://mirror.cachyos.org/cachyos-repo.tar.xz
tar xf cachyos-repo.tar.xz
cd cachyos-repo
./cachyos-repo.sh        # erkennt deine CPU (x86-64-v3/v4) und richtet das Repo ein
cd /
```

> Das Skript trägt das CachyOS-Repo in `/etc/pacman.conf` des **Live-Systems**
> ein und importiert die Signaturschlüssel. Ins installierte System übernehmen
> wir es in Schritt 2.3.

### 1.9 Basissystem installieren (pacstrap)

**Wichtig — Microcode je nach CPU:** `amd-ucode` bei AMD, `intel-ucode` bei Intel.
Unten steht `amd-ucode`, ggf. ersetzen.

```bash
pacstrap -K /mnt \
  base base-devel \
  linux-cachyos linux-cachyos-headers linux-firmware \
  amd-ucode \
  btrfs-progs \
  grub efibootmgr \
  networkmanager \
  nano vim git \
  man-db man-pages \
  zram-generator
```

### 1.10 fstab erzeugen und prüfen

```bash
genfstab -U /mnt >> /mnt/etc/fstab
cat /mnt/etc/fstab     # kurz kontrollieren: alle 6 Subvolumes + /boot vorhanden?
```

---

## Teil B — Im chroot (Systemkonfiguration)

```bash
arch-chroot /mnt
```

### 2.1 Zeitzone, Locale, Tastatur, Hostname

```bash
ln -sf /usr/share/zoneinfo/Europe/Berlin /etc/localtime
hwclock --systohc

sed -i 's/^#de_DE.UTF-8/de_DE.UTF-8/'  /etc/locale.gen
sed -i 's/^#en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=de_DE.UTF-8" > /etc/locale.conf
echo "KEYMAP=de-latin1" > /etc/vconsole.conf

echo "arch-gaming" > /etc/hostname
```

### 2.2 Benutzer & Passwörter

```bash
passwd                                  # Root-Passwort setzen

useradd -m -G wheel -s /bin/bash milos
passwd milos

EDITOR=nano visudo
# Diese Zeile einkommentieren (das # davor entfernen):
#   %wheel ALL=(ALL:ALL) ALL
```

### 2.3 CachyOS-Repo im installierten System einrichten

```bash
pacman -Sy --noconfirm curl
curl -O https://mirror.cachyos.org/cachyos-repo.tar.xz
tar xf cachyos-repo.tar.xz
cd cachyos-repo && ./cachyos-repo.sh && cd / && rm -rf cachyos-repo*
```

### 2.4 Multilib aktivieren (Pflicht für Steam!)

```bash
nano /etc/pacman.conf
```

Diese zwei Zeilen einkommentieren:

```ini
[multilib]
Include = /etc/pacman.d/mirrorlist
```

Optional, aber schön — im Abschnitt `[options]` aktivieren/ergänzen:

```ini
Color
ParallelDownloads = 10
```

Danach:

```bash
pacman -Syu
```

### 2.5 Netzwerk & zram-Swap aktivieren

```bash
systemctl enable NetworkManager
```

zram (komprimierter Swap im RAM, gut fürs Gaming):

```bash
cat > /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
EOF
```

### 2.6 GRUB installieren

```bash
grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB
grub-mkconfig -o /boot/grub/grub.cfg
```

### 2.7 Snapper installieren und einrichten

```bash
pacman -S --needed snapper snap-pac
```

Snapper will `.snapshots` selbst anlegen — deshalb kurz aushängen:

```bash
umount /.snapshots
rm -r /.snapshots
snapper -c root create-config /
```

Snapper hat jetzt ein **eigenes** Subvolume erstellt — das löschen wir und
nehmen wieder unser `@snapshots`:

```bash
btrfs subvolume delete /.snapshots
mkdir /.snapshots
mount /.snapshots          # nutzt den fstab-Eintrag von vorhin
chmod 750 /.snapshots
chown :wheel /.snapshots
```

Aufbewahrungsregeln & Berechtigungen konfigurieren:

```bash
nano /etc/snapper/configs/root
```

Diese Werte setzen:

```ini
ALLOW_GROUPS="wheel"
TIMELINE_CREATE="yes"
TIMELINE_CLEANUP="yes"
TIMELINE_LIMIT_HOURLY="5"
TIMELINE_LIMIT_DAILY="7"
TIMELINE_LIMIT_WEEKLY="0"
TIMELINE_LIMIT_MONTHLY="0"
TIMELINE_LIMIT_YEARLY="0"
NUMBER_LIMIT="20"
NUMBER_LIMIT_IMPORTANT="10"
```

Timer aktivieren:

```bash
systemctl enable snapper-timeline.timer snapper-cleanup.timer
```

> `snap-pac` erstellt ab jetzt **automatisch vor und nach jedem
> pacman-Vorgang** ein Snapshot-Paar. Nichts weiter zu tun.

### 2.8 grub-btrfs installieren (Snapshots im Bootmenü)

```bash
pacman -S --needed grub-btrfs inotify-tools
systemctl enable grub-btrfsd
grub-mkconfig -o /boot/grub/grub.cfg
```

> `grub-btrfsd` überwacht `/.snapshots` und trägt neue Snapshots automatisch
> als Untermenü „Arch Linux snapshots" in GRUB ein. Damit kannst du beim Booten
> in einen alten Snapshot starten, falls ein Update etwas kaputt macht.

### 2.9 Grafiktreiber

**AMD (RX 400 oder neuer):**

```bash
pacman -S --needed mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon
```

**NVIDIA (GTX 16xx / RTX):**

```bash
pacman -S --needed nvidia-open-dkms nvidia-utils lib32-nvidia-utils
```

**Intel (iGPU/Arc):**

```bash
pacman -S --needed mesa lib32-mesa vulkan-intel lib32-vulkan-intel
```

> Bei `linux-cachyos` + NVIDIA ist die DKMS-Variante wichtig (baut das Modul
> für den Custom-Kernel). Die `-headers` sind schon installiert.

### 2.10 KDE Plasma 6 (Wayland) + Portale

```bash
pacman -S --needed \
  plasma-meta \
  xdg-desktop-portal-kde xdg-desktop-portal \
  konsole dolphin ark spectacle kate \
  sddm \
  pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber

systemctl enable sddm
```

> `plasma-meta` zieht Plasma 6 komplett; SDDM startet standardmäßig eine
> **Wayland**-Sitzung. `xdg-desktop-portal-kde` ist dabei für Screensharing,
> Dateidialoge und Flatpak-Integration unter Wayland zuständig.

### 2.11 Gaming-Pakete aus den offiziellen Repos

Steam, MangoHud, Gamemode und CoreCtrl gibt es alle offiziell:

```bash
pacman -S --needed \
  steam \
  mangohud lib32-mangohud \
  gamemode lib32-gamemode \
  corectrl
```

Benutzer für Gamemode & CoreCtrl berechtigen:

```bash
usermod -aG gamemode milos
```

CoreCtrl ohne Passwortabfrage starten lassen:

```bash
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
```

**Nur bei AMD-GPU** — volle Takt-/Spannungskontrolle für CoreCtrl freischalten:

```bash
mkdir -p /etc/default
# Kernelparameter ergänzen:
nano /etc/default/grub
# In der Zeile GRUB_CMDLINE_LINUX_DEFAULT ergänzen:
#   amdgpu.ppfeaturemask=0xffffffff
grub-mkconfig -o /boot/grub/grub.cfg
```

### 2.12 chroot verlassen & neu starten

```bash
exit
umount -R /mnt
reboot
```

USB-Stick abziehen. Das System bootet jetzt in SDDM → KDE Plasma 6 (Wayland).

---

## Teil C — Nach dem ersten Boot (als Benutzer `milos`)

### 3.1 paru installieren (AUR-Helfer)

```bash
cd ~
git clone https://aur.archlinux.org/paru.git
cd paru
makepkg -si
cd ~ && rm -rf paru
```

> Alternativ gibt es `paru` auch fertig gebaut im CachyOS-Repo:
> `sudo pacman -S paru` — beide Wege sind okay.

### 3.2 ProtonUp-Qt installieren (für Proton-GE)

```bash
paru -S protonup-qt
```

Dann:

1. **ProtonUp-Qt** starten (im Anwendungsmenü).
2. Oben „Steam" als Installationsziel wählen.
3. **Add version** → **Proton-GE** → neueste Version → **Install**.
4. **Steam komplett neu starten.**
5. In Steam: **Einstellungen → Kompatibilität → Steam Play für alle anderen
   Titel aktivieren** → als Version **GE-Proton…** auswählen.
   (Alternativ pro Spiel: Rechtsklick → Eigenschaften → Kompatibilität.)

### 3.3 MangoHud benutzen

Pro Spiel in Steam: Rechtsklick → **Eigenschaften → Startoptionen**:

```
mangohud %command%
```

Konfiguration (optional):

```bash
mkdir -p ~/.config/MangoHud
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
```

### 3.4 Gamemode benutzen

Pro Spiel in den Steam-Startoptionen (kombinierbar mit MangoHud):

```
gamemoderun mangohud %command%
```

Test, ob Gamemode läuft (während ein Spiel offen ist):

```bash
gamemoded -s      # sollte "gamemode is active" ausgeben
```

### 3.5 CoreCtrl

CoreCtrl aus dem Menü starten → unter **Einstellungen** „Bei Systemstart
starten" und „In Systemleiste minimieren" aktivieren. Profile pro Spiel/Programm
lassen sich direkt in der Oberfläche anlegen.

---

## Teil D — Kurzer Funktionstest

```bash
# Kernel korrekt?
uname -r                          # sollte ...cachyos enthalten

# Snapper okay?
sudo snapper -c root list         # Snapshots werden gelistet

# Snapshot-Automatik testen:
sudo pacman -S --needed htop      # snap-pac erzeugt pre/post-Snapshots
sudo snapper -c root list         # → neue Einträge "pacman -S ..."

# grub-btrfs okay?
ls /boot/grub/grub-btrfs.cfg      # Datei existiert nach erstem Snapshot

# Wayland-Sitzung aktiv?
echo $XDG_SESSION_TYPE            # sollte "wayland" ausgeben

# Vulkan okay? (nach Installation von vulkan-tools)
vulkaninfo --summary
```

---

## Rollback im Notfall — Kurzfassung

Wenn nach einem Update etwas kaputt ist:

1. Neustarten → im GRUB-Menü **„Arch Linux snapshots"** → funktionierenden
   Snapshot auswählen und booten (read-only Testumgebung).
2. Läuft dort alles, den Rollback dauerhaft machen:
   ```bash
   sudo snapper -c root list                   # Nummer des guten Snapshots merken
   sudo snapper -c root undochange NUMMER..0   # Änderungen seit Snapshot zurücknehmen
   reboot
   ```

---

## Spickzettel: Deine 10 Punkte → wo in der Anleitung

| # | Wunsch | Schritt |
|---|--------|---------|
| 1 | Arch mit Btrfs + Subvolumes | 1.4 – 1.7 |
| 2 | Kernel linux-cachyos | 1.8, 1.9, 2.3 |
| 3 | snapper | 2.7 |
| 4 | grub-btrfs | 2.8 |
| 5 | KDE Plasma 6 + xdg-desktop-portal-kde | 2.10 |
| 6 | Steam + ProtonUp-Qt | 2.4, 2.11, 3.2 |
| 7 | MangoHud | 2.11, 3.3 |
| 8 | Gamemode | 2.11, 3.4 |
| 9 | CoreCtrl | 2.11, 3.5 |
| 10 | paru | 3.1 |
