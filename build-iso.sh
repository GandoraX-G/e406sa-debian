#!/bin/bash
# ISO Debian 13 "trixie" per Asus E406SA (N3060, 4 GB, eMMC 32 GB).
# Eseguire su Debian 13 amd64:  sudo apt install live-build && sudo ./build-iso.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Esegui con sudo"; exit 1; }
command -v lb >/dev/null || { echo "Manca live-build"; exit 1; }
[ ! -e e406-build ] || { echo "La cartella e406-build esiste gia': rinominala o rimuovila"; exit 1; }
mkdir e406-build
cd e406-build

lb config \
  --distribution trixie \
  --architectures amd64 \
  --archive-areas "main contrib non-free non-free-firmware" \
  --apt-recommends false \
  --debian-installer live \
  --binary-images iso-hybrid \
  --bootappend-live "boot=live components quiet loglevel=3 locales=it_IT.UTF-8 keyboard-layouts=it timezone=Europe/Rome"

mkdir -p config/package-lists config/hooks/normal
INC=config/includes.chroot
mkdir -p $INC/etc/{systemd/journald.conf.d,sysctl.d,apt/apt.conf.d,profile.d,firefox-esr/policies}
mkdir -p $INC/etc/skel/.config/{labwc,waybar}

cat > config/package-lists/e406.list.chroot <<'EOF'
sudo user-setup locales console-setup keyboard-configuration
dbus-user-session libpam-systemd polkitd lxpolkit
systemd-zram-generator
firmware-linux firmware-iwlwifi firmware-realtek firmware-atheros
firmware-mediatek firmware-brcm80211 firmware-intel-graphics
firmware-intel-sound firmware-sof-signed intel-microcode
libgl1-mesa-dri mesa-va-drivers i965-va-driver vainfo
network-manager wpasupplicant wireless-regdb bluez
pipewire-audio wireplumber rtkit pavucontrol
labwc xwayland waybar wofi foot swaybg mako-notifier
swaylock brightnessctl grim slurp wlr-randr
xdg-utils xdg-desktop-portal-wlr xdg-desktop-portal-gtk
thunar gvfs udisks2 nano ca-certificates yad
elementary-xfce-icon-theme fonts-font-awesome
gsettings-desktop-schemas dconf-gsettings-backend libglib2.0-bin
calamares calamares-settings-debian qt6-wayland
fonts-dejavu fonts-noto-color-emoji adwaita-icon-theme
firefox-esr firefox-esr-l10n-it libavcodec61 webext-ublock-origin-firefox
EOF

# Memoria ed eMMC
cat > $INC/etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
EOF
echo "vm.swappiness=100" > $INC/etc/sysctl.d/99-zram.conf
# Il firmware dell'E406SA genera errori ACPI innocui: non stamparli sulla console
echo "kernel.printk = 3 4 1 3" > $INC/etc/sysctl.d/20-quiet.conf
printf '[Journal]\nSystemMaxUse=50M\n' > $INC/etc/systemd/journald.conf.d/size.conf
cat > $INC/etc/apt/apt.conf.d/99e406 <<'EOF'
APT::Install-Recommends "false";
APT::Periodic::AutocleanInterval "7";
EOF

# Firefox: H.264 al posto di VP9/AV1, decodifica su GPU
cat > $INC/etc/firefox-esr/policies/policies.json <<'EOF'
{
  "policies": {
    "DisableTelemetry": true,
    "Preferences": {
      "media.ffmpeg.vaapi.enabled": { "Value": true, "Status": "default" },
      "media.hardware-video-decoding.force-enabled": { "Value": true, "Status": "default" },
      "media.mediasource.webm.enabled": { "Value": false, "Status": "default" },
      "media.av1.enabled": { "Value": false, "Status": "default" }
    }
  }
}
EOF

# Finestra di benvenuto con scorciatoie e mini tutorial
mkdir -p $INC/usr/local/{bin,share}
cat > $INC/usr/local/share/e406-guida.txt <<'EOF'
BENVENUTO!

SCORCIATOIE (Super = tasto Windows)
  Super + H        Questa guida
  Super + D        Cerca e apri un programma
  Super + B        Firefox
  Super + Invio    Terminale
  Super + L        Blocca lo schermo
  Alt + Tab        Passa da una finestra all'altra
  Alt + F4         Chiudi la finestra

COME SI USA
  - Tasto destro sul desktop: menu con programmi, Discord,
    rete, audio, riavvio e spegnimento.
  - "Applicazioni", in basso a sinistra: cerca un programma.
  - Per installare: menu > Installa sul computer.
  - Barra in basso: finestre aperte, rete, volume,
    batteria e ora.
  - Wi-Fi: menu > Rete > Activate a connection.
  - File: menu > File.

PER NON RALLENTARE IL PC
  - Tieni aperte poche schede (2 o 3).
  - Chiudi il browser prima di giocare.
  - Per i video scegli al massimo 720p.

AGGIORNARE IL SISTEMA (dal terminale, dopo l'installazione)
  sudo apt update && sudo apt upgrade
EOF
cat > $INC/usr/local/bin/e406-guida <<'EOF'
#!/bin/sh
exec yad --text-info --title="Guida rapida" --filename=/usr/local/share/e406-guida.txt \
    --width=620 --height=520 --center --fontname="DejaVu Sans Mono 11" --button="Chiudi:0"
EOF
chmod 755 $INC/usr/local/bin/e406-guida

# Installer grafico, solo dalla sessione live
cat > $INC/usr/local/bin/e406-installa <<'EOF'
#!/bin/sh
if [ ! -d /run/live/medium ]; then
    exec yad --info --title="Installazione" --text="L'installazione si avvia solo dalla sessione live." --button="Chiudi:0"
fi
exec sudo -E calamares
EOF
chmod 755 $INC/usr/local/bin/e406-installa

# Avvio grafico dal primo terminale, senza display manager
cat > $INC/etc/profile.d/zz-labwc.sh <<'EOF'
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec labwc
fi
EOF

L=$INC/etc/skel/.config/labwc
printf 'XKB_DEFAULT_LAYOUT=it\nMOZ_ENABLE_WAYLAND=1\nGTK_THEME=Adwaita:dark\n' > $L/environment
cat > $L/autostart <<'EOF'
gsettings set org.gnome.desktop.interface color-scheme prefer-dark
gsettings set org.gnome.desktop.interface icon-theme elementary-xfce-dark
swaybg -c '#12343b' &
waybar &
mako &
lxpolkit &
e406-guida &
EOF
cat > $L/rc.xml <<'EOF'
<?xml version="1.0"?>
<labwc_config>
  <core><gap>0</gap></core>
  <theme><cornerRadius>0</cornerRadius><icon>elementary-xfce-dark</icon></theme>
  <keyboard>
    <default />
    <keybind key="W-h"><action name="Execute" command="e406-guida" /></keybind>
    <keybind key="W-Return"><action name="Execute" command="foot" /></keybind>
    <keybind key="W-d"><action name="Execute" command="wofi --show drun --allow-images" /></keybind>
    <keybind key="W-b"><action name="Execute" command="firefox-esr" /></keybind>
    <keybind key="W-l"><action name="Execute" command="swaylock -c 000000" /></keybind>
    <keybind key="XF86AudioRaiseVolume"><action name="Execute" command="wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+" /></keybind>
    <keybind key="XF86AudioLowerVolume"><action name="Execute" command="wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-" /></keybind>
    <keybind key="XF86AudioMute"><action name="Execute" command="wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" /></keybind>
    <keybind key="XF86MonBrightnessUp"><action name="Execute" command="brightnessctl set +10%" /></keybind>
    <keybind key="XF86MonBrightnessDown"><action name="Execute" command="brightnessctl set 10%-" /></keybind>
  </keyboard>
</labwc_config>
EOF
cat > $L/menu.xml <<'EOF'
<?xml version="1.0"?>
<openbox_menu>
  <menu id="root-menu" label="Menu">
    <item label="Guida e scorciatoie" icon="help-browser"><action name="Execute" command="e406-guida" /></item>
    <item label="Firefox" icon="firefox-esr"><action name="Execute" command="firefox-esr" /></item>
    <item label="Discord" icon="internet-group-chat"><action name="Execute" command="firefox-esr https://discord.com/app" /></item>
    <item label="File" icon="system-file-manager"><action name="Execute" command="thunar" /></item>
    <item label="Terminale" icon="utilities-terminal"><action name="Execute" command="foot" /></item>
    <item label="Rete" icon="network-wireless"><action name="Execute" command="foot nmtui" /></item>
    <item label="Audio" icon="audio-volume-high"><action name="Execute" command="pavucontrol" /></item>
    <separator />
    <item label="Installa sul computer" icon="system-software-install"><action name="Execute" command="e406-installa" /></item>
    <separator />
    <item label="Esci" icon="system-log-out"><action name="Exit" /></item>
    <item label="Riavvia" icon="system-reboot"><action name="Execute" command="systemctl reboot" /></item>
    <item label="Spegni" icon="system-shutdown"><action name="Execute" command="systemctl poweroff" /></item>
  </menu>
</openbox_menu>
EOF
cat > $L/themerc-override <<'EOF'
border.width: 2
window.active.border.color: #4a4f58
window.inactive.border.color: #33363d
window.active.title.bg.color: #1f4e79
window.active.label.text.color: #ffffff
window.inactive.title.bg.color: #2b2e34
window.inactive.label.text.color: #9a9ea6
window.active.button.unpressed.image.color: #ffffff
window.inactive.button.unpressed.image.color: #9a9ea6
menu.border.width: 1
menu.border.color: #4a4f58
menu.items.bg.color: #2b2e34
menu.items.text.color: #e6e6e6
menu.items.active.bg.color: #1f4e79
menu.items.active.text.color: #ffffff
menu.separator.color: #4a4f58
EOF

# Lanciatore e notifiche scuri (wofi segue il tema GTK scuro)
mkdir -p $INC/etc/skel/.config/{mako,gtk-3.0}
printf 'background-color=#2b2e34\ntext-color=#e6e6e6\nborder-color=#4a4f58\nborder-size=2\ndefault-timeout=5000\n' > $INC/etc/skel/.config/mako/config
printf '[Settings]\ngtk-application-prefer-dark-theme=1\ngtk-icon-theme-name=elementary-xfce-dark\n' > $INC/etc/skel/.config/gtk-3.0/settings.ini

W=$INC/etc/skel/.config/waybar
cat > $W/config <<'EOF'
{
  "layer": "top",
  "position": "bottom",
  "height": 32,
  "modules-left": ["custom/start", "custom/firefox", "custom/files", "custom/terminal", "wlr/taskbar"],
  "modules-right": ["tray", "network", "wireplumber", "battery", "clock"],
  "custom/start": { "format": "  Applicazioni", "on-click": "wofi --show drun --allow-images", "tooltip": false },
  "custom/firefox": { "format": "", "on-click": "firefox-esr", "tooltip-format": "Firefox" },
  "custom/files": { "format": "", "on-click": "thunar", "tooltip-format": "File" },
  "custom/terminal": { "format": "", "on-click": "foot", "tooltip-format": "Terminale" },
  "wlr/taskbar": { "format": "{icon} {title:.18}", "icon-theme": "elementary-xfce-dark", "icon-size": 16, "on-click": "minimize-raise" },
  "network": { "format-wifi": "  {signalStrength}%", "format-ethernet": "", "format-disconnected": "  No rete", "on-click": "foot nmtui" },
  "wireplumber": { "format": "  {volume}%", "format-muted": "  Muto", "on-click": "pavucontrol" },
  "battery": { "format": "  {capacity}%" },
  "clock": { "format": "  {:%H:%M}", "tooltip-format": "{:%d/%m/%Y}" }
}
EOF
cat > $W/style.css <<'EOF'
* { font-family: "DejaVu Sans", "Font Awesome 6 Free", "Font Awesome 5 Free", "FontAwesome"; font-size: 12px; border-radius: 0; min-height: 0; }
window#waybar { background: #2b2e34; color: #e6e6e6; border-top: 2px solid #4a4f58; }
#custom-start, #custom-firefox, #custom-files, #custom-terminal, #taskbar button {
  background: #353941; color: #e6e6e6; padding: 2px 9px; margin: 3px 2px;
  border: 2px solid; border-color: #5a606b #17181c #17181c #5a606b; }
#taskbar button.active { background: #1f4e79; border-color: #17181c #5a606b #5a606b #17181c; }
#custom-start { font-weight: bold; }
#tray, #network, #wireplumber, #battery, #clock { padding: 0 9px; }
EOF

# Ferma la compilazione se il tema di icone non c'e'
cat > config/hooks/normal/0200-icone.hook.chroot <<'EOF'
#!/bin/sh
set -e
test -f /usr/share/icons/elementary-xfce-dark/index.theme
EOF
chmod +x config/hooks/normal/0200-icone.hook.chroot

cat > config/hooks/normal/0100-servizi.hook.chroot <<'EOF'
#!/bin/sh
set -e
systemctl enable NetworkManager.service fstrim.timer
EOF
chmod +x config/hooks/normal/0100-servizi.hook.chroot

lb build
echo "ISO pronta in: $(pwd)"
