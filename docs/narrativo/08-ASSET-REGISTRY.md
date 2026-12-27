# Asset Registry · L'Opra (2026-12-21)

Inventario verificato sul filesystem del progetto (`O:\Progetti\opra\assets`). Dimensioni misurate, non stimate.

## Modelli 3D (`assets/models`, 501 file, 662,5 MB)

| Asset | Stato | Uso | Note |
|---|---|---|---|
| `models/mappa/city.glb` (2,7 MB) | DISPONIBILE | Mondo principale (`GameMap`) | Low-Poly City Kit (Nobita1x3a). Licenza non esplicita: da chiarire prima della distribuzione |
| `models/characters/**` (654,9 MB) | DISPONIBILE | Player viewmodel, nemici, NPC, party | Molti duplicati: `.zip` sorgente, `.blend`, `.fbx`, `.blend1` non usati (dieta modelli rimandata) |
| `models/interiors/**` (3,1 MB) | DISPONIBILE | Interni auto (CC0 Grab3D) | Texture PBR incluse |
| `models/arcade/**` (0,6 MB) | DISPONIBILE | Sala flipper (Kenney, CC0) | |
| `models/pinball/**` (0,1 MB) | DISPONIBILE | Tavolo flipper | |
| `models/panda.glb` | **MANCANTE** | Pandino di `PandaController` | Il modello è referenziato ma non esiste: il veicolo non ha la sua auto |
| `models/freddymunnizza.glb` | DISPONIBILE | Passeggero del Pandino | |

## Audio (`assets/audio`, 126 file, 230,6 MB)

| Cartella | File | Stato | Note |
|---|---|---|---|
| `radio/` | 39 | DISPONIBILE | Playlist musicale (183 MB); `young_lust` mancante dopo il notiziario del Pandino |
| `voci/` | 32 | DISPONIBILE | Aldo, Lucio, Roger, Party, Turiddu. Niente voci per Biscottino, Totò, Sandrine |
| `interfaccia/` | 20 | PARZIALE | `npc.wav` mancante (warning a runtime); `telefonata_toto.wav` **MANCANTE** (suoneria di Totò muta) |
| `su_evento/` | 6 | DISPONIBILE | `notiziario_sandrine.wav`, `sandrine_notification.wav`, `befehl.mp3` |
| `bastemii/` | 26 | DISPONIBILE | |
| `urli/` | 0 | VUOTA | |

## Font (`assets/fonts`, 14 file)

Bebas Neue, Barlow, VT323 (OFL) mappati in `NoirTokens.FONT_FILES`.

## Shader

7 file in `assets/shaders/` (lowpoly, grime, wet asphalt, film grade...) + `rendering/shaders/`.

## Terze parti (`assets/third_party`, 523 file, 10,5 MB)

| Pack | Stato | Licenza |
|---|---|---|
| Imersa PSX Abandoned Hospital | IN USO (Sanatorio) | uso commerciale/personale, no ridistribuzione come pack |
| Nickben12 PSX Hospital Pack | NON USATO | commerciale consentito, royalty-free |
| Leckie PSX Horror Sampler | NON USATO | commerciale/non commerciale |
| LESED Survivor Hands | IN USO | no ridistribuzione come pack |
| PSX Firearms (addon) | IN USO | CC BY 4.0, credito obbligatorio |
| wrad arms | NON USATO | solo documentazione |

## Asset creati per le missioni demo (procedurali, nessuna dipendenza esterna)

- `BiscottinoApparition` (figura bianca + coppola + luce, dissolve via shader lowpoly).
- `CoppolaPickup` (coppola fisica raccoglibile).
- `MissionActor` (Totò low-poly).
- `GarageDoor` (serranda), `ComputerTerminal` (scrivania, monitor, tastiera, luce).
- `SandrineInvestigationUI` + caso dati `story/investigation/sandrine_case.json`.

## Asset mancanti che bloccano elementi narrativi

1. `models/panda.glb` → il Pandino è invisibile/senza modello.
2. `audio/interfaccia/telefonata_toto.wav` → la chiamata di Totò non suona.
3. `audio/radio/young_lust.*` → dopo il notiziario del Pandino non parte la traccia prevista.
4. Voci per i personaggi principali (Biscottino, Totò, Sandrine): assenti.
5. Modello umanoide dedicato a Totò/Biscottino: sostituito da asset procedurali coerenti.
