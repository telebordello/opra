class_name PartyMemberProfile
extends Resource

# Dati di un compagno: identita', ruolo, aspetto, arma e battute.
# Nuovi sopravvissuti = nuova voce in default_profiles(), zero modifiche al codice.

@export var id := ""
@export var display_name := ""
@export var role := &"support"   # assault / medic / support / scout
@export var personality: PartyPersonality
@export var coat := Color(0.12, 0.09, 0.17)
@export var hair := Color(0.72, 0.64, 0.86)
@export var skin := Color(0.78, 0.62, 0.55)
@export var max_health := 100
@export var mag_size := 12
@export var damage := 8
@export var fire_interval := 0.35
@export var range_m := 22.0
# Modello GLB del compagno (con clip idle/locomozione); vuoto = fallback.
@export var model_path := ""
# Categoria -> Array[String] battute del personaggio (le generiche sono fallback).
@export var barks := {}

const ROLE_NAMES := {&"assault": "ASSALTATORE", &"medic": "MEDICO", &"support": "SUPPORTO", &"scout": "ESPLORATORE"}
# Un modello con clip per profilo: assalto, medico ed esploratrice.
const MODEL_BY_ID := {
	"rosa": "res://assets/models/characters/psx/csaf-low-poly-characters/models/fx_us_rifleman/fx_us_rifleman_skin0.glb",
	"dino": "res://assets/models/characters/psx/csaf-low-poly-characters/models/fv_medic/fv_medic_skin0.glb",
	"lia": "res://assets/models/characters/psx/csaf-low-poly-characters/models/bw_runner/bw_runner_skin0.glb",
}
const FALLBACK_MODEL := "res://assets/models/characters/psx/csaf-low-poly-characters/models/ct_tourist/ct_tourist_skin0.glb"


static func default_profiles() -> Array[PartyMemberProfile]:
	var out: Array[PartyMemberProfile] = []
	# Nomi e battute presi dalle Vite/Frasi di Cinebordello (San Cataldo):
	# gli id restano stabili per i salvataggi, cambiano solo nome e voci.
	var filippo := make("rosa", "Filippo Migliore", &"assault",
		Color(0.34, 0.11, 0.10), Color(0.10, 0.08, 0.07), Color(0.82, 0.64, 0.54),
		[0.85, 0.8, 0.2, 0.6, 0.5, 0.4, 0.8])
	filippo.barks = {
		"combat": ["Acqua 'un ni bivu sennò m'arrifriddu", "Ti dugnu na testata ca ti fazzu cantà 'o sole mio di notti"],
		"hurt": ["Ma pirchì mi rumbiti la minghia?", "Sono nella merda, mi tiro"],
		"support": ["Dammi un euro, compà", "A misericordia di Dio c'è, pi cu ci cridi"],
		"ambient": ["Lapa 300cc", "A San Cat è qualit è un ci n'è"],
		"command": ["Comandi! Adduma ssu Johnson", "Lo vuoi ora o subito?"],
	}
	out.append(filippo)
	var dino := make("dino", "Dino Blandino", &"medic",
		Color(0.16, 0.22, 0.16), Color(0.20, 0.18, 0.16), Color(0.76, 0.60, 0.50),
		[0.35, 0.5, 0.7, 0.5, 0.8, 0.9, 0.4])
	dino.barks = {
		"combat": ["Prondo?!", "Scupetta ca ammazza cu spara"],
		"support": ["A misericordia di Dio c'è, pi cu ci cridi", "Prondo?! Dimmi duvi ti fa mali"],
		"hurt": ["Ultime lettere di Japoco Ortis: Che cazzo?!", "Mi sono mancate sempre due cose: la paura e i soldi"],
		"ambient": ["Ogni Napoleone ha la sua Elba", "Vizi e virtù"],
		"down": ["Gli uomini morti non raccontano favole", "Uno dei chiodi che è stato usato per APPIZZARE il signore"],
	}
	out.append(dino)
	var taniddu := make("lia", "Taniddu Blo", &"scout",
		Color(0.25, 0.20, 0.10), Color(0.55, 0.42, 0.20), Color(0.84, 0.66, 0.56),
		[0.5, 0.65, 0.55, 0.8, 0.4, 0.6, 0.9])
	taniddu.barks = {
		"combat": ["Grana... o radio a terra", "Il ficcatore è arrivato"],
		"ambient": ["I piedina i po consumari, i schedina ti consumano", "Grana... o radio a terra"],
		"support": ["Si avi bisugnu di mi è già morta", "Tranquillu è cu è murtu"],
		"hurt": ["Unni pirsi i scarpi u Signuri", "Ma pirchì mi rumbiti la minghia? - Ma che vuol dire!"],
		"command": ["Amunì ca cangiamu pista", "Lo vuoi ora o subito?"],
	}
	out.append(taniddu)
	return out


static func make(id: String, nm: String, role: StringName, coat_c: Color, hair_c: Color, skin_c: Color, traits: Array) -> PartyMemberProfile:
	var p := PartyMemberProfile.new()
	p.id = id
	p.display_name = nm
	p.role = role
	var per := PartyPersonality.new()
	per.aggression = float(traits[0])
	per.courage = float(traits[1])
	per.caution = float(traits[2])
	per.sociability = float(traits[3])
	per.trust = float(traits[4])
	per.helpfulness = float(traits[5])
	per.initiative = float(traits[6])
	p.personality = per
	p.coat = coat_c
	p.hair = hair_c
	p.skin = skin_c
	p.model_path = str(MODEL_BY_ID.get(id, FALLBACK_MODEL))
	match role:
		&"assault":
			p.damage = 11
			p.fire_interval = 0.30
			p.mag_size = 15
		&"medic":
			p.damage = 6
			p.fire_interval = 0.45
			p.mag_size = 10
		&"scout":
			p.damage = 7
			p.fire_interval = 0.40
			p.mag_size = 12
			p.range_m = 26.0
		_:
			p.damage = 8
			p.fire_interval = 0.38
			p.mag_size = 12
	return p
