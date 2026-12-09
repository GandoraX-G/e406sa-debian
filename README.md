# Debian su misura per Asus E406SA

Script che genera una ISO Debian 13 "trixie" per Asus E406SA (Celeron N3060, 4 GB di RAM, eMMC da 32 GB): la rice LabWC Alpine Netbook di Riccardo Palombo adattata a Debian, Firefox ESR, zram.

> **Stato:** la ISO si compila, si installa e il sistema si avvia con la rice di Palombo sul portatile.

## Scaricare la ISO

Le ISO pubblicate sono nella pagina [Releases](https://github.com/GandoraX-G/e406sa-debian/releases). Sono pre-release non ancora provate sul portatile.

## Generare la ISO con GitHub Actions (senza PC Debian)

1. Apri la scheda **Actions** del repository e scegli **Genera ISO**.
2. Premi **Run workflow** (parte anche da solo quando cambia lo script).
3. A esecuzione riuscita, scarica **e406sa-iso** dalla sezione **Artifacts** (serve l'accesso a GitHub; resta disponibile 14 giorni).
4. Estrai lo zip. Da Windows puoi scrivere la ISO sulla chiavetta con Rufus o balenaEtcher.

La ISO viene ricompilata anche da sola il primo giorno di ogni mese: i pacchetti dentro l'immagine non invecchiano e la Release v0.1 riceve la ISO nuova.

## Cosa controlla la build

La compilazione si ferma, invece di pubblicare una ISO difettosa, se:

- **il contrasto della palette è troppo basso**: ogni colore del terminale deve avere almeno 3:1 di contrasto rispetto allo sfondo, secondo la formula WCAG 2.1. Se un colore scende sotto quella soglia il terminale diventa illeggibile, quindi la build stampa i valori incriminati e si interrompe.
- **nell'immagine manca qualcosa**: `verify-iso.sh` apre il `filesystem.squashfs` appena creato e controlla la rice in `/etc/skel`, le configurazioni di apt, zram, Firefox e journald, i programmi attesi, il dizionario delle password, i servizi e i timer abilitati e i sorgenti con la suite di sicurezza. Controlla anche il contrario: che i file pensati solo per la sessione live non siano finiti nell'immagine.

## Requisiti per generarla in locale

- Un PC con Debian 13 amd64 (meglio non l'Asus), connessione a Internet e diversi GB liberi
- Una chiavetta USB (verrà cancellata)

## Generare la ISO in locale

```bash
sudo apt install git live-build unzip xz-utils
git clone https://github.com/GandoraX-G/e406sa-debian
cd e406sa-debian
sudo ./build-iso.sh
```

La ISO si trova nella cartella `e406-build`. Per rigenerarla, prima rinomina o rimuovi quella cartella.

## Provare e installare

1. Scrivi il file `.iso` sulla chiavetta.
2. Avvia l'Asus dalla chiavetta e prova la sessione live: Wi-Fi, audio, luminosità, video. `vainfo` mostra se l'accelerazione video è disponibile.
3. Fai il backup dei tuoi dati.
4. Solo se la prova è andata bene, collega il Wi-Fi e scegli **Installa sul computer** dal menu col tasto destro. **L'installazione può cancellare la eMMC.**
5. Dopo l'installazione, aggiungi `noatime` alle opzioni della partizione principale in `/etc/fstab`.

## Memoria, swap ed eMMC

Con 4 GB di RAM e una eMMC da 32 GB il sistema evita le due cose che mandano in tilt un portatile così: lo swap su disco e il blocco totale quando la memoria finisce.

- **Swap in RAM (zram):** metà della RAM fa da swap compresso con zstd, quindi quando la memoria si riempie il sistema comprime invece di scrivere sulla eMMC.
- **earlyoom:** invece di aspettare che il kernel uccida un processo dopo minuti di blocco, se la memoria libera scende troppo arriva prima e chiude il processo più ingombrante (di solito il browser).
- **Meno scritture sulla eMMC:** journald limitato a 50 MB, `fstrim` una volta a settimana e modifiche dei file scritte prima del solito (al 10% della RAM invece del 20%).
- **Firefox ESR:** due processi di contenuto invece di otto, schede inattive scaricate quando la memoria scarseggia e sessione salvata ogni 5 minuti.

## Aggiornamenti automatici

Il sistema installato applica da solo, una volta al giorno, gli aggiornamenti di sicurezza di Debian (suite `trixie-security`) e rimuove i pacchetti, le dipendenze e i kernel vecchi, per non riempire la eMMC da 32 GB.

Non si riavvia da solo: se un aggiornamento richiede un riavvio (per esempio un kernel nuovo), il riavvio lo fai tu quando ti va. Gli aggiornamenti dei programmi non di sicurezza restano manuali:

```bash
sudo apt update && sudo apt upgrade
```

La configurazione è in `/etc/apt/apt.conf.d/50unattended-upgrades` (cosa aggiornare) e `/etc/apt/apt.conf.d/20auto-upgrades` (quando).

## Aggiornare un sistema già installato

La ISO installa da zero, non aggiorna: per portare su un sistema esistente i file dell'interfaccia e di sistema di una ISO nuova c'è `e406-aggiorna`, incluso nell'immagine in `/usr/local/bin/`.

```bash
e406-aggiorna --prova e406.iso   # mostra cosa cambierebbe
e406-aggiorna e406.iso          # copia, con backup in ~/e406-backup-DATA/
```

Su un sistema installato prima di questo script, senza `e406-aggiorna` in `/usr/local/bin`, scarica il repository e lancialo da li':

```bash
git clone https://github.com/GandoraX-G/e406sa-debian
cd e406sa-debian
bash e406-aggiorna.sh --prova ~/Scaricati/e406.iso
bash e406-aggiorna.sh ~/Scaricati/e406.iso
```

Copia barra, menu, notifiche, launcher, guida, sysctl, zram, journald, policy di Firefox e configurazione di apt; non tocca `rc.xml`, `autostart`, foot né i file personali. I pacchetti nuovi (per esempio `earlyoom`) restano da installare con `apt`.

## Comandi

| Tasti | Azione |
|---|---|
| Super + H | Guida rapida (si apre anche a ogni avvio) |
| Super + Spazio | Lanciatore |
| Super + Invio | Terminale |
| Super + Shift + Q | Chiudi la finestra |
| Super + Shift + E | Menu di spegnimento |
| Super + P | Schermata |
| Clic sul desktop | Menu dei programmi |
| Clic destro su un titolo | Menu della finestra |

## Crediti

Aspetto e configurazione: [rice LabWC Alpine Netbook di Riccardo Palombo](https://github.com/RiccardoPP/dotfiles) ([video](https://youtu.be/-sMsHLxLWgs)), licenza MIT, scaricata durante la compilazione a una versione fissata. La licenza è inclusa nella ISO in `/usr/share/doc/e406-rice/`.

Differenze dall'originale: Debian al posto di Alpine (comandi di spegnimento, sospensione e audio), sfondo adattato allo schermo, cursore Adwaita, niente menu VPN né modulo crypto, aggiunte guida, Discord web e installer. Inclusi anche TLP (risparmio energetico) e mpv (video, dal menu Programmi).

## Interfaccia

Barra, menu, notifiche e lanciatore hanno testi in italiano e nessuna icona presa da font che l'immagine non ha: al loro posto ci sono parole (`DIARIO`, `WIFI`, `BAT 87%`, `CALDO`/`NEUTRO`). Le icone Unicode private della rice originale dipendevano dal font Ohsnap e senza di esso diventavano quadratini; ogni etichetta ora usa JetBrains Mono o DejaVu Sans, che sono sempre presenti.

Il tema scuro si attiva dal terminale, e si annulla allo stesso modo:

```bash
e406-tema scuro    # barra, menu, notifiche e lanciatore viola scuro
e406-tema chiaro   # torna ai colori della rice
e406-tema stato    # dice quale tema e' attivo
```

Cambiano barra, menu del desktop e delle finestre, notifiche, lanciatore, tema GTK (`~/.config/gtk-3.0/settings.ini`) e sfondo del desktop. Non cambia il terminale, che usa gia' la palette scura `monokai-stone`.

Per lo sfondo, `e406-tema scuro` sposta `~/pics/wool-linux.png` in `~/pics/wool-linux-chiaro.png` e mette al suo posto `~/pics/wool-scuro.png`: la stessa trama della rice, con i viola scuri della barra generati dallo script `scurisci` che ha prodotto il file. La riga `swaybg` di `autostart` non cambia, quindi lo sfondo scuro resta anche dopo un nuovo accesso; `e406-tema chiaro` rimette il file originale. Le regole scure della barra stanno in fondo a `style.css`, fra `/* e406-tema scuro: inizio */` e `/* e406-tema scuro: fine */`: `e406-tema chiaro` toglie quel blocco. Se il tema scuro e' attivo, `e406-aggiorna` lo rimette dopo aver copiato i file nuovi.

La build si ferma se in uno di questi file compare un carattere non ASCII: e' il modo piu' semplice per accorgersi che un glifo e' tornato dentro. Il testo della guida e' escluso, li' gli accenti sono voluti.
