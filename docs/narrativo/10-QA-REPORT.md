# QA Report · L'Opra (audit narrativo 2026-12-21)

Eseguito con Godot 4.8 headless da `O:\Programmi\Godot\Godot_v4.8-stable_win64_console.exe`.
Un test è "verde" solo se l'ho eseguito e ho letto il risultato.

## Batteria automatica (baseline)

| Test | Come | Esito | Note |
|---|---|---|---|
| `tests/test_mission_validation` | scena | 33/33 | catalogo, sblocchi, reward, save/restore, economia ferro |
| `tests/test_demo_missions` | scena | 50/50 | 3 missioni demo + catena debug |
| `tests/test_ce_un_passiu` | scena | 21/21 | missione secondaria, agguato a ondate |
| `tests/test_city_waypoints` | scena | 9/9 | città: bounds, 127 punti calpestabili, snap, avvio missione 1 |
| `tests/test_ui_overhaul` | script | 51/51 | menu, pannelli, terminale |
| `tests/test_ui_layout` | script | 0 failed | layout menu a tre risoluzioni |
| `tests/test_music_tutorial` | script | 0 failed | radio, tutorial, sblocchi |
| `tests/test_arena_speed` | script | 0 failed | |
| `tests/test_audio_system` | scena | 0 failed | |
| `tests/test_character_model` | script | 0 failed | |
| `tests/test_controls` | script | 0 failed | |
| `tests/test_font_coverage` | script | 0 failed | glifi delle stringhe localizzate |
| `tests/test_party` | script | 0 failed | |
| `tests/test_stadium` | scena | 0 failed | |
| `tests/test_vice` | script | 0 failed | |

Smoke run: città 600 frame → exit 0, nessun errore di script; Sanatorio 300 frame → exit 0, nessun errore di script. Gli "ERROR: Not supported by this display server" sono limiti headless preesistenti.

## Verifiche P1 (HUD e rissa)

| Test | Esito |
|---|---|
| `tests/test_demo_missions` (rissa a tre atti) | 51/51 |
| `tests/test_city_waypoints` (HUD nel mondo città) | 9/9 |
| `tests/test_ui_layout` (menu a 3 risoluzioni) | 0 failed |
| `tests/test_ui_overhaul` | 51/51 |

Nessun errore nuovo nei log; restano solo i warning noti (Pandino con modello SUV, renderer dummy headless).

## Verifiche che richiedono una sessione umana (NON dichiarate superate)

- Feel di guida, input mouse, leggibilità dei dialoghi e della UI a schermo.
- Ritmo narrativo percepito durante un playthrough completo.
- Posizionamento a occhio dei prop di missione sulle strade della città.

## Apparato vocale

- TTS disponibile via ElevenLabs (`scripts/audio/tts_client.gd`) ma **non configurato**: nessuna chiave in `ELEVENLABS_API_KEY` né in `user://tts.cfg`. Le voci per Biscottino, Totò e Sandrine restano BLOCCATE DA UNA DIPENDENZA.
- Fallback attivi nel codice: suoneria di Totò sostituita se il file manca, suono di successo investigazione esistente, notiziario Sandrine già presente.

## Problemi noti ancora aperti

1. Protagonista senza modello/corpo giocabile; `Vice` è uno stub.
2. HUD senza tracker obiettivi on-screen e senza prompt d'interazione.
3. 17 missioni su 23 sono scheletri (caption + waypoint + spawn generico); obiettivi non violenti resi come `kill`.
4. Party non trasferito al cambio scena e non salvato nel Sanatorio; contratto di salvataggio non uniforme (stadio).
5. Dialoghi di missione (`present`) non bloccano movimento/interazioni.
6. Asset mancanti: `panda.glb` (fallback SUV), suoneria di Totò, `young_lust`, `npc.wav`, `dino-missione.wav`, `Riders_on_The_Storm.wav`, voci per Biscottino/Totò/Sandrine.
7. Due notiziari Sandrine con lo stesso audio e storie diverse; "qualche giorno fa" senza episodio (riga corretta, non la lore completa).
8. Licenza di `city.glb` non esplicita: da chiarire prima della distribuzione.
9. Verifica umana (feel, ritmo, posizionamento prop, leggibilità) non eseguibile in headless: non dichiarata superata.
