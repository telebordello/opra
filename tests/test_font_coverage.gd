extends SceneTree

# Copertura glifi delle tre famiglie di font (Bebas Neue / Barlow / VT323)
# sui codepoint presenti in res://locale/testi.csv. Fallisce solo se un
# codepoint lettera Latin-1 Supplement / Latin Extended (U+00C0-U+017F)
# presente nel CSV manca in tutte e tre le famiglie; gli altri mancanti
# sono eccezioni ammesse, coperti a runtime dal fallback SystemFont in
# NoirTokens._make_font. Uso:
#   godot --headless --path . --script res://tests/test_font_coverage.gd

var _passed := 0
var _failed := 0


func _check(cond: bool, label: String) -> bool:
	if cond:
		_passed += 1
		print("OK: ", label)
	else:
		_failed += 1
		print("FAIL: ", label)
	return cond


func _family_base(f: Font) -> Font:
	# NoirTokens.font() restituisce un FontVariation con fallback di sistema:
	# la copertura va misurata sul font di base (la famiglia vera), altrimenti
	# il fallback maschera i glifi mancanti.
	if f is FontVariation:
		var bv := f as FontVariation
		if bv.base_font != null:
			return bv.base_font
	return f


func _load_families() -> Array:
	var families: Array = []
	var roles: Array = [
		[&"title", "Bebas Neue (title)"],
		[&"body", "Barlow (body)"],
		[&"mono", "VT323 (mono)"],
	]
	for entry_v in roles:
		var role: StringName = entry_v[0]
		var label: String = entry_v[1]
		var base := _family_base(NoirTokens.font(role))
		families.append({"role": role, "label": label, "font": base})
	return families


func _fonts_load(families: Array) -> bool:
	var ok := true
	for fam_v in families:
		var fam: Dictionary = fam_v
		var base := fam["font"] as Font
		ok = _check(base != null, "famiglia caricata: %s" % fam["label"]) and ok
		# Un file mancante non deve essere mascherato dal fallback SystemFont:
		# la famiglia vera è un FontFile, il fallback no (hardening Task 9).
		ok = _check(base is FontFile, "family file caricato: %s" % fam["label"]) and ok
	return ok


func _collect_codepoints(text: String) -> Array:
	var seen := {}
	for i in text.length():
		seen[text.unicode_at(i)] = true
	var cps := seen.keys()
	cps.sort()
	return cps


func _coverage_ok(families: Array, cps: Array) -> bool:
	for fam_v in families:
		var fam: Dictionary = fam_v
		var f := fam["font"] as Font
		var missing := 0
		for cp_v in cps:
			if not f.has_char(cp_v):
				missing += 1
		print("MISSING %d codepoint CSV in %s" % [missing, fam["label"]])

	var latin_missing: Array = []
	for cp_v in cps:
		var cp: int = cp_v
		var in_any := false
		for fam_v in families:
			if (fam_v["font"] as Font).has_char(cp):
				in_any = true
				break
		if in_any:
			continue
		if cp >= 0x00C0 and cp <= 0x017F:
			latin_missing.append(cp)
		else:
			print("EXCEPTION U+%04X %s (missing from all three families; SystemFont fallback)" % [cp, String.chr(cp)])
	var parts: Array = []
	for cp_v in latin_missing:
		parts.append("U+%04X" % cp_v)
	return _check(latin_missing.is_empty(),
		"nessun codepoint Latin U+00C0-U+017F assente da tutte le famiglie (%s)" % ", ".join(parts))


func _initialize() -> void:
	await process_frame

	var csv_text := ""
	var file := FileAccess.open("res://locale/testi.csv", FileAccess.READ)
	if file != null:
		csv_text = file.get_as_text()
		file.close()
	if not _check(not csv_text.is_empty(), "locale/testi.csv caricato"):
		quit(1)
		return

	var cps := _collect_codepoints(csv_text)
	_check(not cps.is_empty(), "codepoint distinti raccolti (%d)" % cps.size())

	var families := _load_families()
	if not _fonts_load(families):
		print("Results: %d failed" % _failed)
		quit(1)
		return

	_coverage_ok(families, cps)

	print("Passed: %d" % _passed)
	print("Results: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)
