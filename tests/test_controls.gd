extends SceneTree

# Test del registro controlli: nessun conflitto, conflitti bloccati,
# persistenza, ripristino, tastierino separato dalla fila numerica.
# Uso: godot --headless --path . --script res://tests/test_controls.gd

var _fails := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	await process_frame
	InputRegistry.ensure_actions()

	# 1. Ogni azione esiste e nessun input e' condiviso.
	var missing := 0
	var conflicts := 0
	for action: String in InputRegistry.DEFAULTS:
		if not InputMap.has_action(action):
			missing += 1
			continue
		for ev in InputMap.action_get_events(action):
			if InputRegistry.conflict_of(ev, action) != "":
				conflicts += 1
	_check(missing == 0, "tutte le azioni registrate")
	_check(conflicts == 0, "nessun input duplicato (%d conflitti)" % conflicts)

	# 2. Un conflitto viene riconosciuto e BLOCCATO (W gia' usato da move_forward).
	var ev_w := InputEventKey.new()
	ev_w.physical_keycode = KEY_W
	_check(InputRegistry.set_binding("jump", ev_w) == "move_forward", "conflitto rilevato e bloccato")
	var jump_ev := InputMap.action_get_events("jump")[0] as InputEventKey
	_check(jump_ev.physical_keycode == KEY_SPACE, "l'assegnazione ambigua non viene salvata")

	# 3. Persistenza: nuova assegnazione salvata e ricaricata da disco.
	var ev_k := InputEventKey.new()
	ev_k.physical_keycode = KEY_K
	_check(InputRegistry.set_binding("reload", ev_k) == "", "riassegnazione lecita accettata")
	InputRegistry._loaded = false
	InputRegistry._overrides.clear()
	InputRegistry.ensure_actions()
	var expected := OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(KEY_K))
	_check(InputRegistry.binding_label("reload") == expected, "assegnazione personalizzata persistente")

	# 4. Ripristino dei predefiniti.
	InputRegistry.reset_defaults()
	_check(InputRegistry.binding_label("reload") == "R", "ripristino predefiniti")

	# 5. Tastierino numerico separato dalla fila superiore.
	var kp := InputMap.action_get_events("party_follow")
	var top := InputMap.action_get_events("weapon_1")
	_check(not kp.is_empty() and (kp[0] as InputEventKey).physical_keycode == KEY_KP_1, "ordini squadra sul tastierino")
	_check(not top.is_empty() and (top[0] as InputEventKey).physical_keycode == KEY_1, "slot armi sulla fila superiore")

	print("Results: ", _fails, " failed")
	quit(0 if _fails == 0 else 1)
