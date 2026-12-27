class_name NoirFilmProfile
extends Resource

# Preset NOIR_GAMEPLAY (file: noir_film_profile.tres). Il controller
# duplica questi valori in un dizionario di runtime: il .tres non viene
# mai modificato a runtime. Override utente in user://noir_film_profile.cfg.

@export var intensity := 1.0
@export var contrast := 1.25
@export var saturation := 0.88
@export var vignette := 0.36
@export var warm_highlights := 0.08
@export var cool_shadows := 0.035
@export var chroma_px := 0.55
@export var halation := 1.0
@export var scanline_amount := 0.0
@export var flicker_amount := 0.006
@export var gate_amount := 0.0
# Eredita' dalla passata "locandina" (poster/ink/red erano in NoirPost).
@export var poster_amount := 0.28
@export var poster_steps := 12.0
@export var ink_amount := 0.35
@export var red_desat := 0.35
# Foto 1: neri schiacciati, highlight espansi, bagnato globale, VHS su HUD.
@export var crush_amount := 0.4
@export var highlight_gain := 0.25
@export var wet_amount := 0.65
@export var distort_amount := 0.5
@export var soften_amount := 0.3
@export var vhs_intensity := 0.85
@export var vhs_chroma := 3.0
@export var vhs_scanline := 0.0
@export var vhs_tracking := 0.0
@export var vhs_vignette := 0.28
@export var vhs_distort := 0.8
@export var dust_amount := 0.0
@export var scratch_amount := 0.0
