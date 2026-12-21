# Audit codice — funzioni sommerse, codice vecchio, commenti falsi

Data: 18/12/2026. Metodo: conteggio occorrenze testuali di ogni nome funzione
in tutti i `.gd` + `.tscn` + `.tres` + `.json` + `project.godot` (chiamate,
`connect`, `call("nome")`), poi verifica manuale dei casi. Ambito:
99 file `.gd`, 22.239 linee, 1.156 definizioni `func`. I lifecycle hook
(`_ready`, `_process`, `_draw`, …) e gli override del motore
(`_process_custom_fx` di `MeltTextEffect`, `_initialize` degli script-strumento)
sono esclusi dai conteggi “mai chiamate”.

## 1. Funzioni mai chiamate (38 reali)

Zero chiamanti e zero riferimenti in scene/JSON. Divise in due gruppi:
**A** = helper morti, rimozione sicura. **B** = feature intere mai collegate,
da decidere (riattivare o buttare) — non toccarle senza ok.

### A. Rimozione sicura proposta

| File | Funzione | Nota |
|---|---|---|
| `scripts/core/color_mood.gd:30` | `pal_color` | getter palette mai usato |
| `scripts/core/color_mood.gd:36` | `pal_array` | getter palette mai usato |
| `scripts/core/color_mood.gd:55` | `bind_shader` | il rebinding shader di ColorMood non è mai stato agganciato |
| `scripts/core/color_mood.gd:140` | `bark` | colore mai usato |
| `scripts/core/color_mood.gd:144` | `foliage` | colore mai usato |
| `scripts/core/ui_palette.gd:55` | `panel_color` | helper mai usato |
| `scripts/core/ui_palette.gd:64` | `danger_soft` | helper mai usato |
| `scripts/core/world_palette_system.gd:121` | `connect_applied` | nessuno si iscrive al bus palette |
| `scripts/core/world_palette_system.gd:140` | `vapor` | mai usato (si usa `blend()`) |
| `scripts/core/world_palette_system.gd:148` | `palette_name` | mai usato |
| `scripts/debug/debug_overlay.gd:55` | `is_debug_visible` | getter mai usato |
| `scripts/story/event_manager.gd:15` | `has_event` | mai usato |
| `scripts/story/event_manager.gd:18` | `get_event_count` | mai usato |
| `scripts/story/mission_manager.gd:436` | `get_missions_for_chapter` | mai usato |
| `scripts/map/map_style.gd:83` | `map_title` | duplicata da `MapAtlas` (vedi §5) |
| `scripts/map/story_waypoint_planner.gd:31` | `world_to_map_uv` | mai usato |
| `scripts/ui/ui_style.gd:199` | `make_data` | mai usato |
| `scripts/ui/ui_style.gd:260` | `restyle_card` | mai usato |
| `scripts/ui/hud.gd:430` | `set_crosshair_active` | mai usato (il mirino si gestisce altrove) |
| `scripts/weapons/gun.gd:626` | `casing_count` | contatore mai letto |
| `scripts/weapons/gun.gd:693` | `smoke_count` | contatore mai letto |

### B. Feature sommerse (scelte da prendere)

| File | Funzione/i | Stato reale |
|---|---|---|
| `scripts/ui/anim/ui_anim.gd` (intero file) | `pop_in`, `fade_out`, `shake`, `blink`, `theme_text` | La classe `UIAnim` non è referenziata da nessuna parte: le animazioni UI “ufficiali” non sono mai state usate; ogni sistema fa tween a modo suo |
| `scripts/pinball/*` (intero sottosistema) | `PinballMinigame`, sala, tavolo, figure (`walk_to`, `is_walking` mai chiamate) | Il minigame “Pinball Wizard” non viene mai istanziato da telefono/missioni/player: codice completo ma irraggiungibile (il modello `pinball.glb` esiste) |
| `scripts/audio/tts_client.gd` | `is_configured` + tutto l'autoload `TTS` | Zero chiamate `TTS.*` in tutto il gioco: sintesi vocale mai collegata |
| `scripts/ui/phone_ui.gd:293` | `show_incoming_call`, `show_active_call`, `hide_incoming_call` | Tre funzioni per le chiamate in arrivo mai invocate: il telefono non squilla mai davvero |
| `scripts/dialogue/dialogue_manager.gd:46` | `choose` | Sistema dialoghi senza scelte: `choose()` mai chiamato |
| `scripts/ui/hud.gd:917` | `show_cinematic_text`, `hide_cinematic_text` | Testo cinematografico scritto, mai mostrato |
| `scripts/audio/radio_player.gd:103` | `play_story_track` (+ `GamePaths.resolve_story_radio_track`) | Radio di storia mai collegata |
| `scripts/characters/player.gd:808` | `refill_current_weapon` | Ricarica istantanea mai usata |
| `scripts/characters/player.gd:1538` | `add_ammo` | Pickup munizioni mai collegato |
| `scripts/autoload/game_settings.gd:87` | `set_fullscreen` | Il menu usa `window_mode`; setter morto (la variabile `fullscreen` è letta solo al boot) |
| `scripts/autoload/game_settings.gd:227` | `set_color_mood` | Nessuno slider nel menu: la variabile resta solo da config; palette mai cambiabile in partita |

### Impostazioni morte (toggle nel menu che non fanno nulla)

- `advanced_graphics` (`game_settings.gd:29`, menu `SET_ADV`): salvata/caricata
  e mostrata nel menu, ma **nessun altro codice la legge**.
- `atmospheric_fog` (`game_settings.gd:32`, menu `SET_FOG`): idem — la nebbia
  vera è comandata da `fog_height` + `volumetric_fog`, questo toggle è vuoto.

## 2. Testi HUD: inventario completo (per la Fase 1)

Occorrenze = definizione + chiamanti in tutto il progetto.

| Testo/funzione | Chiamanti | Fate proposto (solo essenziali) |
|---|---|---|
| `hud.show_subtle` (frasi sussurrate/bark) | **22 siti in 7 file** (`player` ×6, `main` ×5, `npc`/`story_npc` ×2 cad., veicolo ×3, distributore ×1) | **Rimuovere** funzione e chiamanti |
| `hud.show_dialogue` | 1 (`player.gd:1570`, battuta prima kill) | Rimuovere (o ricondurre al nuovo sistema kill) |
| `hud.show_banner` | 1 (`player.gd:1578`, “N maunzisi ammazzati”) | Tenere solo come animazione dedicata del contatore kill |
| `hud.show_mission_complete` | 1 interno (`_on_mission_completed`) | Rimuovere con il tracker |
| `hud.show_prompt`/`hide_prompt` | 6/8 | Rimuovere (solo essenziali = niente prompt) |
| `hud.add_kill_feed` | 1 (`enemy.gd:288`) | Rimuovere |
| `hud.show_damage` (numeri danno) | 2 (`gun.gd:478,523`) | Rimuovere |
| `hud.show_cinematic_text` | 0 | Già morta |
| `UIFeedback.notify` (avvisi generici ebbrezza/sfaso) | vari | Tenere solo l'avviso sfaso dedicato, animato |
| `update_kills` / `update_vitals` (soldi) / `update_ammo` / `update_weapon` / `update_clock` | attivi | **Restano** (con le nuove animazioni) |
| `update_health` | attiva ma `health_bar.visible=false` e faccia nascosta: la vita a schermo non si vede (si legge dal sangue) | Da decidere: riattivare come numero o lasciare fuori |

## 3. Commenti falsi o codice vecchio

- **`lighting_fx.gd` non esiste** ma è citato come proprietario di LUT/ordine
  layer in `day_night.gd:190`, `main.gd:543`, `retro_post.gd:25`, `psx_style.gd:40`.
- **Mani/viewmodel nei commenti** (`player.gd:62`, `:338`, `:733-734`, `:764`):
  descrivono un viewmodel mani rimosso; i pugni oggi sono solo danno del `gun.gd`.
- **`hud.gd:581`**: la barra vita “resta nel codice per faccia/danger del filtro
  retro” — ma faccia e barra sono entrambe nascoste (`hud.gd:378-380`, `:580`);
  `_update_face`/`flash_damage` scrivono su label invisibili.
- **`hud.gd:525-537` `_show_for(control, tween, duration, fade)`**: il parametro
  `fade` è ignorato (sparizione secca) mentre i chiamanti passano `0.5/0.6/0.3`
  come se la dissolvenza esistesse.
- ~~**`map_atlas.gd:20`** punta a `atlas_town.png`, file mancante~~ Risolto:
  `atlas_town.png` rigenerato dalla citta' con `export_map_atlases.gd` e
  `atlas_diner.png`/`atlas_gas_station.png` rimossi con le aree offmap.
- Commenti storici corretti ma ormai solo rumore: migrazioni legacy in
  `story_manager.gd`, "vecchia mappa" in `phone_data.gd` (ora aggiornato).

## 4. Sistema grafico: perché giorno/notte si assomigliano

- `day_night.gd:282-283`: energia sole `×0.42` e ambiente `×0.6` dimezzano i
  valori degli stop (misurato: a mezzogiorno sole 0.63 su stop 1.5, ambiente
  0.66 su 1.10) → giorno lavato, quasi notte.
- **Colori**: `DayNight`, palette `.tres` via `WorldPaletteSystem` e
  `ColorMood` sono ora allineati alla stessa palette Noir Jazz (le vecchie
  costanti nere `#0a0a07/#14120a` sono state sostituite).
- **Doppia nebbia**: `main.gd:558-569` attiva height fog **e** volumetrica
  insieme dalle impostazioni; in più due toggle morti (§1) confondono il menu.
- Tonemap di default `2` (Filmic) da `game_settings.gd:42`; filtri PSX/retro
  presenti come layer separati (`psx_style.gd`, `retro_post.gd`).

## 5. Duplicazioni

- **Colori**: `ColorMood`, `WorldPaletteSystem` (`.tres`) e
  `GameStyle`/`UIPalette` condividono ora la stessa palette Noir Jazz
  (restano tre API storiche ma con gli stessi valori).
- **Titolo mappa**: `MapStyle.map_title` (morto) duplica `MapAtlas` (attivo).
- **Animazioni UI**: `UIAnim` (morto) vs tween sparsi in `NotificationPresenter`,
  `hud.gd`, `Reticle`, `ScreenSplat` — cinque modi diversi di fare pop/shake/fade.

## 6. Pulizia sicura (eseguita 18/12/2026, verificata)

Rimozione dei 21 helper del gruppo A (§1) + file `scripts/ui/anim/ui_anim.gd`
(classe mai referenziata) + i due toggle morti `advanced_graphics`/
`atmospheric_fog` (variabili, setter, salvataggio/caricamento e voci di menu).
Nessun chiamante da aggiornare (zero occorrenze verificate); verifica finale:
scansione editor pulita, scena principale 900 iterazioni senza errori.
Backup pre-modifica: `opra_backup_auditfix` nella cartella Temp di OpenCode.

## 7. Ordine consigliato

1. Ok sulla pulizia sicura (§6) → rimozione + verifica. ✅ Fatto 18/12/2026.
2. Fase testi: rimozione `show_subtle` e soci dai 7 file (§2), tenendo solo
   contatore kill, avviso sfaso, soldi, munizioni, orologio.
   ✅ Fatto 18/12/2026: rimossi `show_subtle` (+22 chiamanti), `show_dialogue`,
   `show_drink_message` (audio resta via `play_sfx`), `show_mission_complete`,
   prompt, kill feed, numeri danno, testo cinematico, tracker missioni HUD
   (orologio reso autonomo in alto a destra), bark violenti/gesti MO-TE e
   avvisi di ebbrezza. Restano: contatore kill + banner milestone, soldi,
   munizioni/arma, orologio, avviso sfaso. Backup: `opra_backup_pretesti`.
3. Prototipi HTML per effetto, poi porting in Godot.
4. Grafica: ricalibrazione giorno (§4), una nebbia sola, catena colore unica.
5. Decisioni sulle feature sommerse (§1.B): pinball, TTS, chiamate telefono,
   dialoghi a scelte, radio di storia, `add_ammo`/`refill`.
