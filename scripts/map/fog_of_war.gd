class_name FogOfWar
extends Node

# Fog of war delle mappe (radar e mappa a schermo intero): le zone mai viste restano coperte da una
# nebbia viola scura; camminando si scoprono, con il bordo sfumato. L'esplorazione resta in memoria
# per tutta la partita (nel codice, non nel salvataggio).
# Manopole: CELL (risoluzione), REVEAL_RADIUS (quanto vedi attorno a te), ENABLED.

const ENABLED := true
const CELL := 1.5              # metri per pixel della maschera
const REVEAL_RADIUS := 20.0    # metri scoperti attorno al giocatore
const UPDATE_EVERY := 0.2      # secondi tra un aggiornamento e l'altro

static var instance: FogOfWar

var player: Player
var bounds := Rect2()
var image: Image
var texture: ImageTexture
var timer := 0.0
var last_pos := Vector2(INF, INF)


func _ready() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("fog_of_war")
	await get_tree().process_frame   # la mappa ha creato i suoi mesh
	bounds = MapStyle.get_bounds(get_tree(), Vector3.ZERO)
	var w := maxi(8, ceili(bounds.size.x / CELL))
	var h := maxi(8, ceili(bounds.size.y / CELL))
	image = Image.create(w, h, false, Image.FORMAT_L8)
	image.fill(Color(0, 0, 0))
	texture = ImageTexture.create_from_image(image)


func _exit_tree() -> void:
	if instance == self:
		instance = null


# Rete di sicurezza: in alcune uscite (crash, quit immediato) _exit_tree non
# arriva, e il riferimento statico terrebbe vivo un nodo gia' liberato.
func _notification(what: int) -> void:
	if (what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE) and instance == self:
		instance = null


func _process(delta: float) -> void:
	if image == null:
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		return
	timer -= delta
	if timer > 0.0:
		return
	timer = UPDATE_EVERY
	var p := Vector2(player.global_position.x, player.global_position.z)
	if p.distance_to(last_pos) < CELL * 0.5:
		return
	last_pos = p
	_reveal(p)


# Scopre un cerchio con bordo sfumato (il valore gia' scoperto non torna mai indietro)
func _reveal(world: Vector2) -> void:
	var c := (world - bounds.position) / CELL
	var rad := REVEAL_RADIUS / CELL
	var x0 := maxi(0, int(c.x - rad) - 1)
	var x1 := mini(image.get_width() - 1, int(c.x + rad) + 1)
	var y0 := maxi(0, int(c.y - rad) - 1)
	var y1 := mini(image.get_height() - 1, int(c.y + rad) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / rad
			if d >= 1.0:
				continue
			var v := 1.0 - smoothstep(0.55, 1.0, d)
			var old := image.get_pixel(x, y).r
			if v > old:
				image.set_pixel(x, y, Color(v, v, v))
	texture.update(image)


# Collega un materiale di MapStyle alla maschera
func bind(mat: ShaderMaterial) -> void:
	if mat == null or texture == null:
		return
	# Le aree fuori mappa stanno a centinaia di metri dal paese: la maschera
	# copre solo il paese, quindi li' la nebbia oscurerebbe tutto l'atlas.
	var areas := get_tree().get_first_node_in_group("offmap_areas") as OffmapAreas
	if areas != null and not areas.current_area().is_empty():
		mat.set_shader_parameter("fog_on", 0.0)
		return
	mat.set_shader_parameter("fog_tex", texture)
	mat.set_shader_parameter("fog_origin", bounds.position)
	mat.set_shader_parameter("fog_size", Vector2(image.get_width(), image.get_height()) * CELL)
	mat.set_shader_parameter("fog_on", 1.0 if ENABLED else 0.0)
