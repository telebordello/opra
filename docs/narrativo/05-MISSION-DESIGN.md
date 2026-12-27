# Mission Design Documents · L'Opra

Scheda completa per le missioni della demo; tabella di stato per le altre.

---

## M1 · Buonanotte, Biscottino (`buonanotte_biscottino`)

- **Premessa**: Peppe riceve una chiamata da un numero sconosciuto; la voce lo manda in un posto legato alla sua infanzia.
- **Fasi**
  1. `call` (JSON): il telefono offre "NUMERO SCONOSCIUTO TI STA CHIAMANDO". Alla risposta la missione si attiva.
  2. Lo script sceglie un punto calpestabile stabile e imposta il waypoint (il director non lo sovrascrive più).
  3. All'arrivo: appare Biscottino (figura bianca con coppola, luce propria, scala sul giocatore).
  4. Dialogo bloccante di 4 battute: memoria, avvertimento su Totò, dono della coppola.
  5. Dissolvenza shader + caduta della coppola; `biscottino_faded`.
  6. Pickup interattivo: `coppola_taken` + oggetto in inventario.
  7. Completamento con reward flag `biscottino_met`.
- **Cosa vede/sente il giocatore**: faro ambra a terra, apparizione luminosa, coppola che cade, notifica di raccolta.
- **Fallimenti/recupero**: se il giocatore si allontana durante il dialogo, il box resta aperto ma il player è fermo dentro la scena: il dialogo è bloccante e non si perde. Se carica a metà missione, `_on_restored` riprende dal waypoint o ricrea la coppola.
- **Eventi**: `waypoint_reached:buonanotte_biscottino`, `biscottino_faded`, `coppola_taken`.
- **Stato**: IMPLEMENTATO E VERIFICATO (test 51/51, percorso completo).

## M2 · Non ti ho detto niente (`non_ti_ho_detto_niente`)

- **Premessa**: Totò chiama: appuntamento da Lupo. La conversazione è interrotta da una rissa di Maonzesi; poi Totò presta la macchina e la radio dà la notizia della turista belga.
- **Fasi**
  1. `call` di Totò → attivazione → waypoint a "Lupo".
  2. Arrivo: Totò appare (attore low-poly scalato), 3 scambi di dialogo.
  3. Rissa in tre atti: agguato (2 Maonzesi) → cambio di fronte (altri 2) → epilogo.
     Il cambio di fronte è guidato dal conteggio kill dell'obiettivo JSON, non da timer.
     Obiettivo `kill x4`.
  4. Dialoghi post-rissa e consegna dell'auto; waypoint al veicolo.
  5. `vehicle_entered` → sequenza radio: musica → interruzione → notiziario `notiziario_sandrine.wav`.
  6. La chiusura aspetta la fine reale della voce; monologo; `radio_news_heard`.
  7. Peppe parcheggia e scende dall'auto (`car_parked`); solo allora la missione si chiude e parte la successiva.
- **Fallimenti/recupero**: veicolo già usato in passato → l'evento ora è emesso a ogni salita; se l'auto è già presa il waypoint riparte dalla radio; se il giocatore esce durante la radio, la sequenza continua e l'uscita viene riconosciuta alla fine.
- **Eventi**: `waypoint_reached:non_ti_ho_detto_niente`, `kill`, `vehicle_entered`, `radio_news_heard`, `car_parked`.
- **Stato**: IMPLEMENTATO E VERIFICATO (test). Resa cinematografica (Totò passeggero) non implementata.

## M3 · Porco Di, Sandrine (`porco_di_sandrine`)

- **Premessa**: dopo la notizia radio, Peppe vuole capire chi è Sandrine. Va al garage e usa il computer.
- **Fasi**
  1. Waypoint al garage.
  2. Serranda interattiva → `garage_opened`.
  3. Computer → `computer_used`, si apre l'interfaccia investigativa.
  4. Il giocatore confronta 5 indizi con 10 profili, marca i candidati e verifica.
  5. Corretto → `sandrine_identified` + flag; errato → feedback e nuovo tentativo.
- **Fallimenti/recupero**: nessun softlock: la UI si chiude con ESC, il terminale resta riutilizzabile, il caso si riapre. Dopo un load la serranda e il terminale vengono ricreati.
- **Eventi**: `waypoint_reached:porco_di_sandrine`, `garage_opened`, `computer_used`, `sandrine_identified`.
- **Stato**: IMPLEMENTATO E VERIFICATO. Da migliorare: entry point duplicato col Pandino; nessuna conseguenza nel resto della campagna.

---

## Le altre 20 missioni

| Missione | Meccanica dichiarata | Stato reale | Prossimo intervento |
|---|---|---|---|
| puliziari | tutorial Totò, kill 5 + birra | CAPTION-ONLY, ora spawna 5 nemici | dialogo inline mai avviato; morte tutorial |
| brucia_bagascia_brucia | rogo e fuga col veicolo | SKELETON a tappe | eventi waypoint senza consumatore |
| le_ragazze_vogliono_solo_divertirsi | costruisci il bar | SKELETON completabile | obiettivo ridotto a waypoint |
| camora_no_ghiuva | gara d'appalto | SKELETON, stall risk | obiettivo `kill` senza spawner |
| buongiorno_zio | riporta in vita lo zio | SKELETON completabile | nessuna scena di risveglio |
| lisola_che_non_ce | isola di Santaera | SKELETON | kill come "parlare" |
| sottosopra | soglia di marmo | SKELETON | collegamento con Aldo assente |
| paterno_incident | incidente diplomatico | SKELETON | testimoni = kill |
| macari_di_forratu_cca | Pink Floyd al Comune | SKELETON | consiglio = kill |
| sono_pazzo_di_te | commissariato | SKELETON | territorio = kill |
| habemus_papam | annuncio | SKELETON completabile | solo waypoint |
| lo_sbaratto | flipper | IMPLEMENTATO | restore minigioco corretto; audio dal blocco giusto |
| barbaglio | cugino + rivali | SKELETON | spot distribuito |
| allarme_bomba_processo | tribunale + guardie | SKELETON | - |
| firria_pi_fuja | capanno + veicolo | SKELETON | veicolo ora sempre emettibile |
| abbrivarura_du_puzziddu | pista puzziddu | SKELETON | - |
| la_mosca | crew della Mosca | SKELETON | - |
| vassallo | liberare Vassallo | SKELETON | - |
| santaera | seguire Santaera | SKELETON | ordine con la missione principale |
| ce_un_passiu | imboscata a ondate | IMPLEMENTATO | flag ondate non serializzati |

**Regola applicata**: "SKELETON" = il JSON dichiara obiettivi ma lo script si limita a caption, waypoint e spawn generico. Non è dichiarato "verificato".
