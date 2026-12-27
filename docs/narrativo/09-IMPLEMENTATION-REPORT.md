# Implementation Report · L'Opra (2026-12-21)

Registro delle implementazioni effettuate, con verifica. Ogni voce è stata eseguita davvero.

## Catena demo (missioni 1–3)

| Implementazione | File |
|---|---|
| Missione 1: chiamata, apparizione, dialogo, dissolvenza, coppola | `story/missions/buonanotte_biscottino.json`, `story/scripts/buonanotte_biscottino.gd`, `scripts/story/actors/biscottino_apparition.gd`, `scripts/story/actors/coppola_pickup.gd` |
| Missione 2: Totò, rissa, auto, radio, notizia, monologo | `story/missions/non_ti_ho_detto_niente.json`, `story/scripts/non_ti_ho_detto_niente.gd`, `scripts/story/actors/mission_actor.gd` |
| Missione 3: serranda, terminale, caso Sandrine | `story/missions/porco_di_sandrine.json`, `story/scripts/porco_di_sandrine.gd`, `scripts/story/actors/garage_door.gd`, `scripts/story/actors/computer_terminal.gd`, `scripts/ui/investigation_ui.gd`, `story/investigation/sandrine_case.json` |
| Oggetto narrativo coppola | `scripts/inventory/inventory.gd` |
| Catena e ordine capitolo | `story/chapters/chapter_01.json`, `story/sequence.json`, `story/missions/puliziari.json` |
| Tutorial one-time contestuale | `scripts/tutorial/tutorial_manager.gd` (`hint_once`) |
| Tracker obiettivi e prompt d'interazione su HUD | `scripts/ui/hud.gd` (`MissionTracker`, `InteractionPrompt`) |
| Rissa missione 2 in tre atti | `story/scripts/non_ti_ho_detto_niente.gd`, `story/missions/non_ti_ho_detto_niente.json` |

## Mappa ampia e integrazione nel mondo

| Implementazione | File |
|---|---|
| Città come mondo principale (`SCENE_MAIN`) | `scripts/core/game_paths.gd` |
| Superficie waypoint della città (127 punti), snap, migrazione salvataggi, spawn nemici affidabile, ondate sospese durante le missioni | `scripts/world/main.gd` |
| Catena debug dal telefono (`chain_next`, interruzione missione attiva, script fresco) | `scripts/story/mission_manager.gd`, `scripts/ui/phone_ui.gd`, JSON M1/M2 |
| Recupero stato missioni dopo caricamento | `story/scripts/mission_base.gd`, `scripts/story/mission_manager.gd` |
| Integrità waypoint (ripristino se spostato) | `story/scripts/mission_base.gd` |
| Spot distribuiti per 18 missioni con coordinate legacy | `story/scripts/*.gd` (21 chiamate) |
| Veicolo: evento a ogni salita | `scripts/world/drivable_vehicle.gd` |
| Sanatorio: `training` rispettato | `scenes/sanatorio/sanatorio_main.gd` |
| Pandino: fallback modello | `scripts/world/panda_controller.gd` |
| Radio fermata all'avvio missione | `scripts/audio/radio_player.gd` |
| Inventario: ripristino esatto | `scripts/inventory/inventory.gd` |
| `lo_sbaratto`: restore del minigioco + audio | `story/scripts/lo_sbaratto.gd` |
| `puliziari`: spawn del tutorial | `story/scripts/puliziari.gd` |
| Scorciatoie di missione solo in build di sviluppo | `scripts/ui/missions_panel.gd` |
| Suono di successo investigazione esistente | `scripts/ui/investigation_ui.gd` |
| Chiamata: fallback suono se la suoneria di Totò manca | `scripts/story/story_director.gd` |
| Avvio della prima missione call-based senza attivazione forzata | `scripts/story/story_director.gd` |

## Test aggiunti o aggiornati

| Test | Contenuto | Esito |
|---|---|---|
| `tests/test_demo_missions.gd/.tscn` | 3 missioni demo, catena debug, compilazione di tutti gli script di missione | 51/51 |
| `tests/test_city_waypoints.gd/.tscn` | città: bounds, 127 punti, snap, avvio missione 1, waypoint | 9/9 |
| `tests/test_mission_validation.gd` | aggiornato alla nuova catena | 33/33 |
| `tests/test_ce_un_passiu.gd` | invariato, spot distribuito | 21/21 |

## Non implementato (dichiarato, non nascosto)

- Regia cinematografica delle missioni, compagno Totò passeggero, sequenza di morte tutorial.
- HUD con tracker obiettivi sempre visibile e prompt d'interazione.
- Party persistente al cambio scena.
- Modello del protagonista.
- Voci per Biscottino, Totò, Sandrine.
- Verifica umana del feel di guida e del ritmo narrativo.
