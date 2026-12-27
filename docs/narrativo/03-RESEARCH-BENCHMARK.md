# Research & Benchmark Report · L'Opra

Ricerca su tecniche narrative e di mission design nei giochi di riferimento (GTA V, RDR2, Mafia: DE, Cyberpunk 2077, The Last of Us II, Alan Wake 2, Kingdom Come: Deliverance II) più casi affini (Obra Dinn, Outer Wilds, Hades, Lacuna, Case of the Golden Idol). Fonti: GDC, postmortem e interviste agli sviluppatori, documentazione Godot 4, analisi di design e walkthrough.

Ogni tecnica è filtrata dalla domanda: **serve a L'Opra adesso?** Sì/No/Dopo.

## Tecniche chiave

### 1. La chiamata è una scena di personaggio, non un prompt di missione
- **Gioco**: GTA V, Mafia, RDR2.
- **Problema**: un waypoint non porta tono, posta in gioco, personalità.
- **Adattamento L'Opra**: risorsa `PhoneCall` con `caller_id`, `lines`, `mission_id`, `urgency`, `defer_policy`, `callback_label`; il `StoryDirector` mostra la chiamata solo in contesti sicuri e mette la voce nella segreteria del telefono se rimandata. Ogni chiamante ha suoneria, icona e tic verbale propri.
- **Serve ora?** SÌ (P1). Il telefono esiste già: si estende.
- **Costo**: medio.

### 2. Una missione = tema, set piece, twist
- **Gioco**: Mafia DE (Blackman), Cyberpunk, TLOU2 (kishōtenketsu).
- **Problema**: la terza "guida, spara, torna" insegna che il gioco non ha altro da dire.
- **Adattamento**: campi `theme`, `tone`, `setpiece`, `twist`, `acts` nel JSON missione; `StoryDirector` sceglie musica/luci, un `SetPieceRunner` scatta sui confini d'atto.
- **Serve ora?** SÌ (P1), come schema dati leggero.

### 3. Mistero a tre livelli di indizio
- **Gioco**: Outer Wilds, Obra Dinn, Alan Wake 2.
- **Problema**: si scopre tutto presto o si perde l'unico indizio obbligatorio.
- **Adattamento**: `mystery_bible` per caso con `central_question`, `questions[]` (`surface_hint`, `mid_clue`, `hidden_answer`), `red_herrings`, `required_conclusions`; ogni riga di dialogo/documento/oggetto targata con `clue_id` e `tier`.
- **Serve ora?** SÌ per il caso Sandrine (P1).

### 4. Il computer come unico tabellone investigativo
- **Gioco**: Obra Dinn (il libro), Alan Wake 2 (Case Board), Lacuna (case sheet).
- **Problema**: la raccolta passiva di indizi non è deduzione.
- **Adattamento**: l'interfaccia investigativa esistente diventa un piccolo OS diegetico (`Home`, `Mail`, `Records`, `Photos`, `Case`, `Notes`): molti canali in ingresso, una sola uscita (la scheda caso), conferma solo a conclusioni richieste soddisfatte.
- **Serve ora?** SÌ (P1): la UI esiste, va estesa.

### 5. Ridondanza degli indizi + modalità suggerimento + bottone "conferma"
- **Gioco**: Lacuna, Obra Dinn, Golden Idol, Inkblood.
- **Problema**: un indizio mancato blocca; la validazione immediata trasforma la deduzione in tentativi.
- **Adattamento**: ogni conclusione obbligatoria ha almeno **due fonti**; `HintMode` evidenzia le fonti non esplorate, non le risposte; `CaseValidator` con esiti corretto/parziale/sbagliato, il parziale dice l'area sbagliata, lo sbagliato riapre il caso con una conseguenza narrativa.
- **Serve ora?** SÌ (finisce dentro #4).

### 6. Bucket di dialoghi con condizioni, priorità e flag consumati
- **Gioco**: Hades, RDR2.
- **Problema**: il personaggio dice tutto la prima volta, o la relazione avanza per un contatore.
- **Adattamento**: `DialogueBucket` per NPC: `{id, conditions[], priority, once, lines, sets_flags[]}`; si appoggia all'event manager già esistente. Nessuna barra di relazione: cambiano i modi di chiamarsi e chi chiama chi.
- **Serve ora?** DOPO (P2), ma il formato dei dati può nascere ora.

### 7. Segnale vs rumore: righe importanti nella quiete
- **Gioco**: Cyberpunk 2077 (Sasko, GDC 2023).
- **Problema**: si perde la riga cruciale mentre si salta un muretto, o ci si annoia davanti a ogni box.
- **Adattamento**: targare ogni riga `focus: ambient | normal | critical`; ambient in movimento (radio, auto), critical in scena ferma e ancorata a un punto di conversazione.
- **Serve ora?** SÌ (P1): è metadato + gestione input.

### 8. Scrivi la pausa: silenzio, interruzione, ripresa
- **Gioco**: Alan Wake 2, The Godkiller, Inkle.
- **Problema**: i dialoghi non pensano, non esitano, non mentono, non vengono interrotti; la comicità dipende dal timing.
- **Adattamento**: comandi nel DialogueBox (`[pause]`, `[beat]`, `[interrupt]`, `[resume_point]`), indice salvato per conversazione, "dove eravamo rimasti?" al rientro. Pausa *prima* della battuta comica.
- **Serve ora?** P1 per la pausa semplice, P2 per la ripresa.

### 9. Tensione slow-burn: meno combattimenti, più attesa
- **Gioco**: Alan Wake 2, Mafia.
- **Problema**: se ogni missione finisce a sparatorie, tensione e comicità non hanno spazio.
- **Adattamento**: campo `pressure: social | danger | clock | farce`; uno stato "calmo ma sbagliato" (telefono che squilla una volta e smette, sedia già tirata) prima del combattimento.
- **Serve ora?** SÌ come schema (P2 come contenuti).

### 10. Asimmetria informativa player/characters
- **Gioco**: Alan Wake 2, Obra Dinn.
- **Problema**: se sanno sempre la stessa cosa, il giocatore segue e basta.
- **Adattamento**: due set `player_knows` e `character_knows`; opzioni "dillo" / "fai finta di niente"; ledger di debug.
- **Serve ora?** DOPO (P2).

### 11. Pianta tre volte, paga una: payoff ledger
- **Gioco**: prassi diffusa; analisi Witcher 3.
- **Problema**: la rivelazione sembra arbitraria perché il setup è lontano, ovvio o assente.
- **Adattamento**: `payoffs.json` con `payoff_id`, `planted_in[]` (almeno 2, canali diversi), `paid_off_in[]`, `fallback_recap` per chi ha saltato. Un validatore rifiuta piante orfane.
- **Serve ora?** SÌ (basso costo, alto effetto).

### 12. A-plot / B-plot e catena di conseguenze
- **Gioco**: Witcher 3, Mafia DE, RDR2.
- **Problema**: la catena di lavoretti sembra episodica e usa-e-getta.
- **Adattamento**: campi `a_plot`/`b_plot` per missione; la B-plot vive in documenti opzionali, voci origliate e un obiettivo opzionale; influisce sui dialoghi successivi, non sul gate principale. `cast.json` + `ContinuityChecker` per morti/introduzioni.
- **Serve ora?** P2, ma il registro eventi deve già tracciare le thread.

### 13. Missione come macchina a stati "aspetta/fa'"
- **Gioco**: Starcom: Nexus (Wx3), prassi quest design.
- **Problema**: script ad hoc, salvataggi rotti a metà missione, edge case a valanga.
- **Adattamento**: `MissionRuntime` con lane `{id, nodes[]}`, `conditions[]` su eventi e `actions[]` (`wait`, `spawn`, `set_flag`, `play_dialogue`, `set_objective`, `finish`), stato salvato come indici. Lane `nudge`: se il giocatore non progredisce per 60 s, chiamata del contatto.
- **Serve ora?** PARZIALE (P0: stato esplicito e ripresa; P2: runtime generalizzato).

### 14. Matrice di robustezza + fail-forward
- **Gioco**: KCD2 (fallire cambia la quest).
- **Problema**: arrivo dal tetto, bersaglio già morto, oggetto già posseduto, morte durante un dialogo.
- **Adattamento**: matrice per missione (`arrive_by`, `target_state`, `item_state`, `companion`), fallback espliciti, `on_fail: reload | branch`, almeno una riga di risposta al fallimento, retry da checkpoint e "salta questa sezione" dopo tre fallimenti.
- **Serve ora?** SÌ (P0).

### 15. Obiettivi paralleli con gate
- **Adattamento**: grafo obiettivi nel JSON (`requires`, `requires_any`), dialogo scritto per qualsiasi ordine. Per L'Opra: il computer della missione 3 e la raccolta coppola possono essere rami paralleli su una catena.
- **Serve ora?** DOPO (P2).

### 16. Combattimento in tre atti e arena prima del numero
- **Gioco**: Uncharted 2, God of War, Level Design Book.
- **Adattamento**: dati `waves[]` con trigger (`time|killed_n|zone`), cambio di fronte, respiro, climax; niente ondate infinite; un'uscita (fuga, auto, tuffo). Riusare 3 archetipi d'arena (corridoio, piazza aperta, verticale).
- **Serve ora?** PARZIALE: la rissa di missione 2 merita il cambio di fronte (P1).

### 17. Escort/companion capace, comandabile e breve
- **Gioco**: MGSV, Ico, TLOU (Ellie), BioShock Infinite.
- **Adattamento**: il compagno non muore: può essere **complicato** (visto, spaventato, offeso, perso) e cambia la missione invece di farla fallire; comandi `aspetta/segui/nasconditi`; sotto i 5 minuti; `NavigationAgent3D` con punto di follow dietro/fianco.
- **Serve ora?** P2.

### 18. La guida è spazio di dialogo, ma il giocatore può saltarla
- **Gioco**: GTA V (radio), Mafia DE (Skip Drive).
- **Adattamento**: fase di viaggio `optional_ride` con `skip_after` / prompt; se saltata, teleport e ricapitolo via radio; la radio è un terzo personaggio che commenta i flag di storia; per gli inseguimenti niente skip.
- **Serve ora?** SÌ (P1): la corsa radio della missione 2.

### 19. Transizione cine-gioco senza taglio netto + afterglow
- **Gioco**: Rockstar, TLOU2, Mafia, Hades.
- **Adattamento**: camera che si sposta da un marker vicino all'NPC agli occhi del giocatore in 2–4 s, DialogueBox accesa, poi input restituito; al termine niente banner immediato: 60–120 s di afterglow con radio/telefono, e la missione successiva parte solo su richiesta (o dopo l'afterglow).
- **Serve ora?** SÌ (P1) per l'afterglow, P2 per la camera.

### 20. Environmental storytelling: il tableau e le briciole
- **Gioco**: Dead Space, God of War, prassi level design.
- **Adattamento**: kit di 3–5 prop + una luce per scena del crimine; ricostruzione causa→effetto lasciata al giocatore; trail di 4–6 oggetti con `trail_id` e sequenza che riorienta il waypoint.
- **Serve ora?** P2.

### 21. NPC: pool di archetipi, presenza condizionale, routine
- **Gioco**: GTA V, RDR2, KCD2, Hades.
- **Adattamento**: 3–5 archetipi per la città con `BarkPool` per distretto, cap per distanza, LOD; `Schedule` per gli NPC nominati con fallback se assenti; niente caricature etniche: la comicità sta nella scrittura.
- **Serve ora?** P2.

### 22. Conseguenze visibili e tardive
- **Gioco**: Cyberpunk (Sasko), KCD2, RDR2.
- **Adattamento**: record `{id, choice_mission, choice_flag, shows_up_in[], visible_form}`; giornale/radio per il ricapitolo; telegrafare le scelte importanti; meglio una conseguenza forte e visibile di cinque invisibili.
- **Serve ora?** P1 per la coerenza Sandrine (una conseguenza visibile), P2 per il resto.

### 23. Regia senza strumenti da cutscene: AnimationPlayer + call-method
- **Gioco**: prassi Godot 4.
- **Adattamento**: scena `Cutscene` con `AnimationPlayer` (camera, attori, fade, call `say(line_id)`, `switch_camera`, `set_flag`, `end_cutscene`), `say()` in attesa del segnale del DialogueBox; shot 3–6 s, tagli invece di movimenti elaborati; `end_cutscene()` unico punto d'uscita, identico se saltata.
- **Serve ora?** P2.

### 24. Playable storyboard e skip-safe
- **Adattamento**: blockout con capsule e Label3D, registrazione, review; test del salto a ogni secondo con dump di stato.
- **Serve ora?** P2.

## Shortlist prioritizzata per L'Opra

| # | Tecnica | Priorità | Costo |
|---|---|---|---|
| 1 | Metadati missione (tema, set piece, twist, payoff) | P1 | basso |
| 2 | Chiamata come scena (segreteria, contesti) | P1 | basso-medio |
| 3 | Stato missione esplicito + fail/recupero + matrice robustezza | P0 | medio |
| 4 | Computer investigativo unico (scheda caso, ridondanza, hint, commit) | P1 | medio |
| 5 | Payoff ledger + validatore | P1 | basso |
| 6 | Segnale/rumore nei dialoghi + pause | P1 | basso |
| 7 | Afterglow e ricapitoli radio | P1 | basso |
| 8 | Rissa in tre atti con cambio di fronte | P1 | medio |
| 9 | A/B plot, bucket dialoghi, companion engine, hub vignette | P2 | medio-alto |
| 10 | Cutscene in-engine, traversal NPC, conseguenze tardive, environmental kits | P2-P3 | medio-alto |

## Anti-pattern da evitare (dal benchmark)

- Overdesign: un OS finto con 12 app inutili è peggio di 4 app che contano.
- Waypoint a precisione assurda quando andrebbe bene qualunque punto.
- Escort fragili: se il fallimento dipende da un'AI che non controlli, il giocatore odierà il personaggio.
- Conseguenze invisibili.
- Esposizione ripetuta: se tre personaggi riassumono lo stesso evento, taglia due.
- Fallimenti non riconosciuti: ogni fail state ha almeno una riga di risposta.
- Camminate lente non saltabili.
- Case board senza vincoli (muro di complotti) o con troppi slot (modulo da compilare).
- Punto unico di fallimento in una catena di indizi: ogni conclusione obbligatoria ha almeno due vie d'ingresso.
