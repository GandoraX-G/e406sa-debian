#!/bin/bash
# e406-tema - passa l'interfaccia dal tema chiaro della rice (crema #FFFACD)
# a uno scuro (viola #281733), e ritorno.
#
# Cambia: barra (waybar), menu e finestre (labwc), notifiche (mako),
# lanciatore (tofi) e tema di GTK per i programmi a finestra.
# Non cambia: il terminale, che usa gia' la palette scura monokai-stone, e lo
# sfondo del desktop, che resta quello della rice.
#
# Le regole scure della barra si aggiungono in fondo a style.css, fra due
# righe marcatore: cosi' il tema chiaro resta scritto una volta sola e
# "chiaro" si limita a togliere quel blocco.
set -euo pipefail

C="$HOME/.config"
BARRA="$C/waybar/style.css"
NOTIFICHE="$C/mako/config"
MENU="$C/labwc/themerc-override"
TOFI="$C/tofi/config"
TOFI_POWER="$C/tofi/config_power_bottom"
GTK="$C/gtk-3.0/settings.ini"
SFONDO="$HOME/pics/wool-linux.png"
SFONDO_SCURO="$HOME/pics/wool-scuro.png"
SFONDO_CHIARO="$HOME/pics/wool-linux-chiaro.png"
INIZIO='/* e406-tema scuro: inizio */'
FINE='/* e406-tema scuro: fine */'
SEGNO='# e406-tema'
RICARICA=1

uso () {
    cat <<'EOF'
Uso: e406-tema [scuro|chiaro|stato] [--senza-ricarica]

  scuro              barra, menu, notifiche, lanciatore e sfondo del desktop
                     con il viola scuro #281733 e il testo crema #FFFACD
  chiaro             torna ai colori della rice: sfondo crema #FFFACD e
                     testo nero
  stato              dice quale tema e' attivo
  --senza-ricarica   cambia i file e non riavvia la barra (serve agli script)

Senza opzioni passa al tema opposto a quello attivo. Il terminale non cambia:
foot usa gia' la palette scura monokai-stone.
Lo sfondo scuro e' pics/wool-scuro.png, la trama della rice con i colori
scuri; la versione chiara viene salvata in pics/wool-linux-chiaro.png la
prima volta che passi al tema scuro.
EOF
}

nota () { printf '%s\n' "$*"; }

serve () {
    [ -f "$1" ] || { nota "Manca $1: e406-tema non ha niente da cambiare" >&2; exit 1; }
}

scuro_attivo () {
    [ -f "$BARRA" ] && grep -qF -- "$INIZIO" "$BARRA"
}

# Cambia il valore di una chiave in un file "chiave: valore" (themerc) o
# "chiave = valore" (tofi), lasciando l'indentazione e il separatore di prima.
# Il quarto argomento e' il separatore da usare se la chiave manca (: o =).
metti () {
    awk -v k="$2" -v v="$3" -v sep="${4:-=}" '
        {
            riga = $0
            sub(/^[ \t]+/, "", riga)
            ind = substr($0, 1, length($0) - length(riga))
            if (index(riga, k ":") == 1) { print ind k ": " v; preso = 1; next }
            if (index(riga, k " =") == 1) { print ind k " = " v; preso = 1; next }
            if (index(riga, k "=") == 1) { print ind k "=" v; preso = 1; next }
            print
        }
        END { if (!preso) print k sep " " v }
    ' "$1" > "$1".nuovo
    mv "$1".nuovo "$1"
}

css_aggiungi () {
    scuro_attivo && return 0
    [ -n "$(tail -c 1 "$BARRA")" ] && printf '\n' >> "$BARRA"
    cat >> "$BARRA" <<'EOF'
/* e406-tema scuro: inizio */
window#waybar {
    color: #FFFACD;
}

#taskbar button {
    background-color: #281733;
    color: #FFFACD;
    border: 1px solid #FFFACD;
}

#taskbar button:hover {
    background-color: #FFCD1C;
    color: #000000;
}

#taskbar button.active {
    background-color: #22AA99;
    color: #000000;
}

.modules-right {
    background-color: #281733;
    border: 1px solid #FFFACD;
}

#network.disconnected, #network.disabled {
    background-color: #FFCD1C;
    color: #000000;
}

tooltip {
    border: 1px solid #FFFACD;
}
/* e406-tema scuro: fine */
EOF
}

css_togli () {
    grep -qF -- "$INIZIO" "$BARRA" || return 0
    awk -v inizio="$INIZIO" -v fine="$FINE" '
        $0 == inizio { dentro = 1; next }
        $0 == fine { dentro = 0; next }
        !dentro
    ' "$BARRA" > "$BARRA".nuovo
    mv "$BARRA".nuovo "$BARRA"
}

# GTK: il file e' nostro solo se porta il segno sulla prima riga, cosi' non
# sovrascriviamo una configurazione scritta dall'utente.
# Sfondo del desktop: autostart lancia "swaybg -i ~/pics/wool-linux.png",
# quindi si scambia il file, non la riga di autostart. Il file chiaro viene
# salvato una volta sola: se lo sfondo e' gia' quello scuro non lo tocco.
sfondo_scuro () {
    [ -f "$SFONDO" ] && [ -f "$SFONDO_SCURO" ] || return 0
    cmp -s "$SFONDO" "$SFONDO_SCURO" && return 0
    [ -f "$SFONDO_CHIARO" ] || cp -a "$SFONDO" "$SFONDO_CHIARO"
    cp -a "$SFONDO_SCURO" "$SFONDO"
}

sfondo_chiaro () {
    [ -f "$SFONDO_CHIARO" ] || return 0
    cp -a "$SFONDO_CHIARO" "$SFONDO"
}

gtk_scuro () {
    if [ -f "$GTK" ] && ! head -1 "$GTK" | grep -qF -- "$SEGNO"; then
        nota "  $GTK non e' di e406-tema: lo lascio com'e'"
        return 0
    fi
    mkdir -p "$(dirname "$GTK")"
    printf '%s\n[Settings]\ngtk-application-prefer-dark-theme=1\n' "$SEGNO" > "$GTK"
}

gtk_chiaro () {
    [ -f "$GTK" ] || return 0
    head -1 "$GTK" | grep -qF -- "$SEGNO" || return 0
    rm -f "$GTK"
    rmdir "$(dirname "$GTK")" 2>/dev/null || true
}

scuro () {
    serve "$BARRA"
    serve "$NOTIFICHE"
    serve "$MENU"

    css_aggiungi

    # Notifiche: sfondo viola, testo e bordo crema. L'urgenza alta ha un
    # fondo suo (#FF0000) e resta rossa.
    sed -i -e 's|^background-color=#FFFACD$|background-color=#281733|' \
        -e 's|^text-color=#000000$|text-color=#FFFACD|' \
        -e 's|^border-color=#000000$|border-color=#FFFACD|' "$NOTIFICHE"

    # Menu del desktop, menu delle finestre e selettore di finestre
    metti "$MENU" window.inactive.title.bg.color '#281733' :
    metti "$MENU" window.inactive.label.text.color '#FFFACD' :
    metti "$MENU" window.inactive.button.unpressed.image.color '#FFFACD' :
    metti "$MENU" menu.items.bg.color '#281733' :
    metti "$MENU" menu.items.text.color '#FFFACD' :
    metti "$MENU" menu.items.active.bg.color '#FFCD1C' :
    metti "$MENU" menu.items.active.text.color '#000000' :
    metti "$MENU" osd.bg.color '#281733' :
    metti "$MENU" osd.label.text.color '#FFFACD' :
    metti "$MENU" osd.border.color '#FFFACD' :

    # Lanciatore (Super + Spazio) e menu di spegnimento
    if [ -f "$TOFI" ]; then
        metti "$TOFI" background-color '#281733'
        metti "$TOFI" border-color '#FFFACD'
        metti "$TOFI" text-color '#FFFACD'
        metti "$TOFI" selection-background '#FFCD1C'
        metti "$TOFI" selection-color '#000000'
    fi
    if [ -f "$TOFI_POWER" ]; then
        metti "$TOFI_POWER" background-color '#281733'
        metti "$TOFI_POWER" border-color '#FFFACD'
        metti "$TOFI_POWER" text-color '#FFFACD'
        metti "$TOFI_POWER" selection-background '#FFCD1C'
        metti "$TOFI_POWER" selection-color '#000000'
    fi

    sfondo_scuro
    gtk_scuro
}

chiaro () {
    serve "$BARRA"
    serve "$NOTIFICHE"
    serve "$MENU"

    css_togli

    sed -i -e 's|^background-color=#281733$|background-color=#FFFACD|' \
        -e 's|^text-color=#FFFACD$|text-color=#000000|' \
        -e 's|^border-color=#FFFACD$|border-color=#000000|' "$NOTIFICHE"

    metti "$MENU" window.inactive.title.bg.color '#fffacd' :
    metti "$MENU" window.inactive.label.text.color '#333333' :
    metti "$MENU" window.inactive.button.unpressed.image.color '#333333' :
    metti "$MENU" menu.items.bg.color '#22AA99' :
    metti "$MENU" menu.items.text.color '#000000' :
    metti "$MENU" menu.items.active.bg.color '#FFFACD' :
    metti "$MENU" menu.items.active.text.color '#000000' :
    metti "$MENU" osd.bg.color '#FFFACD' :
    metti "$MENU" osd.label.text.color '#000000' :
    metti "$MENU" osd.border.color '#000000' :

    if [ -f "$TOFI" ]; then
        metti "$TOFI" background-color '#22AA99'
        metti "$TOFI" border-color '#000000'
        metti "$TOFI" text-color '#000000'
        metti "$TOFI" selection-background '#FFFACD'
        metti "$TOFI" selection-color '#000000'
    fi
    if [ -f "$TOFI_POWER" ]; then
        metti "$TOFI_POWER" background-color '#FFCD1C'
        metti "$TOFI_POWER" border-color '#000000'
        metti "$TOFI_POWER" text-color '#000000'
        metti "$TOFI_POWER" selection-background '#281733'
        metti "$TOFI_POWER" selection-color '#FFFACD'
    fi

    sfondo_chiaro
    gtk_chiaro
}

ricarica () {
    [ "$RICARICA" -eq 1 ] || return 0
    if pgrep -x waybar >/dev/null 2>&1; then
        pkill -x waybar || true
        sleep 1
        setsid waybar >/dev/null 2>&1 < /dev/null &
        nota "  barra riavviata"
    fi
    if pgrep -x swaybg >/dev/null 2>&1; then
        pkill -x swaybg || true
        sleep 1
        if [ -f "$SFONDO" ]; then
            setsid swaybg -i "$SFONDO" -m fill >/dev/null 2>&1 < /dev/null &
            nota "  sfondo riavviato"
        fi
    fi
    command -v makoctl >/dev/null 2>&1 && makoctl reload >/dev/null 2>&1 || true
    if pgrep -x labwc >/dev/null 2>&1; then
        labwc --reconfigure >/dev/null 2>&1 || true
    fi
}

stato () {
    if scuro_attivo; then
        nota "Tema scuro."
    else
        nota "Tema chiaro (colori della rice)."
    fi
}

while [ $# -gt 0 ]; do
    case $1 in
        scuro|chiaro|stato) AZIONE=$1 ;;
        --senza-ricarica) RICARICA=0 ;;
        -h|--aiuto|--help) uso; exit 0 ;;
        *) nota "Opzione sconosciuta: $1" >&2; uso >&2; exit 2 ;;
    esac
    shift
done

if [ -z "${AZIONE:-}" ]; then
    if scuro_attivo; then AZIONE=chiaro; else AZIONE=scuro; fi
fi

case $AZIONE in
    scuro)
        scuro
        ricarica
        nota "Tema scuro: barra, menu, notifiche, lanciatore e sfondo."
        if [ ! -f "$SFONDO_SCURO" ]; then
            nota "Manca pics/wool-scuro.png: lo sfondo resta quello chiaro."
        fi
        nota "I programmi GTK gia' aperti cambiano colore al prossimo avvio:"
        nota "chiudili e riaprili, oppure esci dalla sessione e rientra."
        ;;
    chiaro)
        chiaro
        ricarica
        nota "Tema chiaro: i colori della rice sono di nuovo attivi."
        ;;
    stato)
        stato
        ;;
esac
