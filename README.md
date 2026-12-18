# Debian su misura per Asus E406SA

Script che genera una ISO Debian 13 "trixie" per Asus E406SA (Celeron N3060, 4 GB di RAM, eMMC da 32 GB): niri con la shell **yami** di [Trendorin](https://github.com/Trendorin/yami) al posto della rice LabWC di Riccardo Palombo, Firefox ESR, zram.

> **Stato:** la ISO con yami e' stata compilata da GitHub Actions e supera verifica statica e avvio live in QEMU; non e' ancora stata provata sul portatile.

## Scaricare la ISO

Le ISO pubblicate sono nella pagina [Releases](https://github.com/GandoraX-G/e406sa-debian/releases). Sono pre-release non ancora provate sul portatile.

## Generare la ISO con GitHub Actions (senza PC Debian)

1. Apri la scheda **Actions** del repository e scegli **Genera ISO**.
2. Premi **Run workflow** (parte anche da solo quando cambia lo script).
3. A esecuzione riuscita, scarica **e406sa-iso** dalla sezione **Artifacts** (serve l'accesso a GitHub; resta disponibile 14 giorni).
4. Estrai lo zip. Da Windows puoi scrivere la ISO sulla chiavetta con Rufus o balenaEtcher.

La ISO viene ricompilata anche da sola il primo giorno di ogni mese: i pacchetti dentro l'immagine non invecchiano e la Release v0.1 riceve la ISO nuova.

La compilazione dura circa 15 minuti: i binari di yami sono quelli firmati della Release, ma Debian 13 non ha ancora niri 26.04 ne' xwayland-satellite, quindi l'installatore di yami li compila una volta durante la build.

## Cosa controlla la build

La compilazione si ferma, invece di pubblicare una ISO difettosa, se:

- **yami non e' stato installato bene**: l'hook di build controlla che niri 26.04, niri-session, xwayland-satellite, kitty, yami-shell e i moduli siano presenti, che il tema `adw-gtk3` sia installato, che la configurazione di niri includa `~/.config/yami/niri/yami.kdl`, che palette (`dusk`) e modalita' leggera siano nelle impostazioni, che la guida rapida parta all'avvio, che non ci siano scorciatoie personalizzate (restano quelle di default di yami), che la tastiera sia italiana in `binds.kdl`, che i servizi D-Bus dei portal puntino ai binari di yami e che lo schermo di login (`greetd` + `yami-greet`) sia configurato sul tty1 e abilitato, e che `getty@tty1` resti attivo solo nella live (dove greetd e' spento) per non lasciare lo schermo nero.
- **nell'immagine manca qualcosa**: `verify-iso.sh` apre il `filesystem.squashfs` appena creato e controlla il desktop yami in `/etc/skel` (shell, moduli, impostazioni, font, niri e xwayland-satellite in `/usr/local/bin`), le configurazioni di apt, zram, Firefox e journald, i programmi attesi, il dizionario delle password, i servizi e i timer abilitati e i sorgenti con la suite di sicurezza. Controlla anche il contrario: che i residui della vecchia rice (labwc, waybar, mako, e406-tema) e le cache della build (`.cache`, `.cargo`, `.rustup`) non siano finiti nell'immagine.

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
2. Avvia l'Asus dalla chiavetta: al primo terminale parte da solo il desktop (niri + yami). Prova live: Wi-Fi, audio, luminosità, video. `vainfo` mostra se l'accelerazione video è disponibile.
3. Fai il backup dei tuoi dati.
4. Solo se la prova è andata bene, apri il terminale (`Super + T`) e lancia **`e406-installa`**. **L'installazione può cancellare la eMMC.**
5. Al riavvio nel sistema installato compare lo schermo di login di yami sul primo terminale: entra con il tuo utente e la tua password e niri con yami parte da solo.
6. Dopo l'installazione, aggiungi `noatime` alle opzioni della partizione principale in `/etc/fstab`.

## Hardware dell'E406SA

Gli adattamenti sono pensati per il portatile reale (Celeron N3060 Braswell, 4 GB di RAM, eMMC, 1366x768):

- **Tastiera e touchpad:** tastiera italiana gia' in `/etc/default/keyboard` (`XKBLAYOUT="it"`), cosi' yami scrive subito `layout "it"` in `binds.kdl`; il touchpad ELAN usa il driver del kernel con tap e scorrimento naturale di yami.
- **Wi-Fi e Bluetooth:** scheda Qualcomm Atheros QCA9377 con `ath10k` e firmware in `firmware-atheros`; `NetworkManager` e `bluetooth` sono abilitati all'avvio.
- **Audio:** Realtek ALC256 con `snd_hda_intel` e PipeWire; c'e' anche `alsa-utils` (`alsamixer`) per alzare o togliere il muto se serve.
- **Grafica:** Intel HD Graphics 400 con Mesa e VA-API (`i965-va-driver`), usata da Firefox per i video; niente sfumature ne' animazioni con la modalita' leggera di yami.
- **Sospensione:** la live usa `mem_sleep_default=deep`; nel sistema installato `/etc/systemd/sleep.conf.d/60-e406.conf` imposta `MemorySleepMode=deep s2idle`, cioe' la sospensione profonda S3 se il kernel la supporta, altrimenti ripiega su `s2idle`. Se dopo la sospensione il PC non si riprende, metti `MemorySleepMode=s2idle` in quel file. Dopo 10 minuti yami blocca lo schermo e dopo 15 lo spegne. A batteria, dopo 20 minuti `swayidle` lancia `e406-sospendi` e sospende il PC; con l'alimentatore collegato resta acceso. yami blocca lo schermo prima di ogni sospensione.
- **Profili di energia:** `power-profiles-daemon` al posto di TLP (su Debian i due pacchetti sono in conflitto): e' quello che yami comanda dalla barra. Su questo Celeron i profili disponibili dipendono da cosa espone il kernel.
- **Tema GTK:** `adw-gtk3` non esiste nei repository di Debian 13: la build scarica il tema dalla Release v6.5 e lo mette in `/usr/share/themes`. Non e' registrato come pacchetto (l'installatore di yami lo segnala tra i non disponibili), ma yami lo usa lo stesso.

## Memoria, swap ed eMMC

Con 4 GB di RAM e una eMMC da 32 GB il sistema evita le due cose che mandano in tilt un portatile così: lo swap su disco e il blocco totale quando la memoria finisce.

- **Swap in RAM (zram):** metà della RAM fa da swap compresso con zstd, quindi quando la memoria si riempie il sistema comprime invece di scrivere sulla eMMC.
- **earlyoom:** invece di aspettare che il kernel uccida un processo dopo minuti di blocco, se la memoria libera scende troppo arriva prima e chiude il processo più ingombrante. La configurazione in `/etc/default/earlyoom` non tocca mai niri e yami e preferisce chiudere Firefox o kitty.
- **Meno scritture sulla eMMC:** journald limitato a 50 MB, `fstrim` una volta a settimana e modifiche dei file scritte prima del solito (al 10% della RAM invece del 20%).
- **Firefox ESR:** due processi di contenuto invece di otto, schede inattive scaricate quando la memoria scarseggia e sessione salvata ogni 5 minuti.
- **yami in modalità leggera:** la build accende `lite` (niente sfumature, niente animazioni), pensata per macchine con 4 GB di RAM. Si spegne dalle impostazioni di yami.

## Aggiornamenti automatici

Il sistema installato applica da solo, una volta al giorno, gli aggiornamenti di sicurezza di Debian (suite `trixie-security`) e rimuove i pacchetti, le dipendenze e i kernel vecchi, per non riempire la eMMC da 32 GB.

Non si riavvia da solo: se un aggiornamento richiede un riavvio (per esempio un kernel nuovo), il riavvio lo fai tu quando ti va. Gli aggiornamenti dei programmi non di sicurezza restano manuali:

```bash
sudo apt update && sudo apt upgrade
```

La configurazione è in `/etc/apt/apt.conf.d/50unattended-upgrades` (cosa aggiornare) e `/etc/apt/apt.conf.d/20auto-upgrades` (quando).

La shell yami e i suoi programmi si aggiornano a parte, dal terminale:

```bash
yami update
```

## Aggiornare un sistema già installato

La ISO installa da zero, non aggiorna: per portare su un sistema esistente i file dell'interfaccia e di sistema di una ISO nuova c'è `e406-aggiorna`, incluso nell'immagine in `/usr/local/bin/`.

```bash
e406-aggiorna --prova e406.iso   # mostra cosa cambierebbe
e406-aggiorna e406.iso          # copia, con backup in ~/e406-backup-DATA/
```

Su un sistema con yami installato senza `e406-aggiorna` in `/usr/local/bin`, scarica il repository e lancialo da li':

```bash
git clone https://github.com/GandoraX-G/e406sa-debian
cd e406sa-debian
bash e406-aggiorna.sh --prova ~/Scaricati/e406.iso
bash e406-aggiorna.sh ~/Scaricati/e406.iso
```

Un sistema installato con la ISO vecchia (labwc) non si porta a yami con questo script: `e406-aggiorna` si ferma e chiede di reinstallare dalla ISO nuova.

Copia i programmi di yami in `~/.local/bin`, font, file `.desktop`, portal e servizi D-Bus in `~/.local`, il tema `adw-gtk3` in `/usr/share/themes`, niri 26.04, xwayland-satellite e `niri-session` in `/usr/local/bin`, il servizio della sessione (`niri.service`, `niri-shutdown.target`), l'avvio della live da `/etc/profile.d/zz-niri.sh`, lo schermo di login (`yami-greet`, `greet-session`, configurazione di `greetd`), piu' sysctl, zram, journald, earlyoom, configurazione della sospensione (`sleep.conf.d`), policy di Firefox e configurazione di apt. Non tocca `~/.config/yami/shell.json`, `~/.config/niri/config.kdl` ne' i file personali. I pacchetti nuovi (per esempio `earlyoom` e `greetd`) restano da installare con `apt`. Se il sistema ha ancora TLP, passa a `power-profiles-daemon` (che yami usa): `sudo apt remove tlp && sudo apt install power-profiles-daemon`. Per usare il niri nuovo serve uscire dalla sessione e rientrare; per lo schermo di login serve `sudo apt install greetd && sudo systemctl enable greetd.service`, poi riavvia.

## Comandi

Scorciatoie predefinite di yami (nessuna modifica):

| Tasti | Azione |
|---|---|
| Super + Spazio o Super + D | Lanciatore |
| Super + T | Terminale (kitty) |
| Super + S | Impostazioni di yami (colori, sfondo, barra, finestre, tasti...) |
| Super + E | File manager (yami-files) |
| Super + V | Appunti |
| Super + A | Centro di controllo (audio, rete, bluetooth) |
| Super + Tab | Panoramica delle finestre e delle aree |
| Super + Q o Alt+F4 | Chiudi la finestra |
| Super + N | Riduci a icona |
| Super + F / Super + Shift + F | Ingrandisci / schermo intero |
| Super + G | Finestra flottante o affiancata |
| Super + Shift + Spazio | Modalita' tavolo / sequenza |
| Super + B | Nascondi la barra |
| Super + frecce o HJKL | Sposta il fuoco (con Ctrl sposti la finestra) |
| Super + 1-9 / Super + Shift + 1-9 | Cambia area di lavoro / ci sposta la finestra |
| Alt + Tab | Finestre recenti |
| Super + Escape | Blocca lo schermo |
| Super + Shift + E o Ctrl+Alt+Canc | Menu di spegnimento |
| Stamp (PrtSc) / Super + Shift + S | Schermata (area, finestra o schermo, con modifiche) |
| Super + Shift + / | Elenco di tutti i tasti |
| Alt + Shift | Cambia lingua della tastiera |

La guida rapida si apre a ogni accesso.

## Crediti

Desktop: [yami](https://github.com/Trendorin/yami) di Trendorin, licenza MIT (include la shell, il file manager, il visualizzatore, il lettore video e gli screenshot), sul compositor [niri](https://github.com/YaLTeR/niri). Licenza inclusa nella ISO in `/usr/share/doc/e406-yami/`.

La versione precedente usava la rice LabWC Alpine Netbook di Riccardo Palombo: con yami quei file, lo script `e406-tema` e lo sfondo scuro non vengono piu' usati e sono stati tolti dal repository. Restano gli adattamenti per Debian e E406SA: Firefox ESR, zram, earlyoom, power-profiles-daemon (al posto di TLP, in conflitto su Debian), aggiornamenti automatici di sicurezza.

## Interfaccia

yami disegna barra, lanciatore, dock, notifiche, blocco schermo e impostazioni in pixel art, con una sola palette (nella ISO: `dusk`, accento viola) per shell, sfondo, terminale kitty, Firefox, GTK e Qt. L'interfaccia di yami e' in inglese: la versione usata (3.1.0) non ha ancora l'italiano. I testi del progetto (`e406-guida`, `e406-aggiorna`) sono in italiano.

yami viene installato in `/etc/skel` durante la build, cosi' ogni utente nuovo trova shell, moduli, impostazioni e configurazioni nella propria home. Al primo accesso `e406-avvio` sostituisce nei file copiati il percorso `/etc/skel` con la home vera dell'utente (servono ai servizi D-Bus dei portal).

Nel sistema installato sul primo terminale c'e' lo schermo di login di yami (`greetd` + `yami-greet`): dopo l'accesso parte niri con yami. Nella ISO live la sessione parte da sola dal primo terminale (`/etc/profile.d/zz-niri.sh` lancia `niri-session`), senza schermo di login. La modalita' leggera e' attiva di serie; la palette, lo sfondo, la lingua della tastiera e tutto il resto si cambiano dalle impostazioni di yami (`Super + S`) o con `yami-shell config set`. Blocco schermo, spegnimento dello schermo e sospensione automatica sono descritti in [Hardware dell'E406SA](#hardware-delle406sa).
