# Arch Linux Gaming-Setup — Automatische Installation

Vollautomatisches Setup: Arch Linux mit Btrfs + Subvolumes, `linux-cachyos`,
Snapper, grub-btrfs, KDE Plasma 6 (Wayland), Steam, ProtonUp-Qt, MangoHud,
Gamemode, CoreCtrl und paru.

## Dateien

| Datei | Zweck |
|-------|-------|
| `01-install.sh` | Vom Arch-Live-ISO ausführen — installiert und konfiguriert **alles** automatisch |
| `02-post-boot.sh` | Nach dem ersten Boot als Benutzer ausführen — installiert paru + ProtonUp-Qt (liegt nach der Installation automatisch in deinem Home-Ordner) |
| `INSTALLATIONSANLEITUNG.md` | Die gleiche Installation als manuelle Schritt-für-Schritt-Anleitung (zum Nachlesen / falls du etwas anpassen willst) |

## So läuft es ab

### 1. Vorbereitung (einmalig)

- [Arch-ISO](https://archlinux.org/download/) herunterladen und auf einen
  USB-Stick flashen (z.B. mit [Ventoy](https://www.ventoy.net/),
  balenaEtcher oder `dd`).
- PC vom Stick im **UEFI-Modus** booten.

### 2. Im Live-System: zwei Befehle

Das Arch-ISO kann Skripte nicht von selbst starten — diese zwei Zeilen musst
du eintippen, danach läuft alles automatisch:

```bash
curl -fLO https://raw.githubusercontent.com/Mickelkes13/Hello-Milos/refs/heads/claude/arch-linux-gaming-setup-sizyg1/arch-gaming-setup/01-install.sh
bash 01-install.sh
```

> Kein Internet? Erst LAN-Kabel anschließen oder WLAN verbinden:
> `iwctl` → `station wlan0 connect "DEIN-WLAN"` → `exit`

Das Skript fragt dich nur noch nach:

1. **Ziel-Festplatte** (zeigt dir vorher eine Liste)
2. Bestätigung `LOESCHEN` (die Platte wird komplett gelöscht!)
3. **Root-Passwort**
4. **Benutzer-Passwort**

Alles andere (CPU-Microcode, Grafiktreiber AMD/NVIDIA/Intel, Repos, Pakete,
Snapper, GRUB, …) wird automatisch erkannt und eingerichtet.

### 3. Nach dem Reboot: ein Befehl

USB-Stick abziehen, in KDE Plasma anmelden, Konsole öffnen:

```bash
bash ~/02-post-boot.sh
```

Installiert paru und ProtonUp-Qt und schreibt die MangoHud-Konfiguration.

### 4. Letzte Klicks (lässt sich nicht scripten)

- Steam starten und **einloggen**.
- ProtonUp-Qt öffnen → Ziel „Steam" → **Add version** → **Proton-GE** → Install.
- Steam neu starten → Einstellungen → Kompatibilität → **Steam Play für alle
  anderen Titel aktivieren** → GE-Proton wählen.
- Pro Spiel in den Startoptionen: `gamemoderun mangohud %command%`

## Standardwerte (im Kopf von `01-install.sh` änderbar)

| Einstellung | Wert |
|-------------|------|
| Benutzername | `milos` |
| Hostname | `arch-gaming` |
| Zeitzone | `Europe/Berlin` |
| Tastatur/Locale | Deutsch (`de-latin1` / `de_DE.UTF-8`) |

## Hinweise

- **Dual-Boot wird nicht unterstützt** — das Skript löscht die gewählte Platte
  komplett. Für Dual-Boot die manuelle Anleitung nutzen und die
  Partitionierung anpassen.
- Bricht das Skript mit einem Fehler ab (z.B. Mirror-Aussetzer), einfach
  neu starten — es beginnt sauber von vorn.
- Rollback im Notfall: GRUB-Menü → „Arch Linux snapshots" → funktionierenden
  Snapshot booten, dann `sudo snapper -c root undochange NUMMER..0`.
