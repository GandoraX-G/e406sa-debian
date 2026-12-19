#!/bin/sh
# Verifica statica della ISO appena compilata: monta la ISO e legge
# live/filesystem.squashfs con unsquashfs (senza montarlo né estrarlo) per
# controllare che contenga davvero le configurazioni che build-iso.sh dice di
# aver applicato. Serve a scoprire in CI quello che la console seriale non
# mostra: un file rimasto fuori dall'immagine, un desktop incompleto, un
# aggiornamento automatico configurato male.
#
# Uso: sudo ./verify-iso.sh e406-build/live-image-amd64.hybrid.iso
set -eu

ISO=${1:-}
if [ -z "$ISO" ] || [ ! -f "$ISO" ]; then
    echo "Uso: $0 <file.iso>" >&2
    exit 2
fi

MNT=$(mktemp -d)
pulizia () {
    umount "$MNT" 2>/dev/null || true
    rmdir "$MNT" 2>/dev/null || true
}
trap pulizia EXIT

mount -o loop,ro "$ISO" "$MNT"
SQ="$MNT/live/filesystem.squashfs"
if [ ! -s "$SQ" ]; then
    echo "ERRORE: manca live/filesystem.squashfs nella ISO"
    exit 1
fi

LISTA=$(unsquashfs -ll "$SQ")

errori=0
errore () {
    echo "ERRORE: $*"
    errori=$((errori + 1))
}

# unsquashfs -ll elenca i percorsi con il prefisso della cartella di estrazione
# ("squashfs-root/etc/..."): lo togliamo prima di confrontare.
esiste () {
    printf '%s\n' "$LISTA" | awk -v p="$1" '
        { for (i = 1; i <= NF; i++) { f = $i; sub(/^squashfs-root\//, "", f); if (f == p) { trovato = 1; exit } } }
        END { exit !trovato }' || errore "manca $1"
}

non_esiste () {
    printf '%s\n' "$LISTA" | awk -v p="$1" '
        { for (i = 1; i <= NF; i++) { f = $i; sub(/^squashfs-root\//, "", f); if (f == p) { trovato = 1; exit } } }
        END { exit trovato }' || errore "non dovrebbe esserci $1"
}

contiene () {
    unsquashfs -cat "$SQ" "$1" 2>/dev/null | grep -qF -- "$2" \
        || errore "$1 non contiene \"$2\""
}

non_contiene () {
    unsquashfs -cat "$SQ" "$1" 2>/dev/null | grep -qF -- "$2" \
        && errore "$1 non dovrebbe contenere \"$2\"" || true
}

# Alcuni percorsi esistono in due varianti: con usrmerge /lib è un collegamento a
# usr/lib, quindi un file scritto in lib/... finisce in usr/lib/...
esiste_almeno_uno () {
    for percorso in "$@"; do
        if printf '%s\n' "$LISTA" | awk -v p="$percorso" '
            { for (i = 1; i <= NF; i++) { f = $i; sub(/^squashfs-root\//, "", f); if (f == p) { trovato = 1; exit } } }
            END { exit !trovato }'; then
            return 0
        fi
    done
    errore "manca $*"
}

contiene_in () {
    testo=$1
    shift
    for percorso in "$@"; do
        if unsquashfs -cat "$SQ" "$percorso" 2>/dev/null | grep -qF -- "$testo"; then
            return 0
        fi
    done
    errore "nessuno di $* contiene \"$testo\""
}

unita_abilitata () {
    printf '%s\n' "$LISTA" | awk -v u="$1" '
        {
            if ($0 !~ /\.wants\//) next
            for (i = 1; i <= NF; i++) {
                f = $i
                sub(/^squashfs-root\//, "", f)
                n = split(f, pezzi, "/")
                if (pezzi[n] == u) { trovato = 1; exit }
            }
        }
        END { exit !trovato }' || errore "unità $1 non abilitata"
}

collegato_a () {
    printf '%s\n' "$LISTA" | awk -v p="squashfs-root/$1" -v t="$2" '
        {
            for (i = 1; i <= NF; i++) {
                if ($i == p && $(i + 1) == "->" && index($(i + 2), t)) { trovato = 1; exit }
            }
        }
        END { exit !trovato }' || errore "$1 non punta a $2"
}

# 1. Il desktop yami e' finito in /etc/skel, quindi nel profilo dell'utente
# installato: niri, la shell e i moduli stanno nella home.
for f in \
    etc/skel/.config/niri/config.kdl \
    etc/skel/.config/yami/shell.json \
    etc/skel/.config/yami/niri/yami.kdl \
    etc/skel/.config/yami/niri/binds.kdl \
    etc/skel/.config/environment.d/60-yami-path.conf \
    etc/skel/.config/systemd/user/niri.service.d/60-yami-path.conf \
    etc/skel/.config/kitty/kitty.conf \
    etc/skel/.config/kitty/yami.conf \
    etc/skel/.local/bin/yami-shell \
    etc/skel/.local/bin/yami \
    etc/skel/.local/bin/yami-agents \
    etc/skel/.local/bin/yami-files \
    etc/skel/.local/bin/yami-view \
    etc/skel/.local/bin/yami-play \
    etc/skel/.local/bin/yami-shot \
    etc/skel/.local/share/applications/yami-files.desktop \
    etc/skel/.local/share/fonts/yami/Tiny5.ttf \
    etc/skel/.local/state/yami/wallpaper.png \
    etc/skel/.local/share/yami/src/install.sh \
    etc/skel/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yami.service \
    etc/skel/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yamiagents.service \
    etc/skel/.local/share/dbus-1/services/org.freedesktop.FileManager1.service \
    usr/local/bin/e406-avvio \
    usr/local/bin/e406-aggiorna \
    usr/local/bin/niri \
    usr/local/bin/niri-session \
    usr/local/bin/xwayland-satellite \
    usr/local/bin/yami-greet \
    usr/local/lib/yami/greet-session \
    usr/local/share/yami-greet/fonts/Tiny5.ttf \
    usr/local/bin/e406-login-utente \
    etc/greetd/config.toml \
    etc/systemd/system/display-manager.service \
    etc/systemd/system/greetd.service.d/10-e406.conf \
    etc/systemd/system/getty@tty1.service.d/10-e406.conf \
    usr/share/wayland-sessions/niri.desktop \
    usr/local/share/xdg-desktop-portal/niri-portals.conf \
    usr/share/doc/e406-yami/LICENSE \
    etc/systemd/user/niri.service \
    etc/systemd/user/niri-shutdown.target
do
    esiste "$f"
done

contiene etc/profile.d/zz-niri.sh '/run/live/medium'
contiene etc/profile.d/zz-niri.sh 'exec niri-session -l'
contiene etc/systemd/user/niri.service 'ExecStart=/usr/local/bin/niri --session'
contiene etc/profile.d/zz-niri.sh 'e406-avvio'
contiene etc/skel/.config/systemd/user/niri.service.d/60-yami-path.conf 'e406-avvio'
contiene etc/skel/.config/niri/config.kdl 'spawn-at-startup "yami" "login" "sync"'
contiene etc/greetd/config.toml 'greet-session'
contiene etc/greetd/config.toml 'vt = 1'
non_contiene etc/greetd/config.toml 'vt = 7'
contiene etc/systemd/system/greetd.service.d/10-e406.conf 'ConditionPathExists=!/run/live/medium'
contiene etc/systemd/system/greetd.service.d/10-e406.conf 'Conflicts='
non_contiene etc/systemd/system/greetd.service.d/10-e406.conf 'Conflicts=getty'
contiene etc/systemd/system/greetd.service.d/10-e406.conf 'ExecStartPre=/usr/local/bin/e406-login-utente'
non_contiene etc/systemd/system/greetd.service.d/10-e406.conf 'After=getty@tty1'
collegato_a etc/systemd/system/display-manager.service lib/systemd/system/greetd.service
contiene etc/systemd/system/getty@tty1.service.d/10-e406.conf 'ConditionPathExists=/run/live/medium'
contiene usr/local/bin/e406-login-utente '/var/lib/yami-greet/look'
contiene usr/local/bin/e406-avvio '/etc/skel'
contiene etc/skel/.config/niri/config.kdl 'include optional=true "~/.config/yami/niri/yami.kdl"'
contiene etc/skel/.config/niri/config.kdl 'spawn-at-startup "e406-guida"'
contiene etc/skel/.config/niri/config.kdl 'swayidle'
contiene etc/skel/.config/niri/config.kdl 'e406-sospendi'
contiene etc/skel/.config/yami/niri/yami.kdl 'until yami-shell'
contiene etc/skel/.config/yami/niri/binds.kdl 'layout "it"'
contiene etc/skel/.config/yami/shell.json '"palette": "dusk"'
contiene etc/skel/.config/yami/shell.json '"lite": true'
contiene etc/skel/.config/yami/shell.json '"lang": "en"'
non_contiene etc/skel/.config/yami/shell.json 'Mod+Shift+G'
non_contiene etc/skel/.config/yami/shell.json 'e406-guida'
contiene etc/skel/.config/kitty/kitty.conf 'include yami.conf'
contiene etc/skel/.config/environment.d/60-yami-path.conf '.local/bin'
contiene etc/skel/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yami.service '.local/bin/yami-files'
contiene usr/local/share/e406-guida.txt 'yami'
contiene usr/local/share/e406-guida.txt 'Super + S'
non_contiene usr/local/share/e406-guida.txt 'Super + Shift + G'
contiene usr/share/doc/e406-yami/LICENSE 'MIT License'

# 2. Configurazioni di sistema e programmi che la ISO dichiara di avere
for f in \
    etc/apt/apt.conf.d/50unattended-upgrades \
    etc/apt/apt.conf.d/20auto-upgrades \
    etc/apt/apt.conf.d/99e406 \
    etc/apt/sources.list \
    etc/sysctl.d/99-zram.conf \
    etc/sysctl.d/99-emmc.conf \
    etc/sysctl.d/20-quiet.conf \
    etc/systemd/zram-generator.conf \
    etc/systemd/sleep.conf.d/60-e406.conf \
    etc/systemd/journald.conf.d/size.conf \
    etc/default/earlyoom \
    etc/default/keyboard \
    usr/share/themes/adw-gtk3/gtk-3.0/gtk.css \
    usr/share/themes/adw-gtk3-dark/gtk-3.0/gtk.css \
    etc/firefox-esr/policies/policies.json \
    usr/local/bin/e406-guida \
    usr/local/bin/e406-installa \
    usr/local/bin/e406-aggiorna \
    usr/local/bin/e406-sospendi \
    usr/local/share/e406-guida.txt \
    usr/bin/kitty \
    usr/bin/calamares \
    usr/bin/unattended-upgrade \
    usr/bin/earlyoom \
    usr/bin/firefox-esr
do
    esiste "$f"
done

contiene etc/apt/apt.conf.d/50unattended-upgrades 'Unattended-Upgrade::Automatic-Reboot "false";'
contiene etc/apt/apt.conf.d/50unattended-upgrades 'Unattended-Upgrade::Remove-Unused-Dependencies "true";'
contiene etc/apt/apt.conf.d/50unattended-upgrades 'codename=trixie-security'
contiene etc/apt/apt.conf.d/20auto-upgrades 'APT::Periodic::Unattended-Upgrade "1";'
contiene etc/apt/apt.conf.d/20auto-upgrades 'APT::Periodic::AutocleanInterval "7";'
contiene etc/apt/sources.list 'deb http://deb.debian.org/debian/ trixie main'
contiene etc/apt/sources.list 'deb http://deb.debian.org/debian/ trixie-updates main'
contiene etc/apt/sources.list 'deb http://security.debian.org/debian-security/ trixie-security main'
contiene etc/sysctl.d/99-zram.conf 'vm.page-cluster=0'
contiene etc/sysctl.d/99-emmc.conf 'vm.dirty_ratio=10'
contiene etc/sysctl.d/99-emmc.conf 'vm.dirty_background_ratio=5'
contiene etc/default/keyboard 'XKBLAYOUT="it"'
contiene etc/default/earlyoom 'yami-shell'
contiene etc/default/earlyoom 'firefox-esr'
contiene etc/systemd/sleep.conf.d/60-e406.conf 'MemorySleepMode=deep s2idle'

# 1b. Firefox con 4 GB di RAM: due processi di contenuto, non otto
contiene etc/firefox-esr/policies/policies.json '"dom.ipc.processCount": { "Value": 2'
contiene etc/firefox-esr/policies/policies.json '"browser.tabs.unloadOnLowMemory"'
contiene etc/firefox-esr/policies/policies.json '"browser.sessionstore.interval": { "Value": 300000'

# 1c. Lo zram è inutile se il generatore di systemd non è nell'immagine
contiene etc/systemd/zram-generator.conf 'zram-size = ram / 2'
contiene etc/systemd/zram-generator.conf 'compression-algorithm = zstd'
esiste usr/lib/systemd/system-generators/zram-generator

# L'hook di avvio della live, cercato in entrambe le posizioni possibili
esiste_almeno_uno lib/live/config/2000-e406-orologio usr/lib/live/config/2000-e406-orologio
contiene_in 'Acquire::Check-Date "false";' \
    lib/live/config/2000-e406-orologio usr/lib/live/config/2000-e406-orologio

# 3. Senza la suite di sicurezza nei sorgenti apt gli aggiornamenti automatici
#    non applicherebbero niente, senza dire nulla
sorgenti=$(printf '%s\n' "$LISTA" | awk '
    {
        for (i = 1; i <= NF; i++) {
            f = $i
            sub(/^squashfs-root\//, "", f)
            if (f ~ /^etc\/apt\/sources\.list/) print f
        }
    }' | sort -u)
[ -n "$sorgenti" ] || errore "nessun file di sorgenti apt nell'immagine"
con_sicurezza=0
for f in $sorgenti; do
    if unsquashfs -cat "$SQ" "$f" 2>/dev/null | grep -q 'trixie-security'; then
        con_sicurezza=1
    fi
done
[ "$con_sicurezza" -eq 1 ] || errore "i sorgenti apt non includono trixie-security"

# 4. Il dizionario cracklib deve essere quello vero, non un file vuoto
peso=$(unsquashfs -cat "$SQ" var/cache/cracklib/cracklib_dict.pwd 2>/dev/null | wc -c | tr -d ' ')
[ "${peso:-0}" -ge 100000 ] || errore "dizionario cracklib assente o troppo piccolo ($peso byte)"

# 5. Servizi e timer che devono partire da soli
for u in \
    NetworkManager.service \
    bluetooth.service \
    power-profiles-daemon.service \
    earlyoom.service \
    fstrim.timer \
    systemd-timesyncd.service \
    apt-daily.timer \
    apt-daily-upgrade.timer
do
    unita_abilitata "$u"
done

# 6. Cose che devono restare fuori: quella di apt la crea solo la live all'avvio
non_esiste etc/apt/apt.conf.d/99-e406-orologio
non_esiste etc/skel/.config/labwc
non_esiste etc/skel/.config/waybar
non_esiste etc/skel/.config/mako
non_esiste etc/skel/.cache
non_esiste etc/skel/.cargo
non_esiste etc/skel/.rustup
non_esiste usr/local/bin/e406-tema
non_esiste usr/sbin/tlp

if [ "$errori" -ne 0 ]; then
    echo "Verifica ISO: $errori errori"
    exit 1
fi
echo "Verifica ISO: OK"
