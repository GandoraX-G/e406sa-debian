#!/bin/bash
# e406-aggiorna - porta un'installazione dell'E406SA alla versione contenuta in
# una ISO nuova, senza reinstallare. Copia i file dell'interfaccia (barra,
# menu, notifiche, launcher, script) e quelli di sistema che il progetto
# modifica, con un backup di tutto quello che sovrascrive.
#
# Non tocca: rc.xml e autostart di labwc (contengono le tue scorciatoie),
# foot, i documenti e i file personali.
set -euo pipefail

ISO=""
SORGENTE=""
PROVA=0
SUDO=0
COPIE=0
BACKUP=0
MNT=""
TMP=""
BAK=""

uso () {
    cat <<'EOF'
Uso: e406-aggiorna [opzioni] [ISO]

  ISO                  ISO della Release. Se manca, lo script cerca un solo
                       *.iso nella cartella corrente, in ~/Scaricati e in
                       ~/Downloads.
  -n, --prova          mostra cosa cambierebbe e non scrive niente
  --sorgente CARTELLA  usa un albero gia' estratto invece della ISO
  -h, --aiuto          questo testo

Copia in ~/.config: waybar, mako, menu di labwc, themerc-override, tofi e
gli script del progetto, piu' lo sfondo scuro in ~/pics. Copia in /etc: sysctl, zram, journald, policy di
Firefox e configurazione di apt. Poi riavvia la barra e ricarica labwc.
Ogni file sostituito finisce in ~/e406-backup-DATA/.
Se il tema scuro (e406-tema) era attivo, resta attivo.
EOF
}

nota () {
    printf '%s\n' "$*"
}

# sudo serve solo per i file di sistema
fai () {
    if [ "$SUDO" -eq 1 ]; then
        sudo "$@"
    else
        "$@"
    fi
}

pulisci () {
    if [ -n "$MNT" ]; then
        sudo umount "$MNT" 2>/dev/null || true
        rmdir "$MNT" 2>/dev/null || true
    fi
    if [ -n "$TMP" ]; then
        rm -rf "$TMP"
    fi
}

while [ $# -gt 0 ]; do
    case $1 in
        -n|--prova) PROVA=1 ;;
        -h|--aiuto|--help) uso; exit 0 ;;
        --sorgente)
            SORGENTE=${2:-}
            [ -n "$SORGENTE" ] || { nota "Manca la cartella dopo --sorgente" >&2; exit 2; }
            shift
            ;;
        -*) nota "Opzione sconosciuta: $1" >&2; uso >&2; exit 2 ;;
        *)
            [ -z "$ISO" ] || { nota "Una ISO alla volta" >&2; exit 2; }
            ISO=$1
            ;;
    esac
    shift
done

if [ -n "$SORGENTE" ] && [ -n "$ISO" ]; then
    nota "Scegli la ISO o --sorgente, non tutti e due" >&2
    exit 2
fi

if [ "$(id -u)" -eq 0 ]; then
    nota "Non serve root: lo script chiede sudo solo per /etc." >&2
    exit 1
fi

if [ -n "$SORGENTE" ]; then
    [ -d "$SORGENTE" ] || { nota "Cartella non trovata: $SORGENTE" >&2; exit 2; }
    RADICE=$SORGENTE
    nota "Sorgente: $RADICE"
else
    if [ -z "$ISO" ]; then
        trovate=()
        for d in "$PWD" "$HOME/Scaricati" "$HOME/Downloads"; do
            for f in "$d"/*.iso; do
                [ -f "$f" ] && trovate+=("$f")
            done
        done
        if [ "${#trovate[@]}" -eq 0 ]; then
            nota "Non trovo ISO. Passa il percorso: e406-aggiorna e406.iso" >&2
            exit 2
        fi
        if [ "${#trovate[@]}" -gt 1 ]; then
            nota "Piu' di una ISO trovata, indica quale:" >&2
            printf '  %s\n' "${trovate[@]}" >&2
            exit 2
        fi
        ISO=${trovate[0]}
    fi
    [ -f "$ISO" ] || { nota "ISO non trovata: $ISO" >&2; exit 2; }
    command -v unsquashfs >/dev/null 2>&1 \
        || { nota "Manca unsquashfs: sudo apt install squashfs-tools" >&2; exit 1; }

    trap pulisci EXIT HUP INT TERM
    MNT=$(mktemp -d)
    TMP=$(mktemp -d)
    nota "ISO: $ISO"
    sudo mount -o loop,ro "$ISO" "$MNT" \
        || { nota "Non riesco a montare la ISO" >&2; exit 1; }
    SQ="$MNT/live/filesystem.squashfs"
    [ -f "$SQ" ] || { nota "Nella ISO manca live/filesystem.squashfs" >&2; exit 1; }

    # Solo le cartelle da cui copiamo qualcosa
    ESTRAI=(etc/skel/.config etc/sysctl.d etc/systemd etc/firefox-esr
            etc/apt/apt.conf.d usr/local)
    nota "Estraggo i file che servono..."
    unsquashfs -q -f -d "$TMP" "$SQ" "${ESTRAI[@]}" >/dev/null \
        || { nota "Estrazione fallita: la ISO non ha i percorsi attesi" >&2; exit 1; }
    RADICE=$TMP
fi

[ -d "$RADICE/etc/skel/.config" ] \
    || { nota "Il sorgente non contiene etc/skel/.config" >&2; exit 1; }

BAK="$HOME/e406-backup-$(date +%Y%m%d-%H%M%S)"

# Copia $1 su $2. Il file vecchio, se c'e', va in $3.
aggiorna () {
    if [ ! -f "$1" ]; then
        nota "  assente   $2"
        return 0
    fi
    if [ -f "$2" ] && cmp -s "$1" "$2"; then
        nota "  uguale    $2"
        return 0
    fi
    if [ "$PROVA" -eq 1 ]; then
        nota "  cambiare  $2"
        return 0
    fi
    if [ -f "$2" ]; then
        fai mkdir -p "$(dirname "$3")"
        fai cp -a "$2" "$3"
        BACKUP=1
    fi
    fai mkdir -p "$(dirname "$2")"
    fai cp -a "$1" "$2"
    nota "  copiato   $2"
    COPIE=$((COPIE + 1))
}

# Lo script copia i file dell'interfaccia chiari: se il tema scuro era
# attivo va rimesso, altrimenti un aggiornamento lo spegnerebbe.
SCURO=0
if [ -f "$HOME/.config/waybar/style.css" ] \
    && grep -qF 'e406-tema scuro: inizio' "$HOME/.config/waybar/style.css"; then
    SCURO=1
fi

nota ""
nota "Interfaccia (~/.config):"
for f in \
    .config/waybar/config \
    .config/waybar/style.css \
    .config/mako/config \
    .config/labwc/menu.xml \
    .config/labwc/themerc-override \
    .config/tofi/config \
    .config/tofi/config_power \
    .config/tofi/config_power_bottom \
    .config/scripts/tofi-power.sh \
    .config/scripts/gammastep.sh
do
    aggiorna "$RADICE/etc/skel/$f" "$HOME/$f" "$BAK/$f"
done

# Sfondo scuro del tema; e406-tema lo mette al posto di quello chiaro
aggiorna "$RADICE/etc/skel/pics/wool-scuro.png" "$HOME/pics/wool-scuro.png" "$BAK/pics/wool-scuro.png"

# Questi hanno lo stesso percorso nella ISO e sul sistema: /piu' il nome
SISTEMA=(
    usr/local/share/e406-guida.txt
    usr/local/bin/e406-guida
    usr/local/bin/e406-tema
    etc/sysctl.d/99-emmc.conf
    etc/sysctl.d/99-zram.conf
    etc/systemd/zram-generator.conf
    etc/systemd/journald.conf.d/size.conf
    etc/firefox-esr/policies/policies.json
    etc/apt/apt.conf.d/99e406
    etc/apt/apt.conf.d/50unattended-upgrades
)
nota ""
nota "Sistema (/etc, /usr/local):"
SUDO=1
for f in "${SISTEMA[@]}"; do
    aggiorna "$RADICE/$f" "/$f" "$BAK/sistema/$f"
done
SUDO=0

nota ""
if [ "$PROVA" -eq 1 ]; then
    nota "Prova finita: nessun file scritto."
    exit 0
fi

if [ "$COPIE" -eq 0 ]; then
    nota "Niente da aggiornare: i file sono gia' quelli della ISO."
    exit 0
fi

if [ "$SCURO" -eq 1 ] && command -v e406-tema >/dev/null 2>&1; then
    e406-tema scuro --senza-ricarica >/dev/null \
        || nota "  tema scuro non riapplicato: lancia e406-tema scuro"
fi

if [ "$BACKUP" -eq 1 ]; then
    sudo chown -R "$(id -u):$(id -g)" "$BAK" 2>/dev/null || true
fi
sudo sysctl --system >/dev/null 2>&1 || nota "  sysctl --system ha dato errore"
if command -v earlyoom >/dev/null 2>&1; then
    sudo systemctl enable --now earlyoom.service >/dev/null 2>&1 \
        || nota "  earlyoom non avviato (controlla systemctl status earlyoom)"
fi

# I file sono cambiati sotto i processi vecchi: riavvia la barra
if pgrep -x waybar >/dev/null 2>&1; then
    pkill -x waybar || true
    sleep 1
    setsid waybar >/dev/null 2>&1 < /dev/null &
    nota "  barra riavviata"
fi
if pgrep -x labwc >/dev/null 2>&1; then
    labwc --reconfigure >/dev/null 2>&1 || true
    nota "  labwc ricaricato"
fi

nota ""
nota "Aggiornati $COPIE file."
if [ "$BACKUP" -eq 1 ]; then
    nota "Backup in $BAK"
    nota "Per vedere le differenze: diff -ru \"$BAK\" \"$HOME/.config\""
else
    nota "Nessun file vecchio da salvare: era tutto nuovo."
fi
