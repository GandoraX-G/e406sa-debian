# Debian su misura per Asus E406SA

Script che genera una ISO Debian 13 "trixie" per Asus E406SA (Celeron N3060, 4 GB di RAM, eMMC da 32 GB): la rice LabWC Alpine Netbook di Riccardo Palombo adattata a Debian, Firefox ESR, zram.

> **Stato:** la ISO si compila; l'aspetto con la rice di Palombo non è ancora stato provato sul portatile.

## Scaricare la ISO

Le ISO pubblicate sono nella pagina [Releases](https://github.com/GandoraX-G/e406sa-debian/releases). Sono pre-release non ancora provate sul portatile.

## Generare la ISO con GitHub Actions (senza PC Debian)

1. Apri la scheda **Actions** del repository e scegli **Genera ISO**.
2. Premi **Run workflow** (parte anche da solo quando cambia lo script).
3. A esecuzione riuscita, scarica **e406sa-iso** dalla sezione **Artifacts** (serve l'accesso a GitHub; resta disponibile 14 giorni).
4. Estrai lo zip. Da Windows puoi scrivere la ISO sulla chiavetta con Rufus o balenaEtcher.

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

## Comandi

| Tasti | Azione |
|---|---|
| Super + H | Guida rapida (si apre anche a ogni avvio) |
| Super + Spazio | Lanciatore |
| Super + Invio | Terminale |
| Super + Shift + Q | Chiudi la finestra |
| Super + Shift + E | Menu di spegnimento |
| Clic sul desktop | Menu |

## Crediti

Aspetto e configurazione: [rice LabWC Alpine Netbook di Riccardo Palombo](https://github.com/RiccardoPP/dotfiles) ([video](https://youtu.be/-sMsHLxLWgs)), licenza MIT, scaricata durante la compilazione a una versione fissata. La licenza è inclusa nella ISO in `/usr/share/doc/e406-rice/`.

Differenze dall'originale: Debian al posto di Alpine (comandi di spegnimento, sospensione e audio), sfondo adattato allo schermo, cursore Adwaita, niente menu VPN né modulo crypto, aggiunte guida, Discord web e installer. Inclusi anche TLP (risparmio energetico) e mpv (video, dal menu Tool).
