# Framework narrativo — L'OPRA, Mon Amour

Tutta la storia vive in questa cartella: capitoli, missioni, obiettivi, descrizioni
e script. Il codice in `scripts/story/` legge i dati ed esegue gli hook.

> **Nessuna cutscene**: il sistema delle cutscene e' stato rimosso. La progressione
> e' gestita dai campi `prerequisites` / `available_at_start` dei file missione,
> valutati da `StoryMissionManager.refresh_unlocks()`.
> `sequence.json` ed `events.json` sono **documentazione**: nessun codice li legge.
> Aggiornali insieme alle missioni per evitare che la guida rimanga indietro.

## Struttura

```
story/
  README.md                     questo file
  sequence.json                 catena narrativa (solo documentazione)
  chapters/
    chapter_01.json             Capitolo I — 8 missioni
    chapter_02.json             Capitolo II — 7 missioni (l'ultima e' Lo Sbaratto)
    secondarie.json             7 missioni secondarie, sempre disponibili
    da_assegnare.json           Extra (C'e' un passiu)
  missions/<id>.json            una missione = dati + percorso script
  scripts/
    story_mission.gd            contratto degli hook (RefCounted)
    mission_base.gd             base con segnaposto, sottotitoli, waypoint, pulizia
    _template.gd                template da copiare
    <id>.gd                     uno script per missione
  events/, dialogues/           cataloghi di documentazione
```

## Stato delle missioni

Tutte le missioni dei capitoli e delle secondarie hanno **obiettivi reali** e si
completano da sole (`completion_mode: "objectives"`). Il vecchio stato "manual",
in cui chiudevano solo dal diario/debug, e' stato eliminato.

### Capitolo I (8)
Buonanotte, Biscottino → Non ti ho detto niente → Porco Di, Sandrine →
Brucia, bagascia, brucia → Le ragazze vogliono solo divertirsi →
Camora no, Giuvu → Buongiorno, Zio.

`brucia_bagascia_brucia.gd` mantiene la sequenza completa: notifica da
[SCONOSCIUTO] → The Woods → folla → bagno con rogo e scia di benzina →
fiammifero → panico e danno → sparatoria fino al Pandino.

### Capitolo II (7)
L'Isola che non c'e' → Sottosopra → Paterno Incident → Macari Di forratu cca →
Sono pazzo di te → Habemus Papam → **Lo Sbaratto** (minigioco del flipper,
spostato qui da `da_assegnare` e sbloccato dopo Habemus Papam).

### Secondarie (7)
Barbaglio, Allarme bomba al processo, Firria pi fuja, Abbrivarura du puzziddu,
**La Mosca**, **Vassallo**, **Santaera**. Le ultime tre colmano la lacuna dei
personaggi "danger zone" segnalata nelle versioni precedenti.

Tutte le missioni sono lanciabili da **Telefono → STIGLI DEBUG**, anche se
bloccate: il debug sblocca e avvia la missione richiesta.

## Aggiungere una missione

1. Copia `scripts/_template.gd` (o meglio `scripts/buonanotte_biscottino.gd`,
   che usa `StoryMissionBase`) e rinominalo come l'id.
2. Crea `missions/<id>.json` con `script` puntante al nuovo file, `objectives`
   (almeno uno con `id`, `event`, `target`), `completion_mode: "objectives"` e
   l'eventuale `rewards` (`{"type":"money","amount":N}` oppure
   `{"type":"flag","id":"...","amount":1}`).
3. Aggiungi una voce `{id, file, order}` al capitolo in `chapters/`.
4. Aggiungi il `prerequisites.mission_completed` alla missione successiva e
   aggiorna `sequence.json` (solo documentazione).

## Hook standard

`on_start(ctx)`, `on_update(delta, ctx)`, `on_complete(ctx)`, `on_interrupt(ctx)`,
`serialize()`, `restore(data)`. `ctx` contiene `player`, `manager`, `story`.
Nota: `on_update` e' dichiarato nel contratto ma **non viene chiamato** dal manager.

Le missioni concrete estendono `StoryMissionBase` e implementano `_begin()`;
`_on_waypoint()` puo' essere sovrascritto, ma deve chiamare `super._on_waypoint()`
per non perdere il report dell'obiettivo.

## Codifica

I file narrativi sono UTF-8. Il testo italiano (apostrofi, accenti, frecce →) e'
stato ripulito dal doppio encoding presente nelle versioni precedenti.

---

Aggiornato il 2026-11-19.
