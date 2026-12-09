#!/bin/sh
# Verifica statica della ISO appena compilata: monta la ISO e legge
# live/filesystem.squashfs con unsquashfs (senza montarlo né estrarlo) per
# controllare che contenga davvero le configurazioni che build-iso.sh dice di
# aver applicato. Serve a scoprire in CI quello che la console seriale non
# mostra: un file rimasto fuori dall'immagine, una rice incompleta, un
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

# 1. La rice è finita in /etc/skel, quindi nel profilo dell'utente installato
for f in \
    etc/skel/.config/labwc/rc.xml \
    etc/skel/.config/labwc/menu.xml \
    etc/skel/.config/labwc/autostart \
    etc/skel/.config/labwc/environment \
    etc/skel/.config/foot/foot.ini \
    etc/skel/.config/foot/monokai-stone \
    etc/skel/.config/waybar/config \
    etc/skel/.config/waybar/style.css \
    etc/skel/.config/mpv/mpv.conf \
    etc/skel/.config/scripts/tofi-power.sh \
    etc/skel/pics/wool-linux.png \
    etc/skel/pics/wool-scuro.png \
    etc/skel/.themes/WhiteSur-Light \
    etc/skel/.icons/Haiku \
    etc/skel/.fonts/ohsnap \
    usr/local/bin/e406-tema \
    usr/share/doc/e406-rice/LICENSE
do
    esiste "$f"
done

contiene etc/skel/.config/foot/foot.ini 'font=JetBrains Mono:size=10'
contiene etc/skel/.config/foot/foot.ini 'include=~/.config/foot/monokai-stone'
contiene etc/skel/.config/foot/monokai-stone 'regular0=9a92b8'
contiene etc/skel/.config/foot/monokai-stone 'bright0=a2a0ae'
contiene etc/skel/.config/labwc/rc.xml 'command="e406-guida"'
contiene etc/skel/.config/labwc/autostart 'wool-linux.png'
contiene etc/skel/.config/labwc/menu.xml 'e406-installa'

# 1d. Interfaccia: etichette di testo al posto delle icone di font esterni
contiene etc/skel/.config/waybar/config '"format": "{title:.14}"'
contiene etc/skel/.config/waybar/config '"tooltip-format": "{name}: {title}"'
contiene etc/skel/.config/waybar/config '"sort-by-app-id": true'
contiene etc/skel/.config/waybar/config '"format": "DIARIO"'
contiene etc/skel/.config/waybar/config '"format-wifi": "WIFI"'
contiene etc/skel/.config/waybar/config '"format": "BAT {capacity}%"'
contiene etc/skel/.config/waybar/style.css 'font-family: "JetBrains Mono"'
contiene etc/skel/.config/waybar/style.css '#network.disconnected, #network.disabled { background-color: #281733; color: #FFFACD; }'
contiene etc/skel/.config/waybar/style.css '#battery.warning:not(.charging) { background-color: #FFCD1C; color: #000000; }'
contiene etc/skel/.config/waybar/style.css '#battery.critical:not(.charging) { background-color: #FF0000; color: #000000;'
contiene etc/skel/.config/mako/config 'font=JetBrains Mono 10'
contiene etc/skel/.config/labwc/menu.xml 'id="client-menu"'
contiene etc/skel/.config/labwc/menu.xml 'Spegni il computer'
contiene etc/skel/.config/tofi/config_power_bottom 'Vuoi davvero uscire?'
contiene etc/skel/.config/scripts/gammastep.sh 'CALDO'
contiene etc/skel/.config/labwc/themerc-override 'menu.items.active.text.color: #000000'
contiene etc/skel/.config/tofi/config 'selection-background = #FFFACD'
contiene etc/skel/.config/tofi/config_power_bottom 'selection-background = #281733'
contiene usr/local/share/e406-guida.txt 'LA BARRA IN BASSO'
contiene usr/local/share/e406-guida.txt 'e406-tema scuro'

# 1e. Tema scuro a richiesta: lo script deve portare le regole scure, e i
# colori chiari devono restare scritti nei file (il chiaro e' il predefinito).
contiene usr/local/bin/e406-tema 'e406-tema scuro: inizio'
contiene usr/local/bin/e406-tema 'background-color: #281733'
contiene usr/local/bin/e406-tema "menu.items.bg.color '#281733'"
contiene usr/local/bin/e406-tema 'pics/wool-scuro.png'
contiene usr/local/bin/e406-tema 'wool-linux-chiaro.png'

# Un carattere non ASCII in questi file e' un glifo di un font che non c'e'
# (o un accento scritto male): sulla barra diventa un quadratino.
solo_ascii () {
    fuori=$(unsquashfs -cat "$SQ" "$1" 2>/dev/null | LC_ALL=C tr -d '\000-\177' | wc -c | tr -d ' ')
    [ "${fuori:-0}" -eq 0 ] || errore "$1 contiene caratteri non ASCII: glifi o accenti sbagliati"
}
for f in \
    etc/skel/.config/waybar/config \
    etc/skel/.config/waybar/style.css \
    etc/skel/.config/mako/config \
    etc/skel/.config/labwc/menu.xml \
    etc/skel/.config/tofi/config \
    etc/skel/.config/tofi/config_power \
    etc/skel/.config/tofi/config_power_bottom \
    etc/skel/.config/scripts/tofi-power.sh \
    etc/skel/.config/scripts/gammastep.sh
do
    solo_ascii "$f"
done

# 2. Configurazioni di sistema e programmi che la ISO dichiara di avere
for f in \
    etc/apt/apt.conf.d/50unattended-upgrades \
    etc/apt/apt.conf.d/20auto-upgrades \
    etc/apt/apt.conf.d/99e406 \
    etc/sysctl.d/99-zram.conf \
    etc/sysctl.d/99-emmc.conf \
    etc/sysctl.d/20-quiet.conf \
    etc/systemd/zram-generator.conf \
    etc/systemd/journald.conf.d/size.conf \
    etc/firefox-esr/policies/policies.json \
    usr/local/bin/e406-guida \
    usr/local/bin/e406-installa \
    usr/local/bin/e406-aggiorna \
    usr/local/share/e406-guida.txt \
    usr/bin/labwc \
    usr/bin/foot \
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
contiene etc/sysctl.d/99-zram.conf 'vm.page-cluster=0'
contiene etc/sysctl.d/99-emmc.conf 'vm.dirty_ratio=10'
contiene etc/sysctl.d/99-emmc.conf 'vm.dirty_background_ratio=5'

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
    tlp.service \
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
non_esiste etc/skel/.config/waybar/modules
non_esiste etc/skel/.config/waybar/config_top
non_esiste etc/skel/.config/waybar/style_top.css

if [ "$errori" -ne 0 ]; then
    echo "Verifica ISO: $errori errori"
    exit 1
fi
echo "Verifica ISO: OK"
