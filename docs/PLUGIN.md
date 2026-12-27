# Plugin — integrazione finale (secondo giro)

Data: 18/12/2026. Fonti: 6 zip nei Download + release/kit scaricati da GitHub
(`limbonaut/limboai` v1.9.0 per Godot 4.8; `duckenclaw/godot-core`,
`godot-components-kit`, `godot-inventory-kit`, `godot-settings-kit`).
Backup pre-fase in Temp OpenCode: `opra_backup_preplugin2`,
`opra_backup_presfaso`, `opra_backup_prepost2`, `opra_backup_prebt`,
`opra_backup_pregraft`, `opra_backup_auditfix`, `opra_backup_pretesti`.

## Installati e attivi

### Post e sistema grafico Noir (overhaul 2026-12-18)
- Pacchetto nuovo `rendering/`: `NoirRender` (Environment/ciclo/fog/luci,
  wet-asphalt in città, pool lampioni, risoluzione interna) e `NoirPost`
  (grade unico `noir_color_grade.gdshader`, sotto HUD layer 10).
  `main.gd:_apply_graphics` delega a `NoirRender.apply_settings()`.
- Rimossi gli addon `post_processing`, `psx_shader`, `psx_visuals_gd4`
  (zero riferimenti runtime già prima) e i globals `psx_*` da
  `project.godot`. Restano gli shader di scena usati dai modelli
  (lowpoly, outline, backdrop menu, `eye_veins` sfaso).
- Tonemap da `GameSettings.tonemapping` (default ACES); SSR attivo solo
  con `ssao` acceso (stesso toggle degli effetti avanzati).
- Storico giro precedente: rimossi `ShaderDirector`/`RetroPost` e gli
  shader inutilizzati `dissolve`/`neon`; restava solo il tonemapper ACES.

### LimboAI (`addons/limboai`, binari Windows x86_64 editor+template, Godot 4.8)
- Cervello nemici riscritto a **Behavior Tree** (`BTPlayer` in `enemy.tscn`,
  albero costruito in codice da `enemy.gd:_build_bt`):
  Selector [fermo se pain/stagger] → [attacca se pronto] → [insegui],
  con task script dedicati in `scripts/ai/enemy_*.gd`
  (`BTAction`/`BTCondition`, accesso via `agent`).
- La BT (idle) decide direzione/velocità; `_physics_process` applica
  movimento e `move_and_slide`. API pubblica invariata
  (`setup`, `take_damage`, `apply_noise_wave`, dissolvenza).
- Verificato a runtime: il nemico insegue e colpisce fino a uccidere.

### SaveKit (`addons/savekit`, autoload `SaveManager`)
Abilitato ma **non usato come backend slot**: i suoi serializer sono
orientati ai nodi scena (`nodes/resources`), incompatibili con gli slot
JSON sanitizzati di `StorySaveManager` (formato, backup `.bak`, recupero).
Migrare avrebbe rotto i salvataggi esistenti senza vantaggi.

## Innesti mirati dai kit (codice adattato, kit non installati come addon)

Download in `Temp\opencode\kits` per riferimento. I kit interi **non** sono
copiati in `addons/`: collisioni di classi globali (`Door` di FPS Controller
vs `scripts/interaction/door.gd`, `Inventory` vs autoload esistente) e
dipendenze incrociate li renderebbero breakanti. Dal `godot-fps-controller`
sono stati innestati in `scripts/characters/player.gd`:
- **Slide**: crouch a velocità da sprint → scivolata (dir. corrente,
  11→5 m/s in 0,6 s, capsula accovacciata; esce per tempo/salto/aria).
- **Grab**: tasto G prende un `RigidBody3D` del gruppo `movable` davanti
  alla camera (freeze kinematic, ease 18/s), click = lancio, G = lascia;
  arma e braccia si nascondono mentre si tiene il prop.
- Camera shake: il sistema esistente (shake + flinch + land dip) è già
  equivalente; nessun innesto necessario.

## Armi: una sola pistola + pugni (`WeaponManager`)
- Autoload `scripts/core/weapon_manager.gd`: possiede `primary` (Diocaner,
  il `Gun` della scena) e `fists` (stesso `Gun` con `melee=true` e viewmodel
  procedurale in `_build_fists_model()`). Rotellina mouse su/giu =
`cycle_weapon(direction)` (pistola <-> pugni); click centrale / touch =
`toggle_melee()`; **Q** = `player.smoke()` (sigaretta). Input ignorato da
morti, telefono aperto o movimento bloccato.
- Rimossi: fucile a pompa, Invio modalità combattimento, rig
  `fps_arms/` (cartella cancellata), contatore uccisioni e banner.
- Mondo: mappa unica citta' Low-Poly City Kit (`assets/models/mappa/city.glb`)
  con collisioni AABB generate in `mappa.gd`; rimossi diner/distributore.
- UI/Testi: palette NOIR JAZZ / MYSTIC DECAY (`ui_palette.gd`,
  `game_theme.tres`) e font di sistema neutro (rimossi Big Shoulders Inline
  e Special Elite); minimappa in basso a sinistra. HUD senza slider sfaso
  e senza orologio; effetti sfaso a schermo = vene + splatter con dissolvenza.
  Prop con texture Tennents (etichetta birra) e Lucky Strike (pacchetto).
- La pistola è sempre in mano salvo telefono, prop in mano o veicolo;
  i salvataggi vecchi vengono riportati alla pistola.

## Non installati
- **Jeheno Simple FPS Weapon System**: demo completo (controller a stati +
  WeaponManager propri) inferiore al `gun.gd` custom (pugni, manipolazioni,
  scaling sfaso, hitstop); nessun innesto ritenuto migliore.
- Zip originali intatti in `C:\Users\thami\Downloads`.
