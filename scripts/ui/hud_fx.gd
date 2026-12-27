class_name HudFx
extends Node

# FX a schermo dell'HUD (estratto da hud.gd, pulizia 2026-12-19):
# flash danno, vignetta sangue a vita bassa, velo rabbia, vene da sfaso.
# Hud li alimenta con update_screen/flash_damage/set_rage.

var _damage_flash: ColorRect
var _damage_tween: Tween
var _blood_vignette: TextureRect
var _blood_level := 0.0
var _rage_overlay: ColorRect
var _eye_veins: ColorRect
var _veins_level := 0.0


func build(parent: CanvasLayer) -> void:
	_damage_flash = ColorRect.new()
	_damage_flash.color = Color(NoirTokens.BORDEAUX, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_damage_flash)
	parent.move_child(_damage_flash, 0)

	# Vignetta di sangue persistente a vita bassa: trasparente al centro,
	# rossa ai bordi. L'alpha lo guida update_screen in base alla vita.
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.set_color(1, Color(1, 1, 1, 1))
	grad.add_point(0.52, Color(1, 1, 1, 0))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 256
	gtex.height = 256
	_blood_vignette = TextureRect.new()
	_blood_vignette.texture = gtex
	_blood_vignette.modulate = Color(NoirTokens.PERICOLO.r, NoirTokens.PERICOLO.g, NoirTokens.PERICOLO.b, 0.0)
	_blood_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blood_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_blood_vignette)
	parent.move_child(_blood_vignette, 1)

	# Velo rabbia a tutto schermo (hud.gd lo accende con set_rage).
	_rage_overlay = ColorRect.new()
	_rage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rage_overlay.visible = false
	parent.add_child(_rage_overlay)
	parent.move_child(_rage_overlay, 0)

	# Vene negli occhi da sfaso: shader canvas a tutto schermo, intensita'
	# guidata da update_screen con dissolvenza in entrata e in uscita.
	_eye_veins = ColorRect.new()
	_eye_veins.name = "EyeVeins"
	var shader: Shader = null
	if ResourceLoader.exists("res://assets/shaders/eye_veins.gdshader"):
		shader = load("res://assets/shaders/eye_veins.gdshader") as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("intensity", 0.0)
		_eye_veins.material = mat
	_eye_veins.color = Color(1, 1, 1, 0)
	_eye_veins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye_veins.set_anchors_preset(Control.PRESET_FULL_RECT)
	_eye_veins.visible = false
	parent.add_child(_eye_veins)
	parent.move_child(_eye_veins, 2)


func update_screen(delta: float, sfaso: float, rage_level: float, hp_ratio: float) -> void:
	# Vene: compaiono con lo sfaso (da ~25%) e si dissolvono quando scende.
	var target := clampf((sfaso - 0.25) / 0.75, 0.0, 1.0)
	target = clampf(target * 0.9 + rage_level * 0.25, 0.0, 1.0)
	_veins_level = lerpf(_veins_level, target, minf(1.0, 2.2 * delta))
	if _eye_veins != null:
		_eye_veins.visible = _veins_level > 0.01
		var mat := _eye_veins.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("intensity", _veins_level)
	# Vita bassa: i bordi si insanguinano (sotto il 35%), dissolvenza morbida.
	var blood_target := clampf((0.35 - hp_ratio) / 0.35, 0.0, 1.0) * 0.85
	_blood_level = lerpf(_blood_level, blood_target, minf(1.0, 3.0 * delta))
	if _blood_vignette != null:
		_blood_vignette.modulate.a = _blood_level


func flash_damage() -> void:
	if _damage_tween != null and _damage_tween.is_valid():
		_damage_tween.kill()
	# Accessibilita': flash ridotto = picco molto piu' basso e breve.
	var peak := 0.12 if GameSettings.reduce_flashes else 0.4
	_damage_flash.color = Color(NoirTokens.BORDEAUX, 0.5 * peak / 0.4)
	_damage_tween = create_tween()
	_damage_tween.tween_property(_damage_flash, "color:a", 0.0, 0.04)
	_damage_tween.tween_property(_damage_flash, "color:a", peak, 0.0)
	# Dissolvenza finale morbida invece dello stacco secco.
	_damage_tween.tween_property(_damage_flash, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func set_rage(level: float) -> void:
	if _rage_overlay == null:
		return
	_rage_overlay.visible = level > 0.01
	if level > 0.01:
		var flick := 1.0 if int(Time.get_ticks_msec() / 90) % 5 != 0 else 0.4
		_rage_overlay.color = Color(NoirTokens.PINK, 0.18 * level * flick)
