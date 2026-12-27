class_name TerminalConsole
extends RefCounted

## Console cheat/debug del terminale (Fase 7), adattata al progetto target.
##
## Nel sorgente ("opra test") i comandi soldi/sfaso/ora/tp/armali/ondata/uccidi
## parlavano con GameState, WorldDirector, WavesDirector e OpraLighting:
## nessuno di questi esiste nel target O:\Progetti\opra (il mondo e'
## scripts/world/main.gd, senza quelle API). Per non rompere il menu, qui
## resta solo "aiuto": gli altri comandi rispondono che non sono disponibili
## nella mappa ospedale PSX. Ripristinarli = agganciare main.gd (vedi
## docs/ANALISI_PROGETTO.md, nice-to-have).

var host

var commands: Dictionary = {}


func _init(host_menu) -> void:
	host = host_menu
	_register("aiuto", "aiuto", "Lista di cumanni.", _cmd_help)
	_register("soldi", "soldi [n]", "Non disponibile: manca GameState nel target.", _cmd_unavailable)
	_register("sfaso", "sfaso [n]", "Non disponibile: manca GameState nel target.", _cmd_unavailable)
	_register("ora", "ora [h]", "Non disponibile: manca WorldDirector nel target.", _cmd_unavailable)
	_register("tp", "tp <regione>", "Non disponibile: manca WorldDirector nel target.", _cmd_unavailable)
	_register("armali", "armali [n]", "Non disponibile: manca WorldDirector nel target.", _cmd_unavailable)
	_register("armali_auto", "armali_auto", "Non disponibile: manca WorldDirector nel target.", _cmd_unavailable)
	_register("ondata", "ondata", "Non disponibile: manca WavesDirector nel target.", _cmd_unavailable)
	_register("uccidi", "uccidi", "Non disponibile: manca WavesDirector nel target.", _cmd_unavailable)


func _register(name: String, usage: String, help_text: String, run: Callable) -> void:
	commands[name] = {"usage": usage, "help": help_text, "run": run}


func execute(line: String) -> String:
	var parts := line.strip_edges().split(" ", false)
	if parts.is_empty():
		return ""
	var name := _normalize(str(parts[0]))
	if not commands.has(name):
		return "errore: cumannu scanusciutu '%s' - scrivi 'aiuto' pe cumanni" % str(parts[0])
	var args: Array[String] = []
	for i in range(1, parts.size()):
		args.append(str(parts[i]))
	var entry: Dictionary = commands[name]
	var run := entry.get("run", Callable()) as Callable
	if not run.is_valid():
		return "errore: cumannu senza azioni"
	return str(run.call(args))


func command_names() -> Array[String]:
	var out: Array[String] = []
	for name: Variant in commands.keys():
		out.append(str(name))
	out.sort()
	return out


func _normalize(text: String) -> String:
	return text.to_lower().strip_edges() \
		.replace("à", "a").replace("è", "e").replace("ì", "i").replace("ò", "o").replace("ù", "u")


func _cmd_help(_args: Array[String]) -> String:
	var lines: PackedStringArray = []
	lines.append("cumanni:")
	for name: Variant in command_names():
		var entry: Dictionary = commands[name]
		lines.append("  %-14s %s" % [str(entry.get("usage", name)), str(entry.get("help", ""))])
	return "\n".join(lines)


func _cmd_unavailable(_args: Array[String]) -> String:
	return "errore: cumannu nun dispunibili 'n sta mappa (ospedali PSX): manca l'API mondo del sorgente"
