class_name TerminalStatsSection
extends TerminalSection

## Sezione STATISTICHE (Fase 7): le righe di PlayerStats.rows() (partita e
## totale), con le etichette in sancataldese. Porta stats_panel.gd del
## sorgente nella pelle terminale, senza il pannello inclinato.


func id() -> String:
	return "statistiche"


func build() -> void:
	host.clear_output()
	host.set_header(["STATISTICHE", "partita · tuttu"])
	host.set_side_panel("STATISTICHE", [
		"PARTITA: sta cursa.",
		"TUTTU: dô primu avviu.",
		"ESC · arretu.",
	])
	var lines: Array[String] = []
	lines.append("%-24s %12s %12s" % ["VUCI", "PARTITA", "TUTTU"])
	lines.append("-".repeat(50))
	for row: Array in PlayerStats.rows():
		lines.append("%-24s %12s %12s" % [
			TerminalStyle.stat_label(str(row[0])), str(row[1]), str(row[2]),
		])
	for line in lines:
		host.print_line(line)
	host.set_menu([plain(TerminalMenuItem.make("arretu", ">arretu", "Turna ô menu.", back))])
