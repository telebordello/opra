# Architettura de L'OPRA (overhaul Noir 2026-12-18 + overhaul UI 2026-12-20)

Documento unico: sostituisce la vecchia cartella `docs/overhaul/` (descriveva
sistemi ormai cancellati). Se modifichi un sistema, aggiorna questa mappa.

## Avvio

`project.godot` → autoload: `GameSettings`, `StoryManager`, `PlayerStats`,
`SceneTransition`, `AudioDirector`, `GameRadio`, `TTS`, `Inventory`,
`WeaponManager`, `UIFeedback`. Scena principale:
`scenes/menus/boot_terminal.tscn` (terminale di boot, `scripts/ui/boot_terminal.gd`):
al termine (o allo skip) `SceneTransition.go(GamePaths.SCENE_START_MENU)` apre
`scenes/menus/start_menu.tscn`; da lì `GamePaths.SCENE_MAIN` (= `SCENE_CITY`,
`scenes/main.tscn`) avvia il mondo aperto della città (`scripts/world/main.gd`):
monta `NoirRender` (Environment/ciclo/fog/post via
`NoirPost`, materiali città e rig lampioni), DebugOverlay, bed audio,
`WorldHeat`, `AmbientEmittersGas` (piazza), `VehicleFleet`, `StoryDirector`;
poi `_ground_scene_characters` appoggia a terra gli spawn piazzati a scena
e recupera player/NPC/nemici di salvataggi vecchi. Il Sanatorio
(`scenes/sanatorio/sanatorio_main.tscn`) resta come scena interna,
raggiungibile dal telefono debug. Le ondate ambientali della città si fermano
mentre una missione narrativa è attiva.

## Interfaccia fuori dal gameplay (overhaul UI 2026-12-20)

Piano/spec: `docs/superpowers/plans/2026-12-20-opra-ui-overhaul.md` e
`docs/superpowers/specs/2026-12-20-opra-ui-overhaul-design.md`. HUD escluso:
i file di confine restano intatti (prova hash in Task 0/9).

- **`MenuStyle`** (`scripts/ui/menu_style.gd`, menu-only): layer sopra i token
  `NoirTokens` e gli helper neutri di `UIStyle` (invariato, condiviso con
  l'HUD). Possiede le factory di aspetto dei menu: pannello inclinato
  custom-draw (`SlantedPanel`), pulsanti e stati (focus con bordo ambra, non
  solo colore), slider, velo modale, stile dei `ConfirmationDialog`, header di
  sezione; il tap dei pulsanti riusa `GamePaths.SFX_PHONE_TAP` con guardia
  sull'autoload `AudioDirector`.
- **Terminale di boot** (`scenes/menus/boot_terminal.tscn` +
  `scripts/ui/boot_terminal.gd`): righe VT323 con typing, cursore, skip con
  prompt discreto; contiene la frase `lo scheletro ponderante si risolverà
  mai?` e il comando finale `>cumina l'opra`. Guard `_done` + seam
  `suppress_transition` per i test.
- **Main menu** (`scenes/menus/start_menu.tscn`): struttura e nodi preservati
  (il nodo `MapBackdrop` resta esente per nome in `tests/test_ui_layout.gd`);
  colonna menu e dossier dentro pannelli inclinati, pulsanti `MenuStyle`,
  dialoghi di conferma restilizzati. Lo sfondo è la vista 3D statica
  `scenes/menus/menu_vista.tscn` (`scripts/menus/menu_vista.gd`), catturata
  offline in `assets/images/menu_vista.png` da
  `scripts/tools/capture_menu_vista.gd` e mostrata dallo shader
  `assets/shaders/menu_map_backdrop.gdshader`.
- **Pannelli restilizzati** (stessi segnali/azioni/logica): pausa, impostazioni
  (categorie Audio/Video/Accessibilità/Controlli + conferma display 15 s con
  ripristino automatico), missioni, statistiche, storia, salvataggi e game
  over. Caricamento/transizione: solo il look del bordo burn in
  `scripts/autoload/scene_transition.gd`. Input e navigazione invariati
  (tastiera + mouse, `ui_cancel`, focus a ogni apertura).
- **Test e strumenti**: `tests/test_ui_overhaul.gd` (MenuStyle, terminale,
  pausa, settings display, pannelli), `tests/test_font_coverage.gd` (glifi di
  `locale/testi.csv`), `scripts/tools/capture_ui_overhaul.gd` (screenshot
  windowed di tutte le schermate menu).

## Mappa di gioco: citta' completa (`city.glb`)

- `assets/models/mappa/city.glb` (Low-Poly City Kit di Nobita1x3a, itch.io,
  modello GLB completo di strade, palazzi, auto, arredi e verde; nessuna
  licenza esplicita indicata nella pagina sorgente).
- `scenes/world/mappa.tscn` → `scripts/world/mappa.gd` (`class_name GameMap`,
  gruppo `game_map`). Carica il GLB, lo scala di `CITY_SCALE = 0.376`
  (1 unita' di gioco ≈ 2.65 m reali: strade ~7.5 m, palazzi 3-7 m, auto
  ~1.8 m, protagonista ~0.64 unita'), ottimizza i materiali condivisi
  (`texture_filter = NEAREST`, roughness 1, metallic 0, emission preservata)
  e genera le collisioni in codice:
  - piano d'appoggio unico `Ground` (top a `GROUND_Y = 0.07`),
  - quattro muri perimetrali invisibili a `WALL_X = 75.2`, `WALL_Z = 66.2`,
  - una scatola AABB per ogni oggetto solido del kit (~1128 collider).
- Strafe, tetti, auto, panchine, lampioni, alberi e arredi "morbidi" non
  hanno collider (esclusi per prefisso del kind, vedi `SOFT_KINDS`).
- `bounds_override = Rect2(-76, -67, 152, 134)` usato da minimappa, mappa
  grande e spawn nemici.
- Spawn del giocatore: `get_spawn_point()` = `(-24.8, 0.13, 20.3)` (incrocio
  aperto verificato); `main.tscn` piazza Player, nemici e NPC intorno a
  questo punto.
- Le vecchie aree offmap (diner, distributore) e i relativi pack/script sono
  stati rimossi. I salvataggi con coordinate della vecchia mappa (es.
  `1150, 0.5, 300`) vengono riportati allo spawn della citta' da
  `main.gd` (`_ground_scene_characters`, `restore_save_state`) e da
  `player.gd` (`_fallback_spawn`, `_sane_position`).

## Mappa a schermo intero e minimappa

- `MiniMap` (`scripts/map/minimap.gd`): radar tondo rotante (davanti = su),
  raggio `RANGE_M = 38`, diametro 266 px nel quadrante in basso a sinistra
  (`player.gd::_layout_minimap()`, margine 18 + safe insets); archi GTA
  ebbrezza (sodio, sx) e sfaso (aura, dx), cono visuale, bussola con gradi,
  distanza segnaposto, blip nemici/NPC/marker. (Ripristinata com'era prima
  dell'overhaul, con i token `NoirTokens`.)
- `FullMap` (`scripts/map/full_map.gd`, tasto M): mappa completa con legenda,
  marker, waypoint; nasconde la minimappa mentre aperta.
- `MapAtlas` (`scripts/map/map_atlas.gd`): unica area `TOWN`, atlas PNG
  `assets/images/maps/atlas_town.png` rigenerabile con
  `godot --headless --path . --script res://scripts/tools/export_map_atlases.gd`
  (rasterizza i triangoli di `city.glb`). Se la PNG manca, minimappa e mappa
  grande ricadono sul render 3D live via SubViewport (`MapStyle`,
  `map_style.gd`).
- Layout mobile (`hud.gd::_apply_touch_layout`, `touch_controls.gd`):
  minimappa in basso a sinistra, joystick sopra di essa, pulsanti azioni a
  destra, orologio in alto a sinistra, munizioni in basso al centro; il
  tocco sulla minimappa non avvia lo joystick.

## Palette e stile visivo (NOIR / JAZZ — overhaul 2026-12-18)

Sistema nuovo in `rendering/` (piano e spec in
`Desktop/migliorare le schermate/`): sostituisce DayNight, palette mondo,
ColorMood, GameStyle/UIPalette e gli addon post/psx (rimossi).

- Token: `rendering/ui/noir_tokens.gd` (`NoirTokens`): nero `#141416`,
  antracite `#1E1E22`, avorio `#E8DCC5`, ambra `#E6A33B`, verde acqua
  `#70C7B7`, ossido `#C2544A`; font OFL Bebas Neue / Barlow / VT323 mappati
  per ruolo in `FONT_FILES` (tabella nella sezione Font sotto) e getter mood
  diretti (`npc_color`, `blood`, `muzzle`). `assets/ui/game_theme.tres`
  allineato (default Barlow Regular).
- Mondo: `NoirRender` (`rendering/noir_render.gd`, gruppo `day_night`) è
  l'unico proprietario di Environment/cielo/fog/luci: stop del ciclo
  ri-autorati (giorno grigio-caldo, tramonto ambra eroico, notte prugna),
  una fog sola sempre attiva (depth+height), tonemap Filmic fisso,
  SSAO+glow sotto il toggle "Effetti avanzati"; SSR/SSIL/SDFGI/volumetrica
  spenti (costo alto, impatto basso a piena risoluzione). Pioggia leggera
  locale (`RainSystem`, si spegne sotto i tetti) con increspature nel
  wet-asphalt; materiali città trattati per famiglia (damp su
  marciapiedi/piazze, vegetazione desaturata, veicoli semi-lucidi,
  grime next_pass alla base degli edifici — vedi `mappa.gd`); overlay
  semafori ciclici e vapore dai tombini in `CityDressing`, desaturazione
  selettiva dei rossi nel grade e tint caldo del viewmodel Firearms.
  Regola debug: ogni effetto nuovo ha il suo controllo nel pannello F9
  (`debug_overlay.gd`, sezione EFFETTI).
- Materiali città: `NoirRender` applica `wet_asphalt.gdshader` alle
  superfici stradali del kit (125 superfici verificate) e monta un pool di
  32 SpotLight lampione riposizionate sui lampioni più vicini (ombre solo
  sui 5 più vicini); gli altri materiali restano tuned Nearest di `mappa.gd`.
- Post: `NoirFilmFX` (autoload, CanvasLayer 0 sotto HUD/menu: il film tocca
  solo il 3D, testi nitidi) + `noir_film_grade.gdshader`, unico passaggio:
  contrasto/saturation, split-tone ambra/freddo, vignetta morbida, grana
  fine a 24 fps, aberrazione cromatica <1px, halation sulle luci intense,
  burst dust/scratches occasionali, micro-flicker; preset CINEMA per
  menu/narrativa (auto-switch per scena), con gli artefatti da videocamera
  azzerati nei menu dal 2026-12-20 (vignetta, grana, flicker, gate,
  dust/scratch, chroma, halation: restano scanline e VHS leggeri). Preset gameplay in
  `noir_film_profile.tres`, override salvati in `user://noir_film_profile.cfg`,
  controlli completi nel pannello F9. Eredita' locandina (poster/ink/rossi)
  e aberrazione da sfaso. Ex `NoirPost` (CRT sopra tutto) dormiente.
  Notifiche evento:
  `UIFeedback` (`scripts/ui/anim/notification_presenter.gd`), pannelli
  Noir in coda (info/warn/story); i toast del telefono restano locali.
- Font: tre famiglie OFL (Bebas Neue, Barlow, VT323) mappate per ruolo in
  `NoirTokens.FONT_FILES`; tabella dettagliata sotto.
- Verifica grafica: `rendering/scenes/graphics_test/noir_graphics_test.tscn`
  + gate in `06_CHECKLIST_VERIFICA.md` nella cartella materiale.

### Font (OFL)

| Famiglia | File | Ruoli | Licenza |
|---|---|---|---|
| Bebas Neue | `BebasNeue-Regular.ttf` | `title`, `edition`, `head`, `alarm` | `OFL-BebasNeue.txt` |
| Barlow | `Barlow-Regular.ttf`, `Barlow-Medium.ttf`, `Barlow-SemiBold.ttf` | `body`, `flavor`, `caption` (Regular), `chronicle` (Medium), `mono_bold` (SemiBold) | `OFL-Barlow.txt` |
| VT323 | `VT323-Regular.ttf` | `pixel`, `mono` (terminale di boot) | `OFL-VT323.txt` |

`assets/ui/game_theme.tres` usa Barlow Regular come default. Glifi assenti in
una famiglia: ricadono sul fallback SystemFont di `NoirTokens._make_font`
(vedi `assets/fonts/README.md`).

## Armi e input

- `WeaponManager` (autoload `scripts/core/weapon_manager.gd`): pistola
  (Diocaner) + pompa + pugni (`melee`), ciclo rotellina a tre armi
  (`cycle_weapon`), click centrale/touch = `toggle_melee()` (pistola↔pugni);
  **T** = ispeziona arma (`play_inspect`). Viewmodel FFPS dei pack Firearms
  (`addons/psx_firearms`, animazioni draw/fire/reload/inspect/pump in
  `gun.gd`) con fallback al modello procedurale OPRA se il rig non carica.
  **Q** = `player.smoke()`: durante la sequenza il rig Survivor
  (`LESED_Survivor_Hands/`, gestito da `WeaponManager.show_survivor_context`)
  mostra accendino e mani mentre l'arma è nascosta; stessa commutazione
  per `door_push` sulle porte (`scripts/interaction/door.gd`).
  Rig Survivor e rig Firearms sono alternativi per contesto, mai entrambi
  visibili. Input ignorato da morti, telefono aperto o movimento bloccato.
- Input map generata a codice in `player.gd::_setup_input_actions`
  (nessuna sezione `[input]` in `project.godot`): se cambi un tasto aggiorna
  anche `touch_controls.gd` e `locale/testi.csv`.
- Veicoli: `VehicleFleet` (`vehicle_fleet.gd`) + `drivable_vehicle.gd` (GEVP);
  il SUV usa `assets/packs/suv/suv.glb`, il Pandino il modello procedurale di
  riserva (manca `assets/models/panda.glb`).

## Missioni, storia, salvataggi

- `StoryManager` (autoload) crea `StoryMissionManager`
  (`scripts/story/mission_manager.gd`); `story_director.gd` orchestra
  missioni/waypoint/sequenze. Eventi via `StoryManager.report_event`.
- Salvataggi: solo slot (`StorySaveManager`, `user://saves/slot_XX.json` +
  `.bak`). Posizioni e nemici fuori dai bounds della citta' vengono
  scartati/riportati allo spawn; il telefono offre solo il ritorno alla
  partenza (`PhoneData.TELEPORTS`).
- `WorldHeat`: unica area `"town"`, reverb/heat della citta' aperta.

## Asset mancanti noti (degradano in silenzio)

- `assets/models/panda.glb` assente → Pandino procedurale.
- `assets/audio/radio/Riders_on_The_Storm.wav`, varie voci audio citate nei
  README assenti: risolte a vuoto da `GamePaths`.

## Sanatorio (demo horror metrica)

- `scenes/sanatorio/sanatorio_main.tscn`: mappa di collaudo in metri veri
  (WorldScale, aree A–H) coi moduli dei pack in `assets/third_party/`;
  il Player esistente è scalato ×2,25 solo in questa scena. Calibrazione
  in `tests/scale_calibration.tscn`; collaudo fotografico in
  `Desktop/Nuova cartella/collaudo/` (`REPORT.md` + 5 PNG).

## Asset di terze parti (layout canonico)

- Zip sorgente fuori progetto: `Desktop/Nuova cartella/packs/`
  (+ `DOWNLOAD_REPORT.md` con SHA-256 e audit scale/rig).
- Nel progetto solo runtime: `addons/psx_firearms/` (Firearms, canonico),
  `LESED_Survivor_Hands/` in radice (runtime Survivor: godot/models/textures),
  `assets/third_party/<kit>/` (solo GLB e texture usati dal Sanatorio).
- Crediti/licenze: `assets_credits.md` in radice (Firearms è CC BY 4.0,
  credito obbligatorio). I `project.godot` annidati dei pack demo sono
  rinominati `.demo.txt` nella copia: gli zip restano intatti.

## Verifica

1. `godot --headless --path . --import`: import pulito.
2. `godot --headless --path . --script res://scripts/tools/export_map_atlases.gd`:
   rigenera `assets/images/maps/atlas_town.png`.
3. `godot --headless --path . res://scenes/main.tscn --quit-after 900`: zero
   errori di script (solo warning per asset mancanti noti).
4. In editor: menu → nuova partita → intro → spawn in citta' a terra → ondate
   nemiche → telefono (solo ritorno alla partenza) → salvataggio/ricarica.
