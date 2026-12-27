# Narrative Bible · L'Opra

Documento di riferimento del comparto narrativo. Fonti: codice, JSON di missione, stringhe locale e audit narrativo del 2026-12-21. Ogni voce è tracciata con file:riga; ciò che non è nel progetto è marcato **PROPOSTA** e va validato prima di diventare canone.

## 1. Identità e tono

- **Genere**: mafia noir comico, siciliano, in prima persona. Grottesco e situazioni assurde, non caricatura etnica.
- **Protagonista**: Peppe Esporter, giocabile (`scripts/characters/vice.gd:15`).
- **Tema del titolo**: "L'Opra" resta volutamente opaco; il boot dice "lo scheletro ponderante si risolverà mai?" (`scripts/ui/boot_terminal.gd:5`). Mistero del titolo aperto.
- **Regola d'oro**: ogni telefonata ha un motivo, ogni incontro un peso, ogni oggetto importante è utilizzabile, ogni mistero genera curiosità e ogni evento produce conseguenze.

## 2. Mondo

- **La città**: un'unica mappa aperta (`city.glb`), mai nominata in gioco. È il "paese" delle missioni.
- **Luoghi nominati nel testo**: il porto, la piazza, il tribunale, il commissariato, il Comune, il garage di Peppe, "Da Lupo", il Bar Baglio, il Sanatorio (interno/demo), lo stadio San Cataldo.
- **Nomi siciliani reali usati come luoghi**: Serradifalco, San Cataldo, Caltanissetta/Cartnisé, Pian del Lago, Paternò, The Woods.
- **Decisione di continuità (PROPOSTA)**: un solo paese fittizio con quartieri che portano quei nomi storici; nessuna scena deve trattarli come città separate. Costo se sbagliato: contraddizione con testi esistenti che li usano come "il paese".

## 3. Personaggi

| Personaggio | Ruolo stabilito | Presenza attuale |
|---|---|---|
| Peppe Esporter | Protagonista siciliano | Player |
| Totò Matricer | Cugino di Peppe; gli presta l'auto; voce al telefono; "vice" registrato | Attore procedurale, chiamate, figura flipper |
| Biscottino | Figura d'infanzia, apparizione bianca con coppola; sa più di quanto dica | Missione 1, figura flipper |
| Lo zio | Parente perduto con un "vecchio debito", evocabile dal telefono | Summon, nessuna scena di risveglio |
| Sandrine | Turista belga scomparsa | Solo fascicolo; mai presente |
| Lupo | Destinatario dell'incontro con Totò | **Mancante**: né personaggio né locale |
| I Maonzesi | Clan ostile di Maonza, nemici generici | Nemici |
| Aldo Bellanca | NPC alleato; bar chiuso davanti al tribunale; combatte a soglie di marmo | Sanatorio/mappa test |
| Lucio Corsi | Musicista evocado; abbassa lo sfaso | NPC |
| Roger Waters | Membro dei Pink Floyd; cerca Gilmour | NPC |
| Turiddu Scanzu | Evocato, solo voce | Cameo |
| Santaera | Uomo che conosce una via non mappata | Waypoint |
| La Mosca | Boss donna "tornata" con una crew | Waypoint + kill |
| Vassallo | Uomo che vuole parlare, bloccato dai suoi | Waypoint + kill |
| Formaggio / la gotica | Episodio diplomatico al caffè | **Solo menzionati** |
| Freddy Munnizza | Passeggero del Pandino | Solo modello |
| La Curva (San Cataldo) | Tifosi: Capo Curva, U Bastemmiatore, U Tamburista, U Vecchio Abbonato, U Tifoso Esaltato, U Baracchinaru | Stadio |

**Parentele stabilite**: Totò è cugino di Peppe; lo zio è zio di Peppe. Genitori, fratelli, moglie o figli di Peppe non esistono nel progetto (**vuoto**). Parentela zio-Totò mai dichiarata (**vuoto**).

## 4. Cronologia

- **Prima del gioco**: infanzia di Peppe nel posto ora vuoto; perdita/debito dello zio; caccia dei Maonzesi; scomparsa di Sandrine; chiusura del bar di Aldo; partenza passata di La Mosca.
- **Ora di gioco**: boot e menu → notte 1: *Buonanotte, Biscottino* → *Non ti ho detto niente* → *Porco Di, Sandrine* → *Puliziari* (tutorial Totò) → *Brucia, bagascia, brucia* ("The Woods, trenta ottobre") → *Le ragazze...* → *Camora no, Giuvà* → *Buongiorno, Zio* → Capitolo II (*L'Isola che non c'è* → *Sottosopra* → *Paternò Incident* → *Macari Di forratu cca* → *Sono pazzo di te* → *Habemus Papam* → *Lo Sbaratto*).
- **Secondarie in parallelo** (tutte sbloccate tranne `ce_un_passiu`, che richiede *Brucia...*).
- Il progetto non ha un calendario: l'unica data assoluta è il 30 ottobre.

## 5. Misteri aperti

1. Chi/cos'è Biscottino (fantasma, sogno, memoria o vivo)?
2. Chi è Sandrine e dove è finita? Quale dei due profili compatibili?
3. Che cos'è l'"episodio di qualche giorno prima" legato a Sandrine?
4. Chi ha diffuso le immagini intime e perché?
5. Chi è Freddy Munnizza e perché sta nel Pandino?
6. Chi è lo zio, qual è il suo "vecchio debito", perché il suo modello ha quel volto?
7. Chi è Lupo?
8. Che cos'è "Bergiu"? (introduzione e Aldo)
9. Che incidente ha causato Formaggio con la gotica?
10. Che cos'è l'isola di Santaera e dove porta?
11. Che cos'è l'annuncio "Habemus Papam"?
12. Che cos'è "SCANNALI!"?
13. Perché La Mosca è "tornata"?
14. Chi sono le due sagome dell'intro?
15. Che cosa significa il titolo L'Opra?

## 6. Setup e payoff (ledger narrativo)

| Elemento piantato | Dove | Payoff attuale | Stato |
|---|---|---|---|
| Coppola di Biscottino (in inventario) | `inventory.gd:39-43` | Nessuno | **Da pagare** |
| Flag `biscottino_met` | `buonanotte_biscottino.json:39` | Nessuno | **Da pagare** |
| Flag `toto_car_taken` | `non_ti_ho_detto_niente.json:47` | Nessuno | **Da pagare** |
| Flag `sandrine_case_open` | `porco_di_sandrine.json:47` | Nessuno | **Da pagare** |
| Flag `sandrine_profiles_found` | `computer_terminal.gd:85` | Letto da nessuno | **Da pagare** |
| "Domani a mezzogiorno" di Totò | `non_ti_ho_detto_niente.gd:94` | Nessuno | **Da pagare** |
| Soglia di marmo di Aldo | `story_npc.gd:304-329` | Missione `sottosopra` slegata | **Da collegare** |
| Gilmour cercato da Roger | `locale/testi.csv:157` | Mai presente | Aperto |
| "Bergiu" | `testi.csv:143,163` | Mai spiegato | Aperto |
| Isola di Santaera | `lisola_che_non_ce.json:6-7` | Nessun seguito | Aperto |
| Befehl e modello dello zio | `phone_data.gd:14` | Solo summon | Aperto |

## 7. Contraddizioni e risoluzioni

| # | Problema | Prova | Risoluzione proposta |
|---|---|---|---|
| 1 | Sandrine "qualche giorno fa" senza episodio, contro "ieri sera" | `non_ti_ho_detto_niente.gd:127` vs `:14` | **PROPOSTA**: il notiziario del Pandino (immagini) diventa l'episodio sentito prima; la riga di Peppe cita esplicitamente quelle immagini. Da implementare dopo aver verificato che il Pandino sia accessibile prima del notiziario radio. |
| 2 | Due notiziari Sandrine con lo stesso audio ma storie diverse (scomparsa vs immagini) | `non_ti_ho_detto_niente.gd:13`; `panda_controller.gd:8,16` | **PROPOSTA**: un solo filo: prima le immagini (Pandino), poi la scomparsa (radio). Stesso speaker, testi distinti, audio riusato con testi diversi. |
| 3 | Biscottino: apparizione che svanisce vs figura viva al flipper | `pinball_room.gd:436-441` | **PROPOSTA**: Biscottino è qualcosa che appare dove vuole; la missione 1 non lo "uccide". Il pinball è un altro momento, coerente se non lo si spiega troppo. |
| 4 | `puliziari` promette Totò → SCANNALI! → Biscottino, ma non accade | `puliziari.json:7` | **PROPOSTA**: o si implementa, o si riscrive la nota per dire la verità. |
| 5 | Obiettivi non violenti realizzati come kill | `camora_no_ghiuva.json:13-19` ecc. | **PROPOSTA**: rinominare gli obiettivi in ciò che il giocatore fa davvero, o aggiungere un evento dedicato (es. `tender_won`). |
6 | Cinque nomi di paese per una mappa | §2 | Vedi decisione di continuità §2. |
| 7 | `sequence.json` non letto dal codice e già in disaccordo | `sequence.json:3` | Va considerato documentazione: o si allinea o si elimina. |
| 8 | Flag e stringhe morte | `testi.csv:151,185` | Pulire o usare; ogni flag deve avere un lettore o essere documentato come futuro. |
| 9 | Audio Pinball Wizard mai riprodotto (`data["audio"]` vs `pinball.audio`) | `lo_sbaratto.gd:20-33` | Bug tecnico da correggere. |
| 10 | Asset mancanti che rompono battute (suoneria Totò, young_lust, panda) | `08-ASSET-REGISTRY.md` | Procurare o sostituire; mai lasciare il silenzio come effetto non voluto. |

## 8. Regole per chi scrive missioni nuove

1. Una missione = tema, un set piece, un twist; niente "vai, spara, torna" senza una ragione narrativa.
2. Ogni evento narrativo deve avere un contratto verificabile (ID, trigger, azione, risultato, idempotenza, comportamento dopo save/load).
3. Niente avanzamenti temporizzati al posto di un'azione verificata.
4. Ogni elemento introdotto ha una funzione e, se è un setup, una voce nel ledger dei payoff.
5. Un dialogo importante si legge in quiete; l'esposizione minore si fa in movimento.
6. Ogni fallimento ha una riga di risposta; preferire il fail-forward al reload.
7. Non creare sistemi paralleli: estendere telefono, DialogueBox, mission manager, tutorial, event manager.
8. La comicità sta nella scrittura e nella situazione, mai nella caricatura.
