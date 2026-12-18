#!/bin/bash
# e406-aggiorna - porta un'installazione dell'E406SA alla versione contenuta in
# una ISO nuova, senza reinstallare. Copia i programmi di yami, i file di
# sistema che il progetto modifica e i programmi di niri, con un backup di
# tutto quello che sovrascrive.
#
# Non tocca: ~/.config/yami/shell.json, ~/.config/niri/config.kdl e i file
# personali. La shell e i moduli si aggiornano anche con "yami update".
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

Copia in ~/.local i programmi di yami (shell, servizi, file manager,
visualizzatore, lettore, screenshot), i font, i file .desktop, i portal e i
servizi D-Bus. Copia in /etc, /usr/local e /usr/share/themes: niri 26.04,
niri-session, xwayland-satellite, la configurazione dei portal, lo schermo di
login (greetd + yami-greet), il tema adw-gtk3, earlyoom, la sospensione
profonda, sysctl, zram, journald, policy di Firefox e configurazione di apt.
Poi riavvia la shell yami.
Ogni file sostituito finisce in ~/e406-backup-DATA/.
I tuoi file in ~/.config/yami e ~/.config/niri non vengono toccati.
Per niri nuovo serve uscire dalla sessione e rientrare.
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

# Le ISO precedenti usavano labwc: qui non c'e' la configurazione di yami
# nella home e lo script non la crea. Meglio fermarsi che lasciare un
# sistema a meta'.
if [ -f /etc/profile.d/zz-labwc.sh ]; then
    nota "Questo sistema usa ancora la vecchia interfaccia labwc." >&2
    nota "e406-aggiorna aggiorna solo i sistemi con yami: reinstalla dalla ISO nuova." >&2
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
    ESTRAI=(etc/skel/.config etc/skel/.local etc/sysctl.d etc/systemd etc/default
            etc/greetd etc/firefox-esr etc/apt/apt.conf.d etc/apt/sources.list etc/profile.d usr/local
            usr/share/doc/e406-yami usr/share/wayland-sessions usr/share/themes)
    nota "Estraggo i file che servono..."
    unsquashfs -q -f -d "$TMP" "$SQ" "${ESTRAI[@]}" >/dev/null \
        || { nota "Estrazione fallita: la ISO non ha i percorsi attesi" >&2; exit 1; }
    RADICE=$TMP
fi

[ -d "$RADICE/etc/skel/.local/bin" ] \
    || { nota "Il sorgente non contiene etc/skel/.local/bin (ISO senza yami?)" >&2; exit 1; }

BAK="$HOME/e406-backup-$(date +%Y%m%d-%H%M%S)"

# Copia $1 su $2. Il file vecchio, se c'e', va in $3.
aggiorna () {
    if [ ! -f "$1" ] && [ ! -L "$1" ]; then
        return 0
    fi
    if { [ -f "$2" ] || [ -L "$2" ]; } && cmp -s "$1" "$2"; then
        nota "  uguale    $2"
        return 0
    fi
    if [ "$PROVA" -eq 1 ]; then
        nota "  cambiare  $2"
        return 0
    fi
    if [ -f "$2" ] || [ -L "$2" ]; then
        fai mkdir -p "$(dirname "$3")"
        fai cp -a "$2" "$3"
        BACKUP=1
    fi
    fai mkdir -p "$(dirname "$2")"
    # Copia accanto e poi rinomina: cp diretto su un programma in esecuzione
    # (niri, yami-shell) fallirebbe con "Text file busy".
    if ! fai cp -a "$1" "$2.e406-nuovo"; then
        fai rm -f "$2.e406-nuovo"
        return 1
    fi
    fai mv -f "$2.e406-nuovo" "$2"
    nota "  copiato   $2"
    COPIE=$((COPIE + 1))
}

nota ""
nota "Desktop yami (~/.local):"
for f in \
    .local/bin/yami-shell \
    .local/bin/yami-agents \
    .local/bin/yami-files \
    .local/bin/yami-view \
    .local/bin/yami-play \
    .local/bin/yami-shot
do
    aggiorna "$RADICE/etc/skel/$f" "$HOME/$f" "$BAK/$f"
done

for f in "$RADICE"/etc/skel/.local/share/fonts/yami/*; do
    [ -f "$f" ] || continue
    n=${f##*/}
    aggiorna "$f" "$HOME/.local/share/fonts/yami/$n" "$BAK/.local/share/fonts/yami/$n"
done

for f in \
    .local/share/applications/yami-files.desktop \
    .local/share/applications/yami-view.desktop \
    .local/share/applications/yami-play.desktop \
    .local/share/xdg-desktop-portal/portals/yami.portal \
    .local/share/xdg-desktop-portal/portals/yami-agents.portal \
    .local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yami.service \
    .local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yamiagents.service \
    .local/share/dbus-1/services/org.freedesktop.FileManager1.service
do
    aggiorna "$RADICE/etc/skel/$f" "$HOME/$f" "$BAK/$f"
done

if [ "$PROVA" -eq 0 ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sfn yami-shell "$HOME/.local/bin/yami"
    # Nella ISO i servizi D-Bus puntano a /etc/skel/.local/bin: nella home
    # vera quel percorso non esiste, quindi lo si sostituisce con $HOME.
    for f in \
        .local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yami.service \
        .local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.yamiagents.service \
        .local/share/dbus-1/services/org.freedesktop.FileManager1.service
    do
        if [ -f "$HOME/$f" ] && grep -qF '/etc/skel' "$HOME/$f"; then
            sed -i "s|/etc/skel|$HOME|g" "$HOME/$f"
            nota "  corretto   $HOME/$f"
        fi
    done
fi

# Questi hanno lo stesso percorso nella ISO e sul sistema: /piu' il nome
SISTEMA=(
    usr/local/share/e406-guida.txt
    usr/local/bin/e406-guida
    usr/local/bin/e406-avvio
    usr/local/bin/e406-sospendi
    usr/local/bin/niri
    usr/local/bin/niri-session
    usr/local/bin/xwayland-satellite
    usr/local/bin/yami-greet
    usr/local/lib/yami/greet-session
    usr/local/bin/e406-login-utente
    etc/greetd/config.toml
    etc/systemd/system/greetd.service.d/10-e406.conf
    etc/systemd/system/getty@tty1.service.d/10-e406.conf
    usr/local/share/xdg-desktop-portal/niri-portals.conf
    usr/share/wayland-sessions/niri.desktop
    usr/share/doc/e406-yami/LICENSE
    etc/sysctl.d/99-emmc.conf
    etc/sysctl.d/99-zram.conf
    etc/systemd/zram-generator.conf
    etc/systemd/sleep.conf.d/60-e406.conf
    etc/systemd/user/niri.service
    etc/systemd/user/niri-shutdown.target
    etc/systemd/journald.conf.d/size.conf
    etc/sysctl.d/20-quiet.conf
    etc/default/earlyoom
    etc/default/keyboard
    etc/profile.d/zz-niri.sh
    etc/firefox-esr/policies/policies.json
    etc/apt/apt.conf.d/99e406
    etc/apt/apt.conf.d/50unattended-upgrades
    etc/apt/sources.list
)
nota ""
nota "Sistema (/etc, /usr/local):"
SUDO=1
for f in "${SISTEMA[@]}"; do
    aggiorna "$RADICE/$f" "/$f" "$BAK/sistema/$f"
done
nota ""
nota "Schermo di login (greetd + yami-greet):"
for f in usr/local/share/yami-greet/fonts/Tiny5.ttf \
    usr/local/share/yami-greet/fonts/DotGothic16-Regular.ttf \
    usr/local/share/yami-greet/fonts/OFL-tiny5.txt \
    usr/local/share/yami-greet/fonts/OFL-dotgothic16.txt
do
    aggiorna "$RADICE/$f" "/$f" "$BAK/sistema/$f"
done
nota ""
nota "Tema adw-gtk3 (/usr/share/themes):"
while IFS= read -r -d '' f; do
    rel=${f#"$RADICE"/}
    aggiorna "$f" "/$rel" "$BAK/sistema/$rel"
done < <(find "$RADICE/usr/share/themes" -type f \
    \( -path "$RADICE/usr/share/themes/adw-gtk3/*" -o -path "$RADICE/usr/share/themes/adw-gtk3-dark/*" \) \
    -print0 2>/dev/null)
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

if [ "$BACKUP" -eq 1 ]; then
    sudo chown -R "$(id -u):$(id -g)" "$BAK" 2>/dev/null || true
fi
sudo sysctl --system >/dev/null 2>&1 || nota "  sysctl --system ha dato errore"
sudo systemctl daemon-reload >/dev/null 2>&1 || true
if [ -f /usr/lib/systemd/system/power-profiles-daemon.service ]; then
    sudo systemctl enable --now power-profiles-daemon.service >/dev/null 2>&1 \
        || nota "  power-profiles-daemon non avviato"
fi
if [ -f /usr/lib/systemd/system/tlp.service ]; then
    nota "  TLP e' ancora installato: yami usa power-profiles-daemon. Per passare:"
    nota "  sudo apt remove tlp && sudo apt install power-profiles-daemon"
fi
if command -v earlyoom >/dev/null 2>&1; then
    sudo systemctl enable --now earlyoom.service >/dev/null 2>&1 \
        || nota "  earlyoom non avviato (controlla systemctl status earlyoom)"
fi
# Lo schermo di login ha bisogno del pacchetto greetd: senza, il sistema
# resta con il login testuale.
if [ -x /usr/sbin/greetd ]; then
    sudo systemctl enable greetd.service >/dev/null 2>&1 \
        || nota "  greetd non abilitato (controlla systemctl status greetd)"
    nota "  schermo di login: riavvia per vederlo"
elif [ -f /etc/systemd/system/greetd.service.d/10-e406.conf ]; then
    nota "  Serve il pacchetto greetd per lo schermo di login:"
    nota "  sudo apt install greetd && sudo systemctl enable greetd.service"
    nota "  Poi riavvia il PC."
fi

# I programmi sono cambiati sotto la sessione: la shell si riavvia da sola
if pgrep -x yami-shell >/dev/null 2>&1 && [ -x "$HOME/.local/bin/yami-shell" ]; then
    "$HOME/.local/bin/yami-shell" msg restart >/dev/null 2>&1 \
        && nota "  shell yami riavviata" \
        || nota "  shell yami non riavviata: esci e rientra"
fi
nota "  niri nuovo: esci dalla sessione e rientra per usarlo"

nota ""
nota "Aggiornati $COPIE file."
if [ "$BACKUP" -eq 1 ]; then
    nota "Backup in $BAK"
    nota "Per vedere le differenze: diff -ru \"$BAK\" \"$HOME/.local\""
else
    nota "Nessun file vecchio da salvare: era tutto nuovo."
fi
