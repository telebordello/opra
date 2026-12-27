class_name TerminalMenuItem
extends RefCounted

## Voce di menu del terminale come DATO (Fase 7).
##
## Il TerminalScreen non conosce i comandi: riceve solo questi oggetti e li
## disegna. Campi:
##  - id          identificatore stabile (usato dai test e dalle sezioni)
##  - label       testo mostrato (es. ">gioca", "01  Partita 3")
##  - description spiegazione mostrata nel dossier a destra
##  - callback    azione su INVIO / click
##  - adjust      azione su < / -> (slider e cicli); riceve +1 o -1
##  - debug_only  la voce resta fuori dalle build non di debug
##  - enabled     false = riga spenta (intestazioni comprese)
##  - numbered    true = il terminale antepone "01  ", "02  "…
##  - kind        action | adjust | toggle | header

var id: String = ""
var label: String = ""
var description: String = ""
var callback: Callable = Callable()
var adjust: Callable = Callable()
var debug_only: bool = false
var enabled: bool = true
var numbered: bool = true
var kind: StringName = &"action"


static func make(p_id: String, p_label: String, p_description: String = "",
		p_callback: Callable = Callable(), p_kind: StringName = &"action") -> TerminalMenuItem:
	var item := TerminalMenuItem.new()
	item.id = p_id
	item.label = p_label
	item.description = p_description
	item.callback = p_callback
	item.kind = p_kind
	return item


static func from_dict(data: Dictionary) -> TerminalMenuItem:
	var item := make(
		str(data.get("id", "")),
		str(data.get("label", "")),
		str(data.get("description", "")),
		data.get("callback", Callable()) as Callable,
		StringName(str(data.get("kind", "action"))))
	item.adjust = data.get("adjust", Callable()) as Callable
	item.debug_only = bool(data.get("debug_only", false))
	item.enabled = bool(data.get("enabled", true))
	item.numbered = bool(data.get("numbered", true))
	return item


func with_adjust(cb: Callable) -> TerminalMenuItem:
	adjust = cb
	kind = &"adjust"
	return self


func as_header() -> TerminalMenuItem:
	kind = &"header"
	enabled = false
	numbered = false
	return self


func display_text(index: int) -> String:
	if kind == &"header":
		return label
	return ("%02d  %s" % [index + 1, label]) if numbered else label


func to_dict() -> Dictionary:
	return {
		"id": id, "label": label, "description": description,
		"callback": callback, "adjust": adjust, "debug_only": debug_only,
		"enabled": enabled, "numbered": numbered, "kind": kind,
	}
