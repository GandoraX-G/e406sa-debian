# Debian su misura per Asus E406SA

Script che genera una ISO Debian 13 "trixie" per Asus E406SA (Celeron N3060, 4 GB di RAM, eMMC da 32 GB): labwc, estetica anni '90, Firefox ESR, zram.

> **Stato: prima versione non testata.** La sintassi dello script e i file XML/JSON generati sono stati controllati. La ISO non è mai stata generata né avviata e i nomi dei pacchetti non sono stati verificati.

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
sudo apt install git live-build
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
| Super + Invio | Terminale |
| Super + D | Lanciatore (anche dal pulsante Applicazioni) |
| Super + B | Firefox |
| Super + L | Blocca lo schermo |
| Tasto destro sul desktop | Menu (Discord web, rete, audio, spegnimento) |

## Note

- Discord si usa via web.
- Minecraft non è incluso.
- L'estetica è ispirata ai PC di fine anni '90; non contiene file della rice di Riccardo Palombo.
