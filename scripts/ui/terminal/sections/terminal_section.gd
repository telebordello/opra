class_name TerminalSection
extends RefCounted

## Base delle sezioni del terminale (Fase 7).
##
## Una sezione riempie lo stesso guscio (TerminalScreen) di un'altra:
## cambia solo il contenuto (intestazione, output, voci di menu). `host` è
## il TerminalMenu che ospita la sezione; è tipizzato in modo debole
## (Variant) per non creare dipendenze cicliche fra class_name.

## TerminalMenu che ospita la sezione.
var host


func _init(host_menu) -> void:
	host = host_menu


## Nome della sezione (stesso id del breadcrumb).
func id() -> String:
	return ""


## Ricostruisce la sezione nel terminale.
func build() -> void:
	pass


## ESC / voce "arretu": torna al menu principale.
func back() -> void:
	host.open_section("menu")


## Voce senza numerazione automatica (righe di sezione, indietro, azioni).
func plain(item: TerminalMenuItem) -> TerminalMenuItem:
	item.numbered = false
	return item
