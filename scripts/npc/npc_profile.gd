class_name NpcProfile
extends Resource

# Profilo di reazione di un civile (T3.2 del piano overhaul).
# Dati puri: percezione, soglie e comportamento. La logica sta in npc.gd.
# Due istanze .tres in piazza: curioso (default basso) e pauroso.

@export var display_name: String = "civile"
@export_range(4.0, 40.0) var vision_radius: float = 18.0
@export_range(40.0, 360.0) var vision_cone_deg: float = 100.0
@export_range(0.5, 5.0) var personal_space: float = 2.2
@export_range(5.0, 60.0) var hearing_radius: float = 26.0
@export_range(0.0, 1.0) var notice_threshold: float = 0.22
@export_range(0.0, 1.0) var alert_threshold: float = 0.55
@export var flee_on_alert: bool = false
@export_range(0.5, 4.0) var flee_speed: float = 1.7
@export_range(0.0, 8.0) var flee_distance: float = 3.0
@export_range(1.0, 10.0) var recover_after: float = 3.5
@export_range(0.0, 30.0) var voice_cooldown_sec: float = 8.0
# Fase 6: comportamenti per profilo. Default = comportamento civile base.
@export var approach_on_alert: bool = false     # si avvicina all'ultima posizione nota
@export_range(0.3, 4.0) var approach_speed: float = 1.4
@export var crouch_on_alert: bool = false       # si abbassa/copre in ALERT
@export_range(0.0, 2.0) var reaction_delay_sec: float = 0.0
@export var retreat_personal_space: bool = true
@export var chain_alert: bool = true            # propaga l'allerta a un vicino (1 hop)
@export var gesture_kind: StringName = &"nod"   # nod/look_around/agitato/tap/stare


static func make(kind: StringName) -> NpcProfile:
	var p := NpcProfile.new()
	match kind:
		&"curioso":
			p.display_name = "curioso"
			p.vision_radius = 22.0
			p.hearing_radius = 30.0
			p.notice_threshold = 0.15
			p.alert_threshold = 0.75
			p.flee_on_alert = false
			p.recover_after = 5.0
		&"pauroso":
			p.display_name = "pauroso"
			p.vision_radius = 16.0
			p.hearing_radius = 24.0
			p.notice_threshold = 0.3
			p.alert_threshold = 0.45
			p.flee_on_alert = true
			p.flee_speed = 2.2
			p.flee_distance = 3.5
			p.recover_after = 3.0
			p.crouch_on_alert = true
			p.gesture_kind = &"look_around"
		&"guardia":
			p.display_name = "guardia"
			p.vision_radius = 24.0
			p.vision_cone_deg = 120.0
			p.hearing_radius = 28.0
			p.notice_threshold = 0.2
			p.alert_threshold = 0.5
			p.flee_on_alert = false
			p.approach_on_alert = true
			p.approach_speed = 1.6
			p.reaction_delay_sec = 0.15
			p.recover_after = 4.0
			p.gesture_kind = &"stare"
		&"aggressore":
			p.display_name = "aggressore"
			p.vision_radius = 18.0
			p.hearing_radius = 26.0
			p.notice_threshold = 0.18
			p.alert_threshold = 0.35
			p.flee_on_alert = false
			p.approach_on_alert = true
			p.approach_speed = 2.2
			p.reaction_delay_sec = 0.0
			p.recover_after = 3.0
			p.voice_cooldown_sec = 5.0
			p.gesture_kind = &"agitato"
		&"eccentrico":
			p.display_name = "eccentrico"
			p.vision_radius = 16.0
			p.hearing_radius = 32.0
			p.notice_threshold = 0.12
			p.alert_threshold = 0.9
			p.flee_on_alert = false
			p.approach_on_alert = false
			p.reaction_delay_sec = 0.6
			p.recover_after = 6.0
			p.voice_cooldown_sec = 6.0
			p.gesture_kind = &"tap"
	return p
