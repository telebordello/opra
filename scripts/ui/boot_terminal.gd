class_name BootTerminal
extends TerminalScreen

## Avvio del gioco (Fase 7): macchina da scrivere sul terminale, comando
## `>cumina l'opra`, raffica di comandi simulati con righe di errore/ok,
## corruzione glitch e apertura del MENU TERMINALE (in place, nessun cambio
## scena: il vecchio start_menu con la nebbia non entra).
##
## Adattato da scripts/ui/boot_terminal.gd del sorgente: stessa struttura
## (LINES, skip con INVIO/click, segnale finished, suppress_transition),
## frase e comando in sancataldese.

signal finished

const PHRASE := "oracchì, stasira chi c'è di fa?"
const COMMAND := ">cumina l'opra"
const LINES: Array[String] = [
	"OPRA — TERMINALE",
	"",
	"sissioni aperta: òspiti",
	"statu: in attesa",
	"",
	"oracchì, stasira chi c'è di fa?",
]
# [comando digitato, tono, riga di risposta]
const BURST: Array[Dictionary] = [
	{"cmd": ">monta interfaccia", "tone": "ok", "line": "interfaccia: pronta"},
	{"cmd": ">carica moduli", "tone": "ok", "line": "moduli: 12 caricati"},
	{"cmd": ">collega menu", "tone": "ok", "line": "menu: agganciatu"},
	{"cmd": ">verifica salvataggi", "tone": "err", "line": "avvisu: slot 03 illeggibile"},
	{"cmd": "", "tone": "dim", "line": "  ripiego supra lu backup .bak"},
	{"cmd": ">verifica salvataggi", "tone": "ok", "line": "salvataggi: ok · 10 slot"},
]

## Se true non apre il menu (usato dai test che vogliono solo il segnale).
var suppress_transition := false
## Menu da aprire alla fine.
var menu_scene_path := GamePaths.SCENE_TERMINAL_MENU
var skip_grace_msec := 350

var _done := false
var _start_msec := 0
var _menu: TerminalMenu


func _ready() -> void:
	super._ready()
	layer = 11
	_start_msec = Time.get_ticks_msec()
	set_breadcrumb("opra@boot:~")
	set_hint("INVIO · CLICK — SÀLTA")
	_run()


func _run() -> void:
	var first_content := true
	for line in LINES:
		if _done:
			return
		var tone: StringName = &"normal"
		if first_content and not line.strip_edges().is_empty():
			tone = &"amber"
			first_content = false
		await type_line(line, 0.016, tone)
		await _wait(0.22)
		if _done:
			return
	await _wait(0.45)
	if _done:
		return
	await type_line(COMMAND, 0.03, &"prompt")
	await _wait(0.4)
	for row in BURST:
		if _done:
			return
		var cmd := str(row.get("cmd", ""))
		if not cmd.is_empty():
			await type_line(cmd, 0.012, &"prompt")
			await _wait(0.05)
		await type_line(str(row.get("line", "")), 0.008, StringName(str(row.get("tone", "normal"))))
		await _wait(0.1)
	if _done:
		return
	await glitch(1.2)
	if _done:
		return
	_finish()


# Salto unico: INVIO/click (o skip() dai test) chiude digitazione, glitch e
# mostra subito il menu. Il segnale finished resta.
func skip() -> void:
	if _done:
		return
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	skip_typing()
	skip_glitch()
	cursor_off()
	finished.emit()
	if suppress_transition:
		return
	_open_menu()


func _open_menu() -> void:
	if _menu != null and is_instance_valid(_menu):
		return
	var path := menu_scene_path
	if not ResourceLoader.exists(path):
		push_warning("BootTerminal: menu non trovato: " + path)
		return
	_menu = (load(path) as PackedScene).instantiate() as TerminalMenu
	add_child(_menu)


func get_terminal_menu() -> TerminalMenu:
	return _menu


func _handle_extra_input(event: InputEvent) -> bool:
	if _done:
		return false
	if Time.get_ticks_msec() - _start_msec < skip_grace_msec:
		return false
	var is_click := event is InputEventMouseButton \
		and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if _key_of(event) != 0 or is_click:
		skip()
		return true
	return false
