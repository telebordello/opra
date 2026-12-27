class_name TerminalStorySection
extends TerminalSection

## Sezione STORIA (Fase 7): capitoli e missioni da debug_catalog(), missioni
## attive/completate e marchi (flag) da StoryManager. Porta story_screen.gd
## del sorgente nella pelle terminale.

const MAX_FLAGS := 40


func id() -> String:
	return "storia"


func build() -> void:
	host.clear_output()
	host.set_header(["STORIA", "capituli · missioni · marchi"])
	host.set_side_panel("STORIA", [
		"- bloccata · V completa · > attiva",
		"Li marchi sunnu li flag dâ storia.",
		"ESC · arretu.",
	])
	var lines: Array[String] = []
	var active := StoryManager.active_missions
	lines.append("missioni attivi: " + (", ".join(active) if not active.is_empty() else "nudda"))
	lines.append("missioni cumpleti: %d" % StoryManager.completed_missions.size())
	for chapter: Dictionary in StoryManager.debug_catalog():
		lines.append("")
		lines.append("== %s ==" % str(chapter.get("title", "")))
		var missions_value: Variant = chapter.get("missions", [])
		if not (missions_value is Array):
			continue
		for entry: Dictionary in missions_value:
			var state := str(entry.get("state", "locked"))
			var mark := "-"
			if state == "completed":
				mark = "V"
			elif state == "active":
				mark = ">"
			lines.append("%s  %s" % [mark, str(entry.get("title", ""))])
	var flags := StoryManager.story_flags
	if not flags.is_empty():
		lines.append("")
		lines.append("marchi:")
		var count := 0
		for flag_id: Variant in flags:
			if count >= MAX_FLAGS:
				lines.append("  ... (%d in tuttu)" % flags.size())
				break
			lines.append("  %s = %s" % [str(flag_id), str(flags[flag_id])])
			count += 1
	for line in lines:
		host.print_line(line)
	host.set_menu([plain(TerminalMenuItem.make("arretu", ">arretu", "Turna ô menu.", back))])
