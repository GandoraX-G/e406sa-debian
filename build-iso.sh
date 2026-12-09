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
  --bootappend-live "boot=live components quiet loglevel=3 mem_sleep_default=deep locales=it_IT.UTF-8 keyboard-layouts=it timezone=Europe/Rome"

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
tlp mpv earlyoom
xdg-utils xdg-desktop-portal-wlr xdg-desktop-portal-gtk
gvfs gvfs-backends udisks2 nano ca-certificates yad
fonts-font-awesome fonts-jetbrains-mono fonts-terminus-otb
gsettings-desktop-schemas dconf-gsettings-backend libglib2.0-bin
calamares calamares-settings-debian qt6-wayland squashfs-tools libxml2-utils
cracklib-runtime systemd-timesyncd wamerican fontconfig unattended-upgrades
fonts-dejavu fonts-noto-color-emoji adwaita-icon-theme
firefox-esr firefox-esr-l10n-it webext-ublock-origin-firefox
EOF

# Memoria ed eMMC
cat > $INC/etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
EOF
printf 'vm.swappiness=100\nvm.page-cluster=0\n' > $INC/etc/sysctl.d/99-zram.conf
# Con i valori di default il kernel può tenere sporchi fino al 20% della RAM
# (~750 MB) prima di scriverli: quando li svuota, la eMMC si intasa e il
# portatile si blocca per secondi. Svuotiamo prima, in blocchi più piccoli.
printf 'vm.dirty_ratio=10\nvm.dirty_background_ratio=5\n' > $INC/etc/sysctl.d/99-emmc.conf
# Il firmware dell'E406SA genera errori ACPI innocui: non stamparli sulla console
echo "kernel.printk = 3 4 1 3" > $INC/etc/sysctl.d/20-quiet.conf
printf '[Journal]\nSystemMaxUse=50M\n' > $INC/etc/systemd/journald.conf.d/size.conf
cat > $INC/etc/apt/apt.conf.d/99e406 <<'EOF'
APT::Install-Recommends "false";
EOF

# Aggiornamenti di sicurezza automatici: solo la suite trixie-security, nessun
# riavvio automatico (lo decide l'utente) e pulizia di dipendenze e kernel
# vecchi, per non riempire la eMMC da 32 GB.
cat > $INC/etc/apt/apt.conf.d/50unattended-upgrades <<'EOF'
// Generato da build-iso.sh
Unattended-Upgrade::Origins-Pattern {
        "origin=Debian,codename=trixie-security,label=Debian-Security";
};

Unattended-Upgrade::Package-Blacklist {
};

Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Automatic-Reboot-WithUsers "false";

Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Remove-New-Unused-Dependencies "true";
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";

Unattended-Upgrade::MinimalSteps "true";
EOF

cat > $INC/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF

# Nella sessione live l'orologio può essere sbagliato (batteria tampone
# scarica) e apt rifiuta gli indici con "Release file ... is not valid yet".
# systemd-timesyncd corregge l'ora appena c'è la rete; fino ad allora questo
# file toglie i controlli legati alla data. Lo scrive un hook di avvio di
# live-config, quindi resta nella sola sessione live e non nel sistema
# installato, dove i controlli di apt restano attivi.
mkdir -p $INC/lib/live/config
cat > $INC/lib/live/config/2000-e406-orologio <<'EOF'
#!/bin/sh
printf 'Acquire::Check-Date "false";\nAcquire::Check-Valid-Until "false";\n' \
    > /etc/apt/apt.conf.d/99-e406-orologio
EOF
chmod +x $INC/lib/live/config/2000-e406-orologio

# Firefox: H.264 al posto di VP9/AV1, decodifica su GPU. Con 4 GB di RAM due
# processi di contenuto bastano (il default è 8) e le schede inattive vengono
# scaricate quando la memoria scarseggia; il salvataggio della sessione su
# disco si fa ogni 5 minuti invece che ogni 15 secondi, per non consumare la eMMC.
cat > $INC/etc/firefox-esr/policies/policies.json <<'EOF'
{
  "policies": {
    "DisableTelemetry": true,
    "Preferences": {
      "media.ffmpeg.vaapi.enabled": { "Value": true, "Status": "default" },
      "media.hardware-video-decoding.force-enabled": { "Value": true, "Status": "default" },
      "media.mediasource.webm.enabled": { "Value": false, "Status": "default" },
      "media.av1.enabled": { "Value": false, "Status": "default" },
      "dom.ipc.processCount": { "Value": 2, "Status": "default" },
      "browser.tabs.unloadOnLowMemory": { "Value": true, "Status": "default" },
      "browser.sessionstore.interval": { "Value": 300000, "Status": "default" }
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

LA BARRA IN BASSO
  a sinistra            Finestre aperte: clic per ridurle o riaprirle.
                        Il titolo è tagliato: col mouse sul bottone
                        vedi nome del programma e titolo intero.
  DIARIO                Blocco note a tutto schermo
  CALDO / NEUTRO        Colore dello schermo: clic per cambiarlo
  WIFI                  Rete: clic apre la configurazione
  BAT 87%               Batteria; "+" vuol dire in carica
  data e ora            Ora del sistema

COME SI USA
  - Clic sul desktop: menu con programmi, rete, guida e spegnimento.
    (Anche il tasto destro sul titolo di una finestra apre il suo menu.)
  - Per installare: menu > Installa sul computer.
  - Wi-Fi: menu > Rete.
  - Dopo 10 minuti di inattività il PC va in sospensione.
  - Tema scuro: dal terminale scrivi e406-tema scuro. Con
    e406-tema chiaro torni ai colori della rice. Cambiano barra,
    menu, notifiche, lanciatore e sfondo.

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

# Aggiornamento di un'installazione gia' fatta da una ISO nuova, senza
# reinstallare: copia interfaccia e file di sistema, con backup.
install -m 755 ../e406-aggiorna.sh $INC/usr/local/bin/e406-aggiorna

# Tema scuro a richiesta: aggiunge o toglie le regole scure di barra, menu,
# notifiche e lanciatore. Il tema chiaro resta quello predefinito.
install -m 755 ../e406-tema.sh $INC/usr/local/bin/e406-tema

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
# Sfondo scuro per e406-tema: la stessa trama della rice con i colori scuri
# della barra. Il file e' nel repository, non nella rice.
install -m 644 ../sfondo-scuro.png $SKEL/pics/wool-scuro.png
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
  -e "s|'sudo zzz'|'systemctl suspend'|" \
  -e "s|font-name 'Misc OhSnap 8'|font-name 'DejaVu Sans 10'|" $C/labwc/autostart
printf 'lxpolkit &\ne406-guida &\n' >> $C/labwc/autostart

sed -i -e 's|XF86_Audio|XF86Audio|g' -e 's|XF86_MonBrightness|XF86MonBrightness|g' \
  -e 's|amixer sset Master 5%-|wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-|' \
  -e 's|amixer sset Master 5%+|wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+|' \
  -e 's|amixer sset Master toggle|wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle|' \
  -e 's|identifier="Firefox"|identifier="firefox*"|' \
  -e 's|<keybind key="W-Tab">|<keybind key="W-h"><action name="Execute" command="e406-guida"/></keybind>\n    &|' \
  $C/labwc/rc.xml

# Menu del desktop e delle finestre, in italiano. Senza un client-menu il
# tasto destro sul titolo di una finestra non apriva niente.
cat > $C/labwc/menu.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu>
<menu id="root-menu" label="root-menu">
  <menu id="Programmi" label="Programmi">
    <item label="File manager"><action name="Execute"><command>pcmanfm</command></action></item>
    <item label="Browser"><action name="Execute"><command>firefox-esr</command></action></item>
    <item label="Discord"><action name="Execute"><command>firefox-esr https://discord.com/app</command></action></item>
    <item label="Terminale"><action name="Execute"><command>foot</command></action></item>
    <item label="Diario"><action name="Execute"><command>foot --title=Diario wordgrinder ~/note/start.wg</command></action></item>
    <item label="Audio"><action name="Execute"><command>pavucontrol</command></action></item>
    <item label="Video"><action name="Execute"><command>mpv --player-operation-mode=pseudo-gui</command></action></item>
  </menu>
  <separator/>
  <item label="Rete"><action name="Execute"><command>foot nmtui</command></action></item>
  <item label="Guida rapida"><action name="Execute"><command>e406-guida</command></action></item>
  <item label="Installa sul computer"><action name="Execute"><command>e406-installa</command></action></item>
  <separator/>
  <item label="Sospendi"><action name="Execute"><command>systemctl suspend</command></action></item>
  <item label="Riavvia"><action name="Execute"><command>systemctl reboot</command></action></item>
  <item label="Spegni il computer"><action name="Execute"><command>systemctl poweroff</command></action></item>
  <item label="Esci dalla sessione"><action name="Execute"><command>labwc --exit</command></action></item>
</menu>
<menu id="client-menu" label="client-menu">
  <item label="Ingrandisci"><action name="ToggleMaximize"/></item>
  <item label="Schermo intero"><action name="ToggleFullscreen"/></item>
  <item label="Riduci a icona"><action name="Iconify"/></item>
  <separator/>
  <menu id="Aree" label="Manda all'area">
    <item label="Area 1"><action name="SendToDesktop" to="1" follow="yes"/></item>
    <item label="Area 2"><action name="SendToDesktop" to="2" follow="yes"/></item>
    <item label="Area 3"><action name="SendToDesktop" to="3" follow="yes"/></item>
    <item label="Area 4"><action name="SendToDesktop" to="4" follow="yes"/></item>
  </menu>
  <separator/>
  <item label="Chiudi"><action name="Close"/></item>
</menu>
</openbox_menu>
EOF

# Menu di spegnimento (Super + Shift + E): voci e comandi in italiano
cat > $C/scripts/tofi-power.sh <<'EOF'
#!/bin/sh
# Rice "LabWC Alpine Netbook" di Riccardo Palombo: le voci erano in inglese e
# i comandi usavano sudo, che qui non serve (polkit se ne occupa).
case $(printf '%s\n' "Sospendi" "Riavvia" "Spegni il computer" "Esci dalla sessione" \
    | tofi -c ~/.config/tofi/config_power_bottom "$@") in
    "Sospendi")
        systemctl suspend
        ;;
    "Riavvia")
        systemctl reboot
        ;;
    "Spegni il computer")
        systemctl poweroff
        ;;
    "Esci dalla sessione")
        labwc --exit
        ;;
esac
EOF
chmod 755 $C/scripts/tofi-power.sh

# La rice stampava due glifi privati (luna e sole) presi dal font Ohsnap: dove
# il font non arriva restano quadratini. Il modulo della barra ora legge testo.
cat > $C/scripts/gammastep.sh <<'EOF'
#!/bin/sh
# Rice "LabWC Alpine Netbook" di Riccardo Palombo, adattato: testo al posto
# delle icone, e chiusura gentile di gammastep invece di kill -9.
if [ "${1:-}" = "toggle" ]; then
    if pgrep -x gammastep >/dev/null 2>&1; then
        pkill -x gammastep
    else
        gammastep -O 5600 >/dev/null 2>&1 &
    fi
fi

if pgrep -x gammastep >/dev/null 2>&1; then
    printf 'CALDO\n'
else
    printf 'NEUTRO\n'
fi
EOF
chmod 755 $C/scripts/gammastep.sh

# Barra in basso: solo etichette di testo. I glifi Font Awesome e Nerd Font
# della rice originale (wifi, batteria, matita) dipendono da un font che qui
# non c'e' e diventavano quadratini.
# Il taskbar non ha un'opzione max-length in waybar 0.12: la lunghezza si
# limita nella stringa di formato. Mostriamo il titolo della finestra tagliato
# a 14 caratteri ({title:.14}); il titolo intero resta nel tooltip.
cat > $C/waybar/config <<'EOF'
{
    "layer": "bottom",
    "position": "bottom",
    "height": 28,
    "margin": "0 4 4 4",
    "spacing": 10,
    "modules-left": ["wlr/taskbar"],
    "modules-right": ["custom/write", "custom/gammastep", "network", "battery", "clock"],

    "wlr/taskbar": {
        "format": "{title:.14}",
        "icon-size": 18,
        "icon-theme": "Haiku",
        "on-click": "minimize-raise",
        "on-click-middle": "close",
        "tooltip-format": "{name}: {title}",
        "sort-by-app-id": true
    },

    "custom/write": {
        "format": "DIARIO",
        "on-click": "foot --title=Diario wordgrinder ~/note/start.wg",
        "tooltip": false
    },

    "custom/gammastep": {
        "format": "{}",
        "tooltip": false,
        "interval": 10,
        "exec": "$HOME/.config/scripts/gammastep.sh",
        "on-click": "$HOME/.config/scripts/gammastep.sh toggle"
    },

    "network": {
        "format-wifi": "WIFI",
        "format-ethernet": "LAN",
        "format-linked": "RETE",
        "format-disconnected": "WIFI OFF",
        "format-disabled": "WIFI OFF",
        "tooltip-format": "{essid} [{signalStrength}%]",
        "tooltip-format-ethernet": "{ifname}",
        "tooltip-format-disconnected": "Nessuna rete",
        "on-click": "foot nmtui",
        "on-click-right": "foot nmtui"
    },

    "battery": {
        "states": { "warning": 15, "critical": 5 },
        "format": "BAT {capacity}%",
        "format-charging": "BAT {capacity}% +",
        "tooltip-format": "{capacity}% - {power} W"
    },

    "clock": {
        "format": "{:%d/%m %H:%M}",
        "format-alt": "{:%d/%m/%Y %H:%M}",
        "tooltip": false
    }
}
EOF

cat > $C/waybar/style.css <<'EOF'
/* Rice "LabWC Alpine Netbook" di Riccardo Palombo, sfoltita: via le regole
   dei moduli che non usiamo e i glifi al posto del testo. */
* {
    font-family: "JetBrains Mono", "DejaVu Sans", sans-serif;
    font-size: 11px;
    font-weight: bold;
    margin-top: 1px;
}

window#waybar {
    background-color: transparent;
    color: #000000;
}

window#waybar.hidden {
    opacity: 0.2;
}

button {
    border: none;
    border-radius: 0;
}

/* Il tema del desktop disegna l'ombra anche sui bottoni della barra */
button:hover {
    background: inherit;
    box-shadow: none;
}

#taskbar {
    padding-top: 0;
    margin: 0;
}

#taskbar button {
    background-color: #FFFACD;
    margin-right: 2px;
    color: #000000;
    padding: 0 8px;
    border: 1px solid #000000;
}

#taskbar button:hover {
    background-color: #FFCD1C;
}

#taskbar button.active {
    background-color: #22AA99;
    color: #000000;
}

.modules-left {
    margin: 0;
    padding: 0;
}

.modules-right {
    padding: 0 4px;
    background-color: #FFFACD;
    border: 1px solid #000000;
}

#custom-write,
#custom-gammastep,
#network,
#battery,
#clock {
    padding: 0 6px;
}

/* Stato della barra con i colori della rice: crema #FFFACD, giallo #FFCD1C,
   viola #281733, nero. Contrasti sul testo: nero su giallo 14:1, nero su
   rosso 5,2:1, crema su viola 16:1. Prima c'erano un grigio e un rosso fuori
   palette (#5f5f57, #B00020).
   Sono blocchi su una riga perche' l'hook 0200 e verify-iso.sh li cercano
   come testo esatto. */
#network.disconnected, #network.disabled { background-color: #281733; color: #FFFACD; }

#battery.warning:not(.charging) { background-color: #FFCD1C; color: #000000; }

#battery.critical:not(.charging) { background-color: #FF0000; color: #000000;
    animation-name: blink;
    animation-duration: 1s;
    animation-timing-function: linear;
    animation-iteration-count: infinite;
    animation-direction: alternate;
}

@keyframes blink {
    to {
        background-color: #000000;
        color: #FFFACD;
    }
}

tooltip {
    background-color: #281733;
    border: 1px solid #000000;
    border-radius: 0;
    padding: 0;
}

tooltip label {
    color: #FFFFFF;
    padding: 0 6px;
}
EOF

# Notifiche: il font della rice (Ohsnap) non ha tutte le lettere accentate,
# e la finestra era larga 120 px. Testo in JetBrains Mono, piu' larga.
cat > $C/mako/config <<'EOF'
sort=-time
layer=overlay
background-color=#FFFACD
text-color=#000000
width=280
outer-margin=4
padding=8
border-size=1
border-color=#000000
border-radius=0
icons=0
default-timeout=5000
font=JetBrains Mono 10
text-alignment=left
max-visible=3

[urgency=high]
background-color=#FF0000
border-color=#000000
default-timeout=8000
EOF

# Launcher (Super + Spazio) e menu di spegnimento: font con tutti i caratteri
sed -i -e 's|^font = Misc OhSnap Bold$|font = JetBrains Mono Bold|' \
    -e 's|^font-size = 9$|font-size = 12|' \
    -e 's|^height = 26$|height = 30|' $C/tofi/config
sed -i -e 's|^font = Misc OhSnap Bold$|font = JetBrains Mono Bold|' \
    -e 's|^font-size = 9$|font-size = 11|' \
    -e 's|^height = 26$|height = 28|' \
    -e 's|^prompt-text = .*$|prompt-text = "Vuoi davvero uscire?"|' \
    $C/tofi/config_power_bottom

# Selezione leggibile: crema su nero (tofi >= 0.8 colora anche lo sfondo della
# riga scelta); prima era crema su verde acqua, contrasto 2,8:1.
sed -i -e 's|^selection-color = #FFFACD$|selection-color = #000000|' \
    -e 's|^#selection-background = #FFFFFF$|selection-background = #FFFACD|' $C/tofi/config
sed -i -e 's|^selection-color = #FF0000$|selection-color = #FFFACD\nselection-background = #281733|' \
    $C/tofi/config_power_bottom

# Il menu sceglieva la voce attiva con testo crema su verde acqua (2,8:1):
# la voce sotto il puntatore era la meno leggibile. Ora e' crema con testo nero.
sed -i -e 's|^ menu.items.active.bg.color: #22AA99$| menu.items.active.bg.color: #FFFACD|' \
    -e 's|^ menu.items.active.text.color: #FFFACD$| menu.items.active.text.color: #000000|' \
    $C/labwc/themerc-override
grep -q 'menu.items.active.bg.color: #FFFACD' $C/labwc/themerc-override

# Il font Terminus della rice non viene trovato su Debian
sed -i 's|^font=.*|font=JetBrains Mono:size=10|' $C/foot/foot.ini
grep -q '^font=JetBrains Mono:size=10$' $C/foot/foot.ini

# Nel tema monokai-stone il nero (#403E41) sullo sfondo #3b224c ha un contrasto
# di 1,3:1, cioè il testo colorato di nero è invisibile: lo schiariamo.
sed -i 's|^regular0=403E41$|regular0=9a92b8|' $C/foot/monokai-stone
grep -q '^regular0=9a92b8$' $C/foot/monokai-stone

# Anche bright0 (#727072) resta sotto la soglia di leggibilità 3:1 sullo
# sfondo #3b224c (2,8:1): lo schiariamo appena, restando più chiaro di regular0.
sed -i 's|^bright0=727072$|bright0=a2a0ae|' $C/foot/monokai-stone
grep -q '^bright0=a2a0ae$' $C/foot/monokai-stone

# mpv: decodifica video sulla GPU, profilo leggero
mkdir -p $C/mpv
printf 'hwdec=vaapi\nprofile=fast\n' > $C/mpv/mpv.conf

# cracklib-runtime non contiene alcun dizionario: update-cracklib lo costruisce
# dalle parole in /usr/share/dict, che senza wamerican è vuota. In quel caso
# libpwquality risponde "error loading dictionary" e l'installer rifiuta
# qualsiasi password.
cat > config/hooks/normal/0300-password.hook.chroot <<'EOF'
#!/bin/sh
set -e
test -s /usr/share/dict/words || { echo "Manca /usr/share/dict/words: installa wamerican"; exit 1; }
update-cracklib
dimensione=$(stat -c %s /var/cache/cracklib/cracklib_dict.pwd 2>/dev/null || echo 0)
if [ "$dimensione" -lt 100000 ]; then
    echo "Dizionario cracklib vuoto o assente ($dimensione byte): l'installer rifiuterebbe ogni password"
    exit 1
fi
echo "Dizionario cracklib: $dimensione byte"

# Il file può esistere ma essere inutilizzabile (dizionario corrotto, percorso
# diverso): solo cracklib-check dice se una password viene davvero accettata.
esito () {
    # $1 = password; stampa il solo messaggio di cracklib-check
    printf '%s\n' "$1" | cracklib-check | cut -d: -f2- | sed 's/^ //'
}

debole=$(esito password)
forte=$(esito Vq7mTz2RpLk9)
echo "cracklib-check password: $debole"
echo "cracklib-check Vq7mTz2RpLk9: $forte"
if [ "$debole" = "OK" ]; then
    echo "cracklib accetta una password da dizionario: il controllo dell'installer non funziona"
    exit 1
fi
if [ "$forte" != "OK" ]; then
    echo "cracklib rifiuta una password robusta ($forte): dizionario inutilizzabile"
    exit 1
fi
echo "cracklib riconosce le password deboli e accetta quelle robuste"
EOF
chmod +x config/hooks/normal/0300-password.hook.chroot

# Gli aggiornamenti automatici hanno senso solo se la suite di sicurezza è nei
# sorgenti apt: altrimenti unattended-upgrades non farebbe nulla, in silenzio.
cat > config/hooks/normal/0400-aggiornamenti.hook.chroot <<'EOF'
#!/bin/sh
set -e
if ! grep -rqs 'trixie-security' /etc/apt/sources.list /etc/apt/sources.list.d/; then
    echo "Aggiungo trixie-security ai sorgenti apt"
    echo "deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware" >> /etc/apt/sources.list
fi
grep -rqs 'trixie-security' /etc/apt/sources.list /etc/apt/sources.list.d/ \
    || { echo "I sorgenti apt non includono trixie-security"; exit 1; }

command -v unattended-upgrade >/dev/null || { echo "Manca unattended-upgrades"; exit 1; }

# Un errore di sintassi in apt.conf.d fa uscire apt-config con 100
apt-config dump >/dev/null
controlla () {
    apt-config dump | grep -qF -- "$1" || { echo "Configurazione apt mancante: $1"; exit 1; }
}
controlla 'Unattended-Upgrade::Automatic-Reboot "false";'
controlla 'Unattended-Upgrade::Remove-Unused-Dependencies "true";'
controlla 'Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";'
controlla 'Unattended-Upgrade::Origins-Pattern:: "origin=Debian,codename=trixie-security,label=Debian-Security";'
controlla 'APT::Periodic::Unattended-Upgrade "1";'
controlla 'APT::Periodic::AutocleanInterval "7";'
echo "Aggiornamenti di sicurezza automatici configurati"
EOF
chmod +x config/hooks/normal/0400-aggiornamenti.hook.chroot

# Ferma la compilazione se manca un programma usato dalla rice o se un
# adattamento ha smesso di combaciare con la versione fissata della rice
cat > config/hooks/normal/0200-rice.hook.chroot <<'EOF'
#!/bin/sh
set -e
for c in labwc waybar tofi tofi-drun foot swaybg mako swayidle gammastep pcmanfm wordgrinder notify-send grim mpv tlp xmllint fc-match; do
    command -v "$c" >/dev/null || { echo "Manca il programma $c"; exit 1; }
done

D=/etc/skel/.config
controlla () {
    grep -qF -- "$2" "$1" || { echo "Adattamento non applicato: manca \"$2\" in $1"; exit 1; }
}

controlla "$D/labwc/environment"    'XCURSOR_THEME=Adwaita'
controlla "$D/labwc/environment"    'BROWSER=firefox-esr'
controlla "$D/labwc/autostart"      'wool-linux.png'
controlla "$D/labwc/autostart"      'systemctl suspend'
controlla "$D/labwc/rc.xml"         'wpctl set-volume'
controlla "$D/labwc/rc.xml"         'command="e406-guida"'
controlla "$D/labwc/rc.xml"         'identifier="firefox*"'
controlla "$D/scripts/tofi-power.sh" 'systemctl reboot'
controlla "$D/scripts/tofi-power.sh" 'Esci dalla sessione'
controlla "$D/scripts/gammastep.sh"   'CALDO'

# Etichette della barra e voci del menu: testi, non icone di font esterni
controlla "$D/waybar/config"        '"format": "{title:.14}"'
controlla "$D/waybar/config"        '"sort-by-app-id": true'
controlla "$D/waybar/config"        '"format": "DIARIO"'
controlla "$D/waybar/config"        '"format-wifi": "WIFI"'
controlla "$D/waybar/config"        '"format": "BAT {capacity}%"'
controlla "$D/waybar/config"        '"format": "{:%d/%m %H:%M}"'
controlla "$D/waybar/style.css"     'font-family: "JetBrains Mono"'
controlla "$D/waybar/style.css"     '#network.disconnected, #network.disabled { background-color: #281733; color: #FFFACD; }'
controlla "$D/waybar/style.css"     '#battery.warning:not(.charging) { background-color: #FFCD1C; color: #000000; }'
controlla "$D/waybar/style.css"     '#battery.critical:not(.charging) { background-color: #FF0000; color: #000000;'
controlla "$D/mako/config"          'font=JetBrains Mono 10'
controlla "$D/labwc/menu.xml"       'id="client-menu"'
controlla "$D/labwc/menu.xml"       'Spegni il computer'
controlla "$D/tofi/config_power_bottom" 'Vuoi davvero uscire?'

# Tema scuro: e406-tema aggiunge le regole scure in fondo a style.css e
# cambia i colori di menu, notifiche e lanciatore. Il blocco deve esserci,
# altrimenti "e406-tema scuro" non farebbe niente.
[ -x /usr/local/bin/e406-tema ] || { echo "Manca /usr/local/bin/e406-tema"; exit 1; }
controlla /usr/local/bin/e406-tema 'e406-tema scuro: inizio'
controlla /usr/local/bin/e406-tema 'background-color: #281733;'

# Sfondo scuro: senza questo file "e406-tema scuro" lascerebbe lo sfondo
# chiaro. Il controllo legge i primi byte, cioe' la firma PNG.
[ -f /etc/skel/pics/wool-scuro.png ] || { echo "Manca lo sfondo scuro pics/wool-scuro.png"; exit 1; }
firma=$(head -c 8 /etc/skel/pics/wool-scuro.png | od -An -tx1 | tr -d ' \n')
[ "$firma" = "89504e470d0a1a0a" ] || { echo "pics/wool-scuro.png non e' un PNG (firma $firma)"; exit 1; }
controlla /usr/local/bin/e406-tema 'pics/wool-scuro.png'

# Un byte fuori da ASCII in questi file vuol dire un glifo privato del font
# della rice (o un accento scritto male): sulla barra diventa un quadratino.
# Il testo della guida e' escluso: li' gli accenti sono voluti.
solo_ascii () {
    fuori=$(LC_ALL=C tr -d '\000-\177' < "$1" | wc -c)
    [ "$fuori" -eq 0 ] || {
        echo "Caratteri non ASCII in $1 ($fuori byte): la barra li mostra come quadratini"
        exit 1
    }
}
for f in "$D"/waybar/config "$D"/waybar/style.css "$D"/mako/config \
    "$D"/labwc/menu.xml "$D"/tofi/config "$D"/tofi/config_power \
    "$D"/tofi/config_power_bottom "$D"/scripts/tofi-power.sh \
    "$D"/scripts/gammastep.sh
do
    solo_ascii "$f"
done
echo "Interfaccia: etichette di testo, nessun glifo di font mancante"

for f in "$D/labwc/rc.xml" "$D/labwc/menu.xml"; do
    xmllint --noout "$f" || { echo "XML non valido: $f"; exit 1; }
done

# Se il nome del font non esiste, fontconfig ripiega su un font proporzionale
# (tipicamente DejaVu Sans) e foot rende il terminale illeggibile.
famiglia=$(fc-match --format='%{family}\n' "JetBrains Mono" | head -1)
[ "$famiglia" = "JetBrains Mono" ] || {
    echo "Font JetBrains Mono non disponibile: fontconfig propone \"$famiglia\""
    exit 1
}

# Contrasto WCAG 2.1 dei 16 colori della palette rispetto allo sfondo: sotto
# 3:1 il testo scritto con quello slot è illeggibile. È successo davvero con
# regular0=403E41 sullo sfondo #3b224c, che stava a 1,3:1.
tema=$(sed -n 's|^include=~/\.config/foot/\(.*\)$|\1|p' "$D/foot/foot.ini" | head -1)
tema="$D/foot/${tema:-monokai-stone}"
[ -f "$tema" ] || { echo "Palette del terminale non trovata: $tema"; exit 1; }
if contrasto=$(awk -v soglia=3 '
BEGIN {
    hex = "0123456789abcdef"
    for (i = 1; i <= 16; i++) valore[substr(hex, i, 1)] = i - 1
}
function dec(byte) { return 16 * valore[substr(byte, 1, 1)] + valore[substr(byte, 2, 1)] }
function lin(c) {
    c /= 255
    if (c <= 0.03928) return c / 12.92
    return ((c + 0.055) / 1.055) ^ 2.4
}
function lum(h) {
    return 0.2126 * lin(dec(substr(h, 1, 2))) + 0.7152 * lin(dec(substr(h, 3, 2))) + 0.0722 * lin(dec(substr(h, 5, 2)))
}
{
    sub(/#.*/, "")
    i = index($0, "=")
    if (i == 0) next
    chiave = substr($0, 1, i - 1)
    gsub(/[ \t]/, "", chiave)
    colore = tolower(substr($0, i + 1))
    gsub(/[ \t]/, "", colore)
    if (colore !~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]$/) next
    if (chiave == "background") sfondo = colore
    else if (chiave ~ /^(regular|bright)[0-7]$/) slot[chiave] = colore
}
END {
    if (sfondo == "") { print "manca background nella palette"; exit 1 }
    luminosita = lum(sfondo)
    bassi = 0
    printf "sfondo=%s\n", sfondo
    for (n = 0; n < 16; n++) {
        gruppo = (n < 8) ? "regular" : "bright"
        chiave = gruppo "" (n % 8)
        if (!(chiave in slot)) { printf "MANCA %s\n", chiave; bassi++; continue }
        colore = slot[chiave]
        l = lum(colore)
        if (l > luminosita) rapporto = (l + 0.05) / (luminosita + 0.05)
        else rapporto = (luminosita + 0.05) / (l + 0.05)
        printf "%s=%s %.2f:1\n", chiave, colore, rapporto
        if (rapporto < soglia) {
            if (chiave == "regular0" && colore == sfondo) printf "  (regular0 uguale allo sfondo: tollerato)\n"
            else { printf "  BASSO: %s=%s su sfondo %s, contrasto %.2f:1\n", chiave, colore, sfondo, rapporto; bassi++ }
        }
    }
    if (bassi > 0) exit 1
}
' "$tema"); then
    echo "$contrasto"
    echo "Contrasto della palette: tutti i 16 colori almeno 3:1 rispetto allo sfondo"
else
    echo "$contrasto"
    echo "Palette illeggibile: almeno un colore sotto 3:1 rispetto allo sfondo"
    exit 1
fi
EOF
chmod +x config/hooks/normal/0200-rice.hook.chroot

cat > config/hooks/normal/0100-servizi.hook.chroot <<'EOF'
#!/bin/sh
set -e
# Con 4 GB di RAM, quando la memoria si riempie il kernel uccide un processo
# solo dopo secondi di blocco totale (e con lo swap sulla eMMC molti di più):
# earlyoom interviene prima. Fa lo stesso mestiere di systemd-oomd, quindi ne
# lasciamo attivo uno solo.
systemctl mask systemd-oomd.service
systemctl enable earlyoom.service
systemctl is-enabled earlyoom.service >/dev/null || {
    echo "earlyoom non abilitato"; exit 1
}

# Lo zram si attiva con un generatore di systemd letto all'avvio: se manca il
# generatore, la configurazione o il modulo, la macchina finisce a swappare
# sulla eMMC senza dirlo a nessuno.
test -x /usr/lib/systemd/system-generators/zram-generator || {
    echo "Manca il generatore zram di systemd (systemd-zram-generator)"; exit 1
}
grep -q '^zram-size' /etc/systemd/zram-generator.conf || {
    echo "zram-generator.conf non imposta zram-size"; exit 1
}
ls /lib/modules/*/kernel/drivers/block/zram/zram.ko* >/dev/null 2>&1 || {
    echo "Manca il modulo zram nel kernel installato"; exit 1
}
# apt-daily*.timer fanno girare unattended-upgrades: li abilitiamo
# esplicitamente, così gli aggiornamenti non dipendono dai preset.
systemctl enable apt-daily.timer apt-daily-upgrade.timer
systemctl is-enabled apt-daily-upgrade.timer >/dev/null || {
    echo "apt-daily-upgrade.timer non abilitato"; exit 1
}
# Se la batteria tampone del portatile è scarica l'orologio parte da un anno
# sbagliato e apt rifiuta gli indici ("Release file ... is not valid yet"):
# con l'ora sincronizzata l'errore sparisce. In Debian systemd-timesyncd non è
# attivo di default, quindi lo abilitiamo esplicitamente.
systemctl enable systemd-timesyncd.service
systemctl is-enabled systemd-timesyncd.service >/dev/null || {
    echo "systemd-timesyncd non abilitato"; exit 1
}
test -x /lib/live/config/2000-e406-orologio || {
    echo "Manca l'hook di avvio che tollera l'orologio sbagliato nella live"; exit 1
}
EOF
chmod +x config/hooks/normal/0100-servizi.hook.chroot

lb build
echo "ISO pronta in: $(pwd)"
