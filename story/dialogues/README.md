# Dialoghi delle missioni

Questa cartella è il posto previsto da `StoryManager.start_mission_dialogue()`
per i dialoghi esterni. **Non è una cartella di asset**: contiene dati di gioco
(JSON), non immagini o audio.

## Come viene risolta

In `story/missions/<id>.json` il campo `dialogue_file` può essere:

- un percorso assoluto `res://...`, usato così com'è;
- un nome relativo, che viene cercato qui: `res://story/dialogues/<nome>`.

## Formato

Il file JSON ha la stessa forma del blocco `dialogue` inline delle missioni:

```json
{
  "lines": [
    {
      "speaker": "Peppe",
      "text": "Testo della battuta.",
      "auto_advance_seconds": 4.0
    }
  ]
}
```

Una riga può avere anche `choices` (array) per le scelte del giocatore.

Le missioni attuali usano dialoghi inline nei rispettivi `mission.json`, quindi
questa cartella può restare vuota finché non serve esternalizzare un dialogo.
