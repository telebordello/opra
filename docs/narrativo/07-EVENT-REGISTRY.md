# Event Registry · L'Opra

Contratto di ogni evento che muove la storia. Un evento è un fatto verificabile emesso da un sistema e consumato da obiettivi, prerequisiti o script. Stato aggiornato al 2026-12-21.

## Eventi globali

| ID | Produttore | Consumatori | Semantica | Ripetizione | Save/load |
|---|---|---|---|---|---|
| `kill` | `player.gd::on_enemy_killed` da `enemy.gd` (solo nemici con `training=false`) | 14 obiettivi kill | +1 per morte accreditata al giocatore | illimitata, progresso clampato al target | contatore in `events` del salvataggio |
| `drink` | `player.gd` (consumo bevanda) | `puliziari.drink_once` | +1 per bevuta | illimitata | salvato |
| `vehicle_entered` | `drivable_vehicle.gd::enter_vehicle` | `non_ti_ho_detto_niente.take_ride`, `brucia_bagascia_brucia.escape_pandino`, `firria_pi_fuja.escape_pandino`, `santaera.follow_santaera` | +1 a OGNI salita (non più una volta per veicolo) | ripetibile | salvato |
| `sell_scrap` | `scrap_merchant.gd` | nessuno | +N per vendita | ripetibile | salvato |

## Eventi di missione

| ID | Produttore | Consumatore | Note di contratto |
|---|---|---|---|
| `waypoint_reached:<id>` | `mission_base.gd::_on_waypoint` (verifica che il punto raggiunto sia quello atteso) e `story_director.gd` | obiettivo waypoint in 19 missioni | idempotente per waypoint pendente; se la mappa completa sposta il punto, viene ripristinato e non emesso |
| `biscottino_faded` | `buonanotte_biscottino.gd` dopo la dissolvenza | `buonanotte_biscottino.talk_biscottino` | una volta per run (`_stage`) |
| `coppola_taken` | `coppola_pickup.gd::interact` | `buonanotte_biscottino.take_coppola` | una volta per pickup; aggiunge l'oggetto in inventario |
| `garage_opened` | `garage_door.gd::interact` | `porco_di_sandrine.open_garage` | una volta per serranda |
| `computer_used` | `computer_terminal.gd::interact` | `porco_di_sandrine.use_computer` | una volta per terminale |
| `sandrine_identified` | `computer_terminal.gd::_on_solved` | `porco_di_sandrine.find_sandrine` | una volta per caso risolto; imposta il flag `sandrine_profiles_found` |
| `radio_news_heard` | `non_ti_ho_detto_niente.gd` a fine notiziario | `hear_news` | una volta per stage; attende la fine reale della voce |
| `lo_sbaratto_complete` | `lo_sbaratto.gd::_on_minigame_finished` | `lo_sbaratto.target_score` | una volta per partita |
| `mission_completed:<id>` | `mission_manager.gd::complete_mission` | nessuno (documentale) | una volta per missione; 23 id registrati |
| `sandrine_notification` (suono) | `panda_controller.gd` | sequenza Pandino | non è un evento di storia |

## Regole di contratto

1. **Un evento non implica avanzamento**: l'obiettivo avanza solo se la missione è attiva e l'evento corrisponde.
2. **Idempotenza**: gli obiettivi a target 1 non devono dipendere da un secondo evento; chi emette deve poter ripetere senza effetti collaterali (clamp nel manager).
3. **Persistenza**: i contatori stanno in `events` del salvataggio; lo stato degli script in `script_states`. Al load, una missione attiva senza stato viene ripresa dall'inizio della sequenza.
4. **Errori**: evento senza produttore = obiettivo irraggiungibile (validato da `validate_catalog_report`); produttore senza consumatore = documentato ma innocuo.
5. **Niente avanzamenti fittizi**: un obiettivo non può considerarsi completo perché è passato del tempo. La notizia radio attende la fine reale della voce.
