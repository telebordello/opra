# Project Audit · L'Opra

Metodo: lettura integrale del progetto, grep dei produttori/consumatori di segnali ed eventi, esecuzione della suite headless. Stato: **IMPLEMENTATO E VERIFICATO** solo con prova eseguita; altrimenti uno degli altri stati.

## Topologia

`project.godot` avvia `scenes/menus/boot_terminal.tscn` → `start_menu.tscn` → `GamePaths.SCENE_MAIN` (= `scenes/main.tscn`, città). Sanatorio, stadio e mappa test sono interni raggiungibili dal telefono debug. 14 autoload registrati.

## Sistemi

| Sistema | Dove | Stato | Evidenza sintetica |
|---|---|---|---|
| Gestione missioni | `scripts/story/mission_manager.gd` | IMPLEMENTATO E VERIFICATO | 23 missioni, grafo senza cicli, test 33/33 e 51/51 |
| Progressione storia | `story_manager.gd`, capitoli, `story_director.gd` | IMPLEMENTATO E VERIFICATO | catena prerequisiti, salvataggi a slot, ripresa missioni attive |
| Eventi e trigger | `event_manager.gd`, `condition_evaluator.gd` | PARZIALMENTE IMPLEMENTATO | bus eventi solido; nessun sistema generico di trigger-volume; `events.json` non letto |
| Personaggi / NPC | `npc.gd`, `story_npc.gd`, `MissionActor`, `BiscottinoApparition` | IMPLEMENTATO MA NON VERIFICATO (visivamente) | NPC e attori esistono; protagonista senza modello; `Vice` è uno stub |
| Dialoghi | `dialogue_manager.gd`, `dialogue_box.gd` | IMPLEMENTATO E VERIFICATO | box unico; scelte cablate; i dialoghi missione non bloccano il movimento (fix in corso) |
| Telefonate | `phone_ui.gd`, `story_director.gd` | IMPLEMENTATO E VERIFICATO | chiamata in arrivo → risposta → missione; manca una suoneria continua |
| Cinematiche | `intro_sequence.gd` | PARZIALMENTE IMPLEMENTATO | solo intro prologo; nessun player di cutscene/camera per missione |
| Animazioni personaggi | `character_model.gd` | IMPLEMENTATO E VERIFICATO | test character_model verde; player senza corpo |
| Interazione | `interactable.gd` + sottoclassi | IMPLEMENTATO E VERIFICATO | il prompt non è mostrato da nessuna UI (gap UX) |
| Combattimento | `player.gd`, `enemy.gd`, `gun.gd`, BT LimboAI | IMPLEMENTATO E VERIFICATO | test arena/ce_un_passiu verdi |
| Veicoli | `drivable_vehicle.gd`, `vehicle_fleet.gd`, GEVP | IMPLEMENTATO MA NON VERIFICATO (feel umano) | evento veicolo ora a ogni salita; Pandino senza modello dedicato (fallback SUV) |
| Esplorazione | `mappa.gd`, minimappa, mappa completa | IMPLEMENTATO E VERIFICATO | test città 9/9; nessun POI/collezionabile in città |
| Salvataggio / caricamento | `save_manager.gd`, `story_manager.gd` | IMPLEMENTATO E VERIFICATO | atomico con .bak, restore non distruttivo; party non salvato nel Sanatorio |
| Oggetti raccoglibili | `inventory.gd`, `CoppolaPickup` | PARZIALMENTE IMPLEMENTATO | nessun componente collezionabile generico; fix del merge dei default |
| UI / HUD obiettivi | `hud.gd`, `mission_view.gd` | PARZIALMENTE IMPLEMENTATO | obiettivi solo nel menu pausa; waypoint su minimappa/mappa |
| Tutorial | `tutorial_manager.gd`, `tutorial_overlay.gd` | IMPLEMENTATO E VERIFICATO | walkthrough one-time + hint contestuali persistenti; test verde |
| Audio / radio | `audio_director.gd`, `radio_player.gd`, `music/` | IMPLEMENTATO E VERIFICATO | test audio/musica verdi; connessione stop-radio-corretta |
| Interni / mondi | `SceneTransition`, scene città/Sanatorio/Stadio/Test | IMPLEMENTATO E VERIFICATO | smoke city e Sanatorio senza errori di script |
| Computer / investigazione | `computer_terminal.gd`, `investigation_ui.gd`, caso JSON | IMPLEMENTATO E VERIFICATO | test missione 3 + matching profili |
| Script e scene riutilizzabili | 133 `class_name` | IMPLEMENTATO | libreria ampia; alcuni morti da potare |
| Asset | `assets/` | PARZIALMENTE IMPLEMENTATO | mancano `panda.glb`, suoneria Totò, `young_lust`, `npc.wav`, `dino-missione.wav`, `Riders_on_The_Storm.wav` |

## Problemi trasversali confermati

1. Protagonista senza modello/corpo giocabile; `Vice` non implementato.
2. Nessun tracker obiettivi on-screen e nessun prompt d'interazione.
3. Missioni scheletro: 17 su 23 hanno solo caption + waypoint (+ spawn generico).
4. Obiettivi non violenti realizzati come contatori `kill`.
5. Party perso al cambio scena; non salvato nel Sanatorio.
6. Documentazione parzialmente obsoleta (`AUDIT_CODICE.md`, `ARCHITETTURA.md` sulla minimappa e UIFeedback).

## Documentazione dei 10 deliverable

Tutti e 10 i documenti richiesti vivono in `docs/narrativo/` (indice in `00-INDICE.md`).
