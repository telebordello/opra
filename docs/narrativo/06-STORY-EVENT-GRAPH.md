# Story Event Graph · L'Opra

Rappresentazione delle dipendenze e della progressione narrativa. La fonte di verità è il codice (`prerequisites`, `available_at_start`, eventi); `story/sequence.json` è solo documentazione allineata.

## Grafo dei prerequisiti (capitoli)

```
[START] buonanotte_biscottino
   └─> non_ti_ho_detto_niente
         └─> porco_di_sandrine
               ├─> puliziari ──(tutorial Totò)──┐
               └─> brucia_bagascia_brucia      │
                     ├─> ce_un_passiu          │
                     └─> le_ragazze_vogliono_solo_divertirsi
                           └─> camora_no_ghiuva
                                 └─> buongiorno_zio
                                       └─> lisola_che_non_ce
                                             └─> sottosopra
                                                   └─> paterno_incident
                                                         └─> macari_di_forratu_cca
                                                               └─> sono_pazzo_di_te
                                                                     └─> habemus_papam
                                                                           └─> lo_sbaratto
[START parallelo] barbaglio, allarme_bomba_processo, firria_pi_fuja,
                  abbrivarura_du_puzziddu, la_mosca, vassallo, santaera
```

## Catena della demo (eventi reali)

```
M1 buonanotte_biscottino
  call "NUMERO SCONOSCIUTO" (JSON call)
  -> activate -> script: set_waypoint(pick_floor_spot)
  -> waypoint_reached:buonanotte_biscotto (obiettivo reach_infanzia)
  -> apparizione Biscottino -> dialogo (DialogueBox.open)
  -> dissolvenza + caduta coppola -> biscottino_faded (obiettivo talk_biscottino)
  -> CoppolaPickup -> interact -> Inventory coppola + coppola_taken (obiettivo take_coppola)
  -> completed [rewards: flag biscottino_met]
  -> refresh_unlocks -> M2 available -> director offre la chiamata di Totò

M2 non_ti_ho_detto_niente
  call "TOTÒ MATRICER"
  -> activate -> script: set_waypoint(pick_floor_spot)
  -> waypoint_reached:non_ti_ho_detto_niente (obiettivo reach_lupo)
  -> Totò appare -> 3 dialoghi
  -> spawn_attackers(4) -> kill x4 (obiettivo defeat_maonzesi)
  -> 3 dialoghi -> consegna auto -> waypoint al veicolo
  -> vehicle_entered (obiettivo take_ride)
  -> radio: musica -> interruzione -> notiziario Sandrine
  -> fine voce verificata -> monologo -> radio_news_heard (obiettivo hear_news)
  -> completed [flag toto_car_taken] -> M3 avviata dallo script

M3 porco_di_sandrine
  -> waypoint garage (script)
  -> GarageDoor -> garage_opened (obiettivo open_garage)
  -> ComputerTerminal -> computer_used (obiettivo use_computer)
  -> SandrineInvestigationUI -> profili corretti -> verifica
  -> sandrine_identified (obiettivo find_sandrine) + flag sandrine_profiles_found
  -> completed [flag sandrine_case_open]
```

## Flag trasversali

| Flag | Scritto da | Letto da | Stato |
|---|---|---|---|
| `biscottino_met` | reward M1 | nessuno | DA PAGARE |
| `toto_car_taken` | reward M2 | nessuno | DA PAGARE |
| `sandrine_case_open` | reward M3 | nessuno | DA PAGARE |
| `sandrine_profiles_found` | terminale | nessuno | DA PAGARE |
| `panda_sandrine_news_seen` | `panda_controller.gd` | monologo M2 | COLLEGATO |
| `tutorial_hint_<id>` | `tutorial_manager.gd` | `tutorial_manager.gd` | PERSISTENTE |
| flag reward delle altre 20 missioni | mission manager | nessuno | DA VALUTARE |

## Connessioni mancanti (gap narrativi)

1. M3 termina senza conseguenza nel resto della campagna: `puliziari` ignora Sandrine.
2. La coppola di Biscottino resta in inventario senza utilizzo.
3. "Domani a mezzogiorno" di Totò non ha seguito.
4. Il notiziario del Pandino e la notizia radio della scomparsa raccontano due storie diverse dello stesso caso.
5. Santaera è incontrato prima che la missione principale lo "trovi".
