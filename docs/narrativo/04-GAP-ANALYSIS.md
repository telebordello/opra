# Gap Analysis · L'Opra

Confronto tra stato verificato del progetto e benchmark (vedi `03-RESEARCH-BENCHMARK.md`). Ogni riga deriva dagli audit, non da impressioni.

## Matrice

| Area | Stato attuale | Benchmark | Differenza | Intervento |
|---|---|---|---|---|
| Introduzione missioni | Chiamata in arrivo con UI telefono; suoneria mancante; nessun contesto di chiamata | Chiamata come scena di personaggio, deferral/segreteria | Bassa profondità del momento-chiamata | P1: suoneria reale, righe di chiamata, contesto safe |
| Dialoghi | Box unico, scelte cablate; dialoghi missione non bloccano il movimento | Segnale/rumore, pause, ripresa | Nessuna regia del focus, nessuna pausa | P1: lock movimento dialoghi + metadati focus |
| Personaggi | Protagonista senza corpo; NPC nominati senza modelli condivisi; Totò procedurale | Voce prima del volto, presenza ricorrente, bucket dialoghi | Pochi personaggi hanno presenza fisica | P2: bucket dialoghi, un modello per personaggio ricorrente |
| Cinematiche | Solo intro 2D | Camera rig in-engine, transizioni cine-gioco | Nessun player di cutscene | P2: template AnimationPlayer + call-method |
| Interazioni | `Interactable` funziona; prompt mai mostrato | Prompt contestuali, interazioni naturali | Il giocatore non sa cosa può premere | P1: prompt HUD minimale |
| Combattimento | Solido, BT, 3 archetipi; rissa M2 piatta | Tre atti, cambio di fronte, arena prima del numero | Rissa senza forma | P1: cambio di fronte nella rissa |
| Investigazione | UI profili + verifica, caso Sandrine | Scheda caso, ridondanza indizi, hint mode, commit | Una sola meccanica, un solo caso | P1: estendere l'UI (indizi già trovati, hint) |
| Mission management | Robusto, testato; stato script ora ripreso dopo load | Macchina a stati esplicita, fail/recovery | Fallback generico, niente checkpoint | P0: fatto il resume; P2 runtime a lane |
| Audio/radio | Director, radio, ducking; stop-radio corretto | Radio come terzo personaggio, recap | Pochi contenuti radio narrativi | P1: recap radio dopoglow |
| Tutorial | Walkthrough one-time + hint contestuali persistenti | Insegnare nel momento del bisogno | Contenuti limitati alle meccaniche demo | P1: hint per ogni nuova meccanica |
| HUD obiettivi | Solo menu pausa | Tracker sempre visibile | Obiettivo non visibile giocando | P1: riga obiettivo su HUD |
| Salvataggi | Robusti; party non trasferito al cambio scena | Contratto uniforme dei mondi | Stati persi tra scene | P2: party persistente, contratto stadio |
| Mondo | Città ampia e integrata; 18/23 missioni con spot ora distribuiti | Mondi ricchi di POI e vite | Città senza POI/collezionabili/NPC di storia | P2: contenuti del mondo |
| Asset | Buco su Pandino, suoneria, young_lust, voci | Coerenza e completezza | Asset mancanti su battute chiave | P0/P1: fallback già fatti, poi asset veri |

## Roadmap

### P0 · Indispensabile per rendere giocabile la storia
- [x] `vehicle_entered` emesso a ogni salita (softlock delle missioni a veicolo).
- [x] Sanatorio: `training` rispettato per ARMALI.
- [x] Ripresa delle missioni attive dopo un caricamento (+ script freschi al replay).
- [x] Integrità del waypoint (la mappa completa non fa avanzare per sbaglio).
- [x] `puliziari`: spawn dei nemici del tutorial.
- [x] `lo_sbaratto`: restore del minigioco e audio dal blocco giusto.
- [x] Inventario: gli oggetti consumati non risorgono dal default.
- [x] Radio fermata all'avvio della missione (segnale corretto).
- [x] Pandino: fallback modello SUV se manca `panda.glb`.
- [x] Coordinate legacy distribuite su punti calpestabili reali.
- [ ] Verifica umana del feel e del percorso completo.

### P1 · Qualità narrativa e ludica
- [x] Lock del movimento durante i dialoghi di missione.
- [x] Prompt d'interazione e tracker obiettivi su HUD (`MissionTracker`, `InteractionPrompt` in `hud.gd`, test UI verdi).
- [x] Rissa M2 in tre atti con cambio di fronte (guidato dal conteggio kill).
- [x] Riga "qualche giorno fa" di Sandrine risolta (minimo: nessuna affermazione non sostenuta).
- [ ] Voci e suoneria mancanti: BLOCCATO DA UNA DIPENDENZA (chiave ElevenLabs assente in env e in `user://tts.cfg`); i fallback SFX sono già attivi.
- [x] Hint tutorial per le meccaniche nuove delle missioni demo (waypoint, pickup, combattimento, veicolo, radio, garage, chiamata in arrivo).

### P2 · Immersione e rifinitura
- Bucket di dialoghi con condizioni e priorità.
- Compagno di missione capace e comandabile invece di escort fragile.
- Camera cine-gioco con `AnimationPlayer` + call-method track, skip-safe.
- A/B plot e conseguenze tardive visibili.
- Party persistente tra scene; contratto di salvataggio uniforme per tutti i mondi.
- POI/collezionabili/NPC di storia nella città.

### P3 · Ampliamenti
- Runtime missioni a lane con nudge e fail-forward.
- Hub vignette, routine NPC, environmental storytelling kit.
- Più casi investigativi e database condiviso.

## Dipendenze

`HUD obiettivi` e `prompt interazione` prima di `cinematiche`; `bucket dialoghi` prima di `hub vignette`; `runtime missioni` dopo `fail/recovery`; `party persistente` prima di `missioni con companion`.
