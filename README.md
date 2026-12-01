# BOES Audio Bar

Ho creato BOES Audio Bar per il mio MacBook Pro con M1 Pro e il monitor **LG UltraWide 34WP75CP-B**. Dopo vari passaggi tra cuffie Bluetooth e monitor, l’audio dell’LG poteva andare a scatti o sparire. Volevo tenere i tasti del volume e poter cambiare cuffie, casse e microfono dalla barra dei menu.

## Uso

- Apri l’icona **!B** nella barra dei menu per scegliere l’ingresso e l’uscita. Trascina i cursori per regolare il volume di uscita e il livello del microfono sui dispositivi compatibili.
- Con l’LG selezionato, usa subito il cursore o i tasti del Mac. L’app prova a leggere il volume dal monitor. Se il collegamento restituisce una risposta vuota, come nelle prove via Revodok, i tasti ripartono dall’ultimo valore memorizzato o dal 30% al primo uso. Il monitor riceve una modifica solo quando usi un controllo del volume.
- I tasti del Mac controllano l’uscita attiva. Quando controlli l’LG con la tastiera, un indicatore mostra il livello inviato o lo stato del muto. Al primo uso macOS può chiedere un’autorizzazione per i tasti. macOS gestisce i passaggi automatici alle cuffie Bluetooth.
- Apri **Permessi** per vedere lo stato di Accessibilità e raggiungere le relative impostazioni di macOS. Una nuova build locale con firma ad hoc può richiedere di autorizzare nuovamente l’app.
- Attiva **Avvia al login** per ritrovare l’app nella barra dei menu quando accedi al Mac.
- Fai clic destro sull’icona del Dock e scegli **Nascondi dal Dock** per tenere l’app nella barra dei menu. Da **!B** puoi scegliere **Mostra nel Dock** o terminare l’app con **Esci**.

## Configurazione di riferimento

MacBook Pro 14″ con Apple M1 Pro, LG 34WP75CP-B e collegamento HDMI tramite UGREEN Revodok Pro 2102. L’audio passa direttamente dal dispositivo scelto in macOS. L’app usa Swift, AppKit e Core Audio per mostrare e selezionare i dispositivi. Per regolare gli altoparlanti dell’LG invia comandi DDC/CI tramite funzioni private di IOKit su Apple silicon. Il muto porta il volume a zero e una seconda pressione ripristina il livello memorizzato.

Su questa configurazione ho verificato i tasti del Mac guardando cambiare il livello nel menu dell’LG. Una clip locale ha continuato a riprodursi durante tre passaggi di andata e ritorno tra le casse del Mac e l’LG. Ho provato anche il cambio di microfono e l’opzione di avvio al login dal menu.

## Compilazione

Servono macOS 13 o successivo e Swift 6.1 o successivo per compilare. Esegui `./Scripts/build-app.sh` e copia in Applicazioni la `BOES Audio Bar.app` indicata nell’ultima riga. Di solito si trova in `.build`. Se i sorgenti sono su iCloud Drive, il pacchetto firmato viene salvato nella cache locale e `.build` contiene un collegamento all’app.

Esegui i test con `swift test --disable-xctest`. Le prove automatiche simulano anche il ritorno dalle cuffie all’LG mentre un comando volume è ancora in corso.

Lo script usa una firma ad hoc per le prove locali. Per firmare le build successive con la stessa identità del Portachiavi, imposta `BOES_CODE_SIGN_IDENTITY` con il nome del certificato.

Con Xcode 26 o successivo, la compilazione usa l’icona a livelli `Artwork/AppIcon.icon`. Per verificare la build Liquid Glass usa `BOES_REQUIRE_GLASS_ICON=1 ./Scripts/build-app.sh`. Con i soli Command Line Tools, la compilazione normale usa le varianti raster chiara e scura incluse. [Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)

Il trasporto DDC per Apple silicon è adattato da [m1ddc](https://github.com/waydabber/m1ddc) e conserva la [licenza MIT](Sources/LGDDC/LICENSE).
