#!/bin/bash
# ISO Debian 13 "trixie" per Asus E406SA (N3060, 4 GB, eMMC 32 GB).
# Eseguire su Debian 13 amd64:  sudo apt install live-build git unzip xz-utils && sudo ./build-iso.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Esegui con sudo"; exit 1; }
for c in lb git unzip xz; do command -v $c >/dev/null || { echo "Manca il comando $c"; exit 1; }; done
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
labwc xwayland waybar tofi foot swaybg mako-notifier
swayidle gammastep brightnessctl grim slurp wlr-randr libnotify-bin
pcmanfm imv micro wordgrinder-ncurses bash-completion procps
tlp mpv
xdg-utils xdg-desktop-portal-wlr xdg-desktop-portal-gtk
gvfs udisks2 nano ca-certificates yad
fonts-font-awesome fonts-jetbrains-mono fonts-terminus-otb
gsettings-desktop-schemas dconf-gsettings-backend libglib2.0-bin
calamares calamares-settings-debian qt6-wayland
cracklib-runtime systemd-timesyncd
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

Aspetto: rice "LabWC Alpine Netbook" di Riccardo Palombo.

SCORCIATOIE (Super = tasto Windows)
  Super + H             Questa guida
  Super + Spazio        Cerca e apri un programma
  Super + Invio         Terminale
  Super + Shift + Q     Chiudi la finestra
  Super + F             Schermo intero
  Super + Tab           Passa da una finestra all'altra
  Super + frecce        Affianca la finestra
  Super + 1-4           Cambia area di lavoro
  Super + Shift + E     Spegni, riavvia, sospendi
  Super + P             Schermata (screenshot)

COME SI USA
  - Clic sul desktop: menu con programmi, Discord, rete
    e spegnimento.
  - Per installare: menu > Installa sul computer.
  - Wi-Fi: menu > Rete > Activate a connection.
  - Dopo 10 minuti di inattivita' il PC va in sospensione.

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

# Rice "LabWC Alpine Netbook" di Riccardo Palombo (licenza MIT), a una versione fissata
RICE_SHA=cbe6a9bef2911f6d9d9996eda69af9c738500ece
git init -q rice
git -C rice fetch -q --depth 1 https://github.com/RiccardoPP/dotfiles "$RICE_SHA"
git -C rice checkout -q FETCH_HEAD
R=rice/LabWC-Alpine-Netbook
SKEL=$INC/etc/skel
cp -r $R/home/.config/. $SKEL/.config/
mkdir -p $SKEL/{.themes,.icons,.fonts,pics/screenshot,note} $INC/usr/share/doc/e406-rice
cp $R/home/pics/*.png $SKEL/pics/
tar xf $R/WhiteSur-Light.tar.xz -C $SKEL/.themes/
tar xzf $R/Haiku.gz -C $SKEL/.icons/
unzip -q $R/ohsnap.zip -d $SKEL/.fonts/
cp rice/LICENSE $INC/usr/share/doc/e406-rice/LICENSE
rm -rf $SKEL/.config/waybar/{modules,config_top,style_top.css}
rm -f $SKEL/.config/scripts/waybar_{top,bottom}.sh
chmod +x $SKEL/.config/scripts/*

# Adattamenti per Debian e per l'E406SA
C=$SKEL/.config
sed -i -e 's|^XCURSOR_THEME=.*|XCURSOR_THEME=Adwaita|' -e 's|^BROWSER=firefox$|BROWSER=firefox-esr|' $C/labwc/environment

sed -i -e '/cursor-theme/d' \
  -e 's|^swaybg -i pics/wool-linux.png -m center|swaybg -i "$HOME/pics/wool-linux.png" -m fill|' \
  -e "s|'sudo zzz'|'systemctl suspend'|" $C/labwc/autostart
printf 'lxpolkit &\ne406-guida &\n' >> $C/labwc/autostart

sed -i -e 's|XF86_Audio|XF86Audio|g' -e 's|XF86_MonBrightness|XF86MonBrightness|g' \
  -e 's|amixer sset Master 5%-|wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-|' \
  -e 's|amixer sset Master 5%+|wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+|' \
  -e 's|amixer sset Master toggle|wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle|' \
  -e 's|identifier="Firefox"|identifier="firefox*"|' \
  -e 's|<keybind key="W-Tab">|<keybind key="W-h"><action name="Execute" command="e406-guida"/></keybind>\n    &|' \
  $C/labwc/rc.xml

cat > $C/labwc/menu.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu>
<menu id="root-menu" label="root-menu">
  <item label="Logout"><action name="Execute"><command>labwc --exit</command></action></item>
  <item label="Suspend"><action name="Execute"><command>systemctl suspend</command></action></item>
  <item label="Restart"><action name="Execute"><command>systemctl reboot</command></action></item>
  <item label="Shutdown"><action name="Execute"><command>systemctl poweroff</command></action></item>
  <separator/>
  <menu id="Power" label="Tool">
    <item label="File"><action name="Execute"><command>pcmanfm</command></action></item>
    <item label="Browser"><action name="Execute"><command>firefox-esr</command></action></item>
    <item label="Discord"><action name="Execute"><command>firefox-esr https://discord.com/app</command></action></item>
    <item label="Terminal"><action name="Execute"><command>foot</command></action></item>
    <item label="Audio"><action name="Execute"><command>pavucontrol</command></action></item>
    <item label="Video"><action name="Execute"><command>mpv --player-operation-mode=pseudo-gui</command></action></item>
  </menu>
  <separator/>
  <item label="Rete"><action name="Execute"><command>foot nmtui</command></action></item>
  <item label="Guida"><action name="Execute"><command>e406-guida</command></action></item>
  <item label="Installa sul computer"><action name="Execute"><command>e406-installa</command></action></item>
</menu>
</openbox_menu>
EOF

sed -i -e 's|sudo reboot -i|systemctl reboot|' -e 's|sudo poweroff -i|systemctl poweroff|' \
  -e 's|sudo zzz|systemctl suspend|' $C/scripts/tofi-power.sh

sed -i -e 's|"on-click": "sudo nmcli networking.*$|"on-click": "foot nmtui"|' \
  -e 's|"on-click-right": "foot sudo nmtui",|"on-click-right": "foot nmtui",|' \
  -e 's|^\([[:space:]]*\)"Firefox": \(.*\)$|&\n\1"Firefox ESR": \2|' $C/waybar/config
sed -i 's|font-family: Misc Ohsnap, Font Awesome;|font-family: Misc Ohsnap, Font Awesome, FontAwesome;|' $C/waybar/style.css

# Il font Terminus della rice non viene trovato su Debian
sed -i 's|^font=.*|font=JetBrains Mono:size=10|' $C/foot/foot.ini
grep -q '^font=JetBrains Mono:size=10$' $C/foot/foot.ini

# mpv: decodifica video sulla GPU, profilo leggero
mkdir -p $C/mpv
printf 'hwdec=vaapi\nprofile=fast\n' > $C/mpv/mpv.conf

# Senza il dizionario l'installer rifiuta qualsiasi password
cat > config/hooks/normal/0300-password.hook.chroot <<'EOF'
#!/bin/sh
set -e
[ -s /var/cache/cracklib/cracklib_dict.pwd ] || update-cracklib
test -s /var/cache/cracklib/cracklib_dict.pwd
EOF
chmod +x config/hooks/normal/0300-password.hook.chroot

# Ferma la compilazione se manca un programma usato dalla rice
cat > config/hooks/normal/0200-rice.hook.chroot <<'EOF'
#!/bin/sh
set -e
for c in labwc waybar tofi tofi-drun foot swaybg mako swayidle gammastep pcmanfm wordgrinder notify-send grim mpv tlp; do
    command -v "$c" >/dev/null || { echo "Manca il programma $c"; exit 1; }
done
EOF
chmod +x config/hooks/normal/0200-rice.hook.chroot

cat > config/hooks/normal/0100-servizi.hook.chroot <<'EOF'
#!/bin/sh
set -e
systemctl enable NetworkManager.service fstrim.timer tlp.service
EOF
chmod +x config/hooks/normal/0100-servizi.hook.chroot

lb build
echo "ISO pronta in: $(pwd)"
