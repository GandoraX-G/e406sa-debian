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
mkdir -p $INC/etc/{systemd/journald.conf.d,systemd/sleep.conf.d,sysctl.d,apt/apt.conf.d,profile.d,firefox-esr/policies}
# Sospensione profonda (S3) per l'E406SA: systemd la sceglie prima di ogni
# sospensione e ripiega su s2idle se il kernel non supporta deep.
cat > $INC/etc/systemd/sleep.conf.d/60-e406.conf <<'EOF'
[Sleep]
MemorySleepMode=deep s2idle
EOF

cat > config/package-lists/e406.list.chroot <<'EOF'
sudo user-setup locales console-setup keyboard-configuration
dbus-user-session libpam-systemd polkitd
systemd-zram-generator
firmware-linux firmware-iwlwifi firmware-realtek firmware-atheros
firmware-mediatek firmware-brcm80211 firmware-intel-graphics
firmware-intel-sound firmware-sof-signed intel-microcode
libgl1-mesa-dri mesa-va-drivers i965-va-driver vainfo
network-manager wpasupplicant wireless-regdb bluez
pipewire-audio pipewire-pulse wireplumber pulseaudio-utils alsa-utils rtkit pavucontrol
gnome-keyring power-profiles-daemon
lightdm lightdm-gtk-greeter
lxqt-core openbox pcmanfm-qt qterminal lxqt-config lxqt-panel
git curl openssh-client ca-certificates xz-utils
kitty fastfetch btop wlsunset cliphist wl-clipboard
grim brightnessctl playerctl xwayland
xdg-utils xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk
qt6ct
udisks2 gvfs gvfs-backends gvfs-fuse ffmpegthumbnailer libarchive-tools
libmpv2 tesseract-ocr tesseract-ocr-eng zbar-tools
libxkbcommon0 libpam0g fonts-noto-core fonts-noto-cjk
nano yad bash-completion procps earlyoom swayidle greetd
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

# Repository Debian predefiniti: il sistema installato deve poter fare
# "apt update" e "apt upgrade" normali, non solo gli aggiornamenti di
# sicurezza. live-build li crea gia', ma li scriviamo qui per essere certi.
cat > $INC/etc/apt/sources.list <<'EOF'
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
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

Aspetto: niri con la shell yami (https://github.com/Trendorin/yami),
leggera (circa 15 MB di memoria) e in pixel art. L'interfaccia di yami e'
in inglese: l'italiano non c'e' ancora. Tutto si cambia da Impostazioni.

SCORCIATOIE DI DEFAULT (Super = tasto Windows)
  Super + Spazio o D    Cerca e apri un programma
  Super + T             Terminale (kitty)
  Super + S             Impostazioni di yami (colori, barra, finestre...)
  Super + E             File manager (yami-files)
  Super + V             Appunti
  Super + A             Centro di controllo (audio, rete, bluetooth)
  Super + Tab           Panoramica delle finestre e delle aree
  Super + Q o Alt+F4    Chiudi la finestra
  Super + N             Riduci a icona
  Super + F             Ingrandisci;  Super + Shift + F  schermo intero
  Super + G             Finestra flottante o affiancata
  Super + Shift + Spazio  Modalita' tavolo / sequenza
  Super + B             Nascondi la barra
  Super + frecce o HJKL Sposta il fuoco; con Ctrl sposti la finestra
  Super + 1-9           Cambia area di lavoro; con Shift ci sposti la finestra
  Alt + Tab             Finestre recenti
  Super + Escape        Blocca lo schermo
  Super + Shift + E     Spegni, riavvia, sospendi
  Stamp (PrtSc)         Schermata (area, finestra o schermo)
  Super + Shift + S     Schermata (seconda scorciatoia)
  Super + Shift + /     Tutti i tasti
  Alt + Shift           Cambia lingua della tastiera

Questa guida si apre da sola a ogni accesso.

LA BARRA
  In alto: aree di lavoro, finestre aperte, orologio, rete, batteria,
  volume e bandierine di stato. Clic destro sulla barra: menu rapido.

COME SI USA
  - Impostazioni (Super + S): colori (palette), sfondo, aspetto, barra,
    finestre, schermi, tasti e lingua della tastiera.
  - Il "modalita' leggera" e' gia' attiva per questo portatile (4 GB di
    RAM): niente sfumature ne' animazioni. Si accende o spegne in
    Impostazioni, sezione aspetto.
  - Dopo 10 minuti di inattivita' yami blocca lo schermo, dopo 15 lo
    spegne. A batteria, dopo 20 minuti il PC va in sospensione.
  - Profilo energia: clicca il suo indicatore nella barra in alto.
  - Per installare: lancia "e406-installa" dal terminale (Super + T).
  - Wi-Fi: Impostazioni o il centro di controllo (Super + A), oppure
    "nmtui" dal terminale.
  - Audio: volume e uscita dal centro di controllo (Super + A) o con
    "pavucontrol"; "alsamixer" dal terminale.

PER NON RALLENTARE IL PC
  - Tieni aperte poche schede (2 o 3).
  - Chiudi il browser prima di giocare.
  - Per i video scegli al massimo 720p.

AGGIORNARE (dal terminale, dopo l'installazione)
  yami update                      aggiorna la shell e i programmi di yami
  sudo apt update && sudo apt upgrade    aggiorna il resto del sistema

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

# Avvio della sessione niri dal primo terminale solo nella live (nel sistema
# installato greetd mostra lo schermo di login e avvia niri da solo). Prima
# di entrare, e406-avvio corregge i percorsi di /etc/skel copiati nella home.
cat > $INC/etc/profile.d/zz-niri.sh <<'EOF'
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) PATH="$HOME/.local/bin:$PATH"; export PATH ;; esac
    e406-avvio
    exec niri-session
fi
EOF

# Primo avvio: yami viene installato in /etc/skel durante la build, quindi
# alcuni file (servizi D-Bus, registro degli aggiornamenti) portano scritto
# /etc/skel/.local/bin. Qui il percorso diventa quello della home vera.
cat > $INC/usr/local/bin/e406-avvio <<'EOF'
#!/bin/sh
set -eu
[ -n "${HOME:-}" ] && [ "$HOME" != "/etc/skel" ] || exit 0
for d in "$HOME/.config" "$HOME/.local"; do
    [ -d "$d" ] || continue
    grep -rlIZ --exclude-dir=src --exclude-dir=modules --exclude-dir=fonts \
        "/etc/skel" "$d" 2>/dev/null \
        | xargs -0 -r sed -i "s|/etc/skel|$HOME|g" || true
done
EOF
chmod 755 $INC/usr/local/bin/e406-avvio

# Sospensione automatica dopo 20 minuti di inattivita' (la lancia swayidle
# da config.kdl), ma solo a batteria: con l'alimentatore collegato il PC resta
# acceso. yami blocca lo schermo prima di ogni sospensione.
cat > $INC/usr/local/bin/e406-sospendi <<'EOF'
#!/bin/sh
for p in /sys/class/power_supply/*; do
    [ -r "$p/type" ] || continue
    if [ "$(cat "$p/type")" = "Mains" ] && [ "$(cat "$p/online" 2>/dev/null)" = "1" ]; then
        exit 0
    fi
done
systemctl suspend
EOF
chmod 755 $INC/usr/local/bin/e406-sospendi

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

# yami (Trendorin/yami): la shell pixel-art per niri, con file manager,
# visualizzatore, lettore video e screenshot. Versione fissata (v3.1.0, binari
# firmati della Release); niri 26.04 e xwayland-satellite vengono compilati
# qui perche' Debian 13 non li ha.
# L'installatore gira nel chroot e mette tutto in /etc/skel: ogni utente
# nuovo lo ritrova nella sua home. Schermo di login grafico (greetd +
# yami-greet) sul primo terminale; nella live la grafica parte da
# /etc/profile.d/zz-niri.sh.
cat > config/hooks/normal/0200-yami.hook.chroot <<'EOF'
#!/bin/sh
set -eu

YAMI_TAG=v3.1.0
SKEL=/etc/skel

for c in git curl ssh-keygen apt-get fc-cache; do
    command -v "$c" >/dev/null || { echo "Manca il programma $c"; exit 1; }
done

# adw-gtk3 (il tema GTK3 di yami) non e' in Debian 13: prendiamo il tema
# dalla Release del progetto e lo mettiamo in /usr/share/themes. Non serve
# registrarlo in dpkg: yami lo usa dal tema GTK e non lo reinstalla da apt.
ADW_VER=v6.5
ADW_SHA256=a81780fadfc432be0fc3d89c4ebb41aa28e4f032d42c36f9789c57dd10cfa41c
ADW_TMP=$(mktemp -d)
curl -fsSL --proto '=https' --proto-redir '=https' \
    -o "$ADW_TMP/adw.tar.xz" "https://github.com/lassekongo83/adw-gtk3/releases/download/$ADW_VER/adw-gtk3$ADW_VER.tar.xz"
printf '%s  %s\n' "$ADW_SHA256" "$ADW_TMP/adw.tar.xz" | sha256sum -c - >/dev/null
mkdir -p /usr/share/themes
tar -xJf "$ADW_TMP/adw.tar.xz" -C /usr/share/themes
rm -rf "$ADW_TMP"

export HOME=$SKEL
export YAMI_AS_ROOT=1
export PATH="$SKEL/.local/bin:/root/.cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

SRC="$SKEL/.local/share/yami/src"
rm -rf "$SRC"
mkdir -p "${SRC%/*}"
git clone --quiet --depth 1 --branch "$YAMI_TAG" https://github.com/Trendorin/yami.git "$SRC"
cd "$SRC"

# --full: tutto subito (nessuna prima configurazione al primo accesso),
# compreso il modulo login (greetd + yami-greet).
# --no-fork: niente yami-niri (un fork di niri per i giochi: qui non serve e
# allungherebbe la build).
# --no-count: nessuna richiesta anonima durante la build.
# greetd appena installato crea il link display-manager.service: l'installatore
# di yami lo scambierebbe per un altro display manager e salterebbe il modulo
# login. Lo togliamo durante l'installazione e lo rifacciamo dopo.
rm -f /etc/systemd/system/display-manager.service

bash install.sh --yes --full --no-count --no-anim \
    --lang en --palette dusk --look matte --theme dark --font sans \
    --restyle "gtk qt cursor kitty fastfetch btop firefox" \
    --no-connect --no-games --no-fork

mkdir -p /usr/share/doc/e406-yami
install -m 644 "$SRC/LICENSE" /usr/share/doc/e406-yami/LICENSE

# In chroot systemd non gira, quindi l'installatore di yami non scrive i due
# file che mettono ~/.local/bin nel PATH della sessione: li scriviamo qui,
# altrimenti niri non troverebbe yami-shell all'avvio.
mkdir -p "$SKEL/.config/environment.d" "$SKEL/.config/systemd/user/niri.service.d"
printf '%s\n' '# YAMI: la shell sta in ~/.local/bin' 'PATH=${HOME}/.local/bin:${PATH}' \
    > "$SKEL/.config/environment.d/60-yami-path.conf"
printf '%s\n' '# yami: ~/.local/bin nel PATH di niri anche se niri-session ha importato un PATH senza' \
    '[Service]' \
    "ExecStartPre=/bin/sh -c 'case \":\$PATH:\" in *\":\$HOME/.local/bin:\"*) ;; *) systemctl --user set-environment PATH=\"\$HOME/.local/bin:\$PATH\";; esac'" \
    'ExecStartPre=/usr/local/bin/e406-avvio' \
    > "$SKEL/.config/systemd/user/niri.service.d/60-yami-path.conf"

# niri-session avvia niri.service con systemctl --user: senza queste due
# unita' (che l'installatore scrive solo se systemd e' in esecuzione) la
# sessione non partirebbe. Sono quelle di niri 26.04, con il percorso di
# /usr/local/bin.
mkdir -p /etc/systemd/user
cat > /etc/systemd/user/niri.service <<'EOF_UNIT'
[Unit]
Description=A scrollable-tiling Wayland compositor
BindsTo=graphical-session.target
Before=graphical-session.target
Wants=graphical-session-pre.target
After=graphical-session-pre.target

Wants=xdg-desktop-autostart.target
Before=xdg-desktop-autostart.target

[Service]
Slice=session.slice
Type=notify
ExecStart=/usr/local/bin/niri --session
EOF_UNIT
cat > /etc/systemd/user/niri-shutdown.target <<'EOF_TARGET'
[Unit]
Description=Shutdown running niri session
DefaultDependencies=no
StopWhenUnneeded=true

Conflicts=graphical-session.target graphical-session-pre.target
After=graphical-session.target graphical-session-pre.target
EOF_TARGET

# La modalita' leggera dipende dalla macchina su cui gira l'installatore:
# qui gira il runner di GitHub, non il portatile. La forziamo per l'E406SA
# (4 GB di RAM), si spegne dalle impostazioni di yami.
"$SKEL/.local/bin/yami-shell" config set lite true

# La guida rapida si apre a ogni accesso
cat >> "$SKEL/.config/niri/config.kdl" <<'EOF_KDL'

// e406: guida rapida a ogni avvio
spawn-at-startup "e406-guida"
// e406: aggiorna il look dello schermo di login (colori, sfondo, lingua)
spawn-at-startup "yami" "login" "sync"
// e406: a batteria, dopo 20 minuti di inattivita' sospende; yami blocca lo
// schermo prima di ogni sospensione e lo blocca/spegne da solo dopo 10/15 min
spawn-at-startup "swayidle" "-w" "timeout" "1200" "e406-sospendi"
EOF_KDL
"$SKEL/.local/bin/yami-shell" niri write

# Schermo di login grafico: greetd avvia yami-greet dentro niri sul tty1.
# Nel chroot systemd non gira: l'installatore di yami lascia vt = 7 (e non
# abilita greetd), quindi sistemiamo qui config, utente del look e unita'.
[ -f /etc/greetd/config.toml ] || { echo "Manca /etc/greetd/config.toml"; exit 1; }
sed -i 's/^vt = 7$/vt = 1/' /etc/greetd/config.toml
grep -q '^vt = 1$' /etc/greetd/config.toml || { echo "greetd non usa il tty1"; exit 1; }
# Il look dello schermo di login deve essere dell'utente vero, non di root;
# state/last si riscrive da solo al primo accesso.
rm -f /var/lib/yami-greet/look/look.json /var/lib/yami-greet/look/wall.png /var/lib/yami-greet/state/last
cat > /usr/local/bin/e406-login-utente <<'EOF_LOGIN'
#!/bin/sh
# Prima di greetd: la cartella del look dello schermo di login passa al primo
# utente normale, cosi' yami-shell puo' scriverci colori e sfondo.
set -eu
[ -d /var/lib/yami-greet ] || exit 0
u=$(awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ { print $1; exit }' /etc/passwd)
[ -n "$u" ] || exit 0
g=$(id -gn "$u")
install -d -m 755 -o "$u" -g "$g" /var/lib/yami-greet/look
EOF_LOGIN
chmod 755 /usr/local/bin/e406-login-utente

# Sul tty1 di un sistema installato greetd sostituisce il login testuale;
# nella live (dove c'e' /run/live/medium) greetd resta spento e la grafica
# parte da /etc/profile.d/zz-niri.sh come prima.
mkdir -p /etc/systemd/system/greetd.service.d
cat > /etc/systemd/system/greetd.service.d/10-e406.conf <<'EOF_GREETD'
[Unit]
ConditionPathExists=!/run/live/medium

[Service]
ExecStartPre=/usr/local/bin/e406-login-utente
EOF_GREETD
# Nella live il tty1 deve restare al login automatico di live-config, che
# avvia zz-niri.sh; nel sistema installato greetd usa lo stesso tty1. Un
# Conflicts= in greetd fermerebbe getty@tty1 anche quando greetd viene
# saltato dalla condizione (systemd calcola Conflicts prima delle condizioni),
# lasciando lo schermo nero nella live. Percio' e' getty@tty1 a partire solo
# nella live.
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/10-e406.conf <<'EOF_GETTY'
[Unit]
ConditionPathExists=/run/live/medium
EOF_GETTY
systemctl disable greetd.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/graphical.target.wants/greetd.service
systemctl enable lightdm.service >/dev/null 2>&1 || true
ln -sf /usr/lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
mkdir -p /etc/systemd/system/graphical.target.wants
ln -sf /usr/lib/systemd/system/lightdm.service /etc/systemd/system/graphical.target.wants/lightdm.service

# Niente prima configurazione al primo accesso e niente residui della build
rm -f "$SKEL/.local/state/yami/first-run"
rm -rf "$SKEL/.cache" "$SKEL/.cargo" "$SKEL/.rustup"

controlla () {
    grep -qF -- "$2" "$1" || { echo "Installa yami non riuscita: manca \"$2\" in $1"; exit 1; }
}
for c in niri niri-session xwayland-satellite kitty yami-shell; do
    command -v "$c" >/dev/null || { echo "Manca il programma $c"; exit 1; }
done
[ -x "$SKEL/.local/bin/yami-shell" ] || { echo "Manca yami-shell in /etc/skel"; exit 1; }
[ -x /usr/local/bin/niri ] || { echo "Manca niri 26.04 in /usr/local/bin"; exit 1; }
niri --version | grep -q ' 26\.04' || { echo "niri non e' la 26.04: $(niri --version)"; exit 1; }
controlla "$SKEL/.config/niri/config.kdl" 'include optional=true "~/.config/yami/niri/yami.kdl"'
controlla "$SKEL/.config/niri/config.kdl" 'spawn-at-startup "e406-guida"'
controlla "$SKEL/.config/niri/config.kdl" 'e406-sospendi'
controlla "$SKEL/.config/yami/niri/yami.kdl" 'until yami-shell'
controlla "$SKEL/.config/yami/niri/binds.kdl" 'layout "it"'
[ -f /usr/share/themes/adw-gtk3/gtk-3.0/gtk.css ] || { echo "Manca il tema adw-gtk3"; exit 1; }
[ -f /usr/share/themes/adw-gtk3-dark/gtk-3.0/gtk.css ] || { echo "Manca il tema adw-gtk3-dark"; exit 1; }
controlla "$SKEL/.config/yami/shell.json" '"palette": "dusk"'
controlla "$SKEL/.config/yami/shell.json" '"lite": true'
! grep -qF 'Mod+Shift+G' "$SKEL/.config/yami/shell.json" || { echo "Trovata una scorciatoia personalizzata in shell.json"; exit 1; }
! grep -qF 'e406-guida' "$SKEL/.config/yami/shell.json" || { echo "Trovata una scorciatoia personalizzata in shell.json"; exit 1; }
controlla "$SKEL/.config/kitty/kitty.conf" 'include yami.conf'
controlla "$SKEL/.config/environment.d/60-yami-path.conf" '.local/bin'
controlla "$SKEL/.config/systemd/user/niri.service.d/60-yami-path.conf" 'e406-avvio'
controlla "$SKEL/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yami.service" "$SKEL/.local/bin/yami-files"
[ -x /usr/local/bin/yami-greet ] || { echo "Manca yami-greet (schermo di login)"; exit 1; }
[ -x /usr/local/lib/yami/greet-session ] || { echo "Manca greet-session"; exit 1; }
controlla /etc/greetd/config.toml 'greet-session'
controlla /etc/greetd/config.toml 'vt = 1'
[ -f /usr/local/bin/e406-login-utente ] || { echo "Manca e406-login-utente"; exit 1; }
[ -L /etc/systemd/system/graphical.target.wants/lightdm.service ] || { echo "lightdm non abilitato"; exit 1; }
echo "yami installato in /etc/skel: niri $(niri --version | awk '{print $2}')"
EOF
chmod +x config/hooks/normal/0200-yami.hook.chroot

cat > config/hooks/normal/0100-servizi.hook.chroot <<'EOF'
#!/bin/sh
set -e
# Tastiera italiana anche nella sessione live e nei file di yami scritti qui:
# live-config sostituisce XKBLAYOUT col parametro keyboard-layouts=it.
cat > /etc/default/keyboard <<'EOF_KB'
XKBMODEL="pc105"
XKBLAYOUT="it"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF_KB

# Con 4 GB di RAM, quando la memoria si riempie il kernel uccide un processo
# solo dopo secondi di blocco totale (e con lo swap sulla eMMC molti di più):
# earlyoom interviene prima. Fa lo stesso mestiere di systemd-oomd, quindi ne
# lasciamo attivo uno solo.
systemctl mask systemd-oomd.service
systemctl enable earlyoom.service
# I nomi sono quelli di /proc/pid/comm (troncati a 15 caratteri): il desktop
# (niri, yami) non va mai ucciso; prima di tutto si chiude il browser.
cat > /etc/default/earlyoom <<'EOF_OOM'
EARLYOOM_ARGS="-r 3600 --ignore '^(init|systemd|systemd-logind|dbus-daemon|sshd|Xorg|X|login|niri|yami-shell|yami-agents)$' --avoid '^(NetworkManager|bluetoothd|pipewire|wireplumber)$' --prefer '^(firefox-esr|firefox|Web Content|Isolated Web Co|RDD Process|Socket Process|Utility Process|kitty|yami-play|mpv|yami-files|yami-view)$'"
EOF_OOM
grep -q 'yami-shell' /etc/default/earlyoom || {
    echo "Configurazione earlyoom mancante"; exit 1
}
# Rete, Bluetooth e profili di alimentazione: yami li usa per Wi-Fi, menu di
# rete, cuffie e profilo energia. TLP non c'e': su Debian va in conflitto con
# power-profiles-daemon, che e' quello che yami comanda.
systemctl enable NetworkManager.service bluetooth.service power-profiles-daemon.service
for u in earlyoom.service NetworkManager.service bluetooth.service power-profiles-daemon.service; do
    systemctl is-enabled "$u" >/dev/null || { echo "$u non abilitato"; exit 1; }
done
if dpkg -s tlp >/dev/null 2>&1; then
    echo "tlp e' installato e va in conflitto con power-profiles-daemon"; exit 1
fi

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
# fstrim.timer fa il TRIM della eMMC una volta a settimana: senza, la eMMC
# tiene occupati blocchi cancellati e rallenta. Lo abilitiamo esplicitamente.
systemctl enable fstrim.timer
systemctl is-enabled fstrim.timer >/dev/null || {
    echo "fstrim.timer non abilitato"; exit 1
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
