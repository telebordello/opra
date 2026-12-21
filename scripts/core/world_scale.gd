class_name WorldScale
extends RefCounted

# Standard metrico definitivo (1 Godot unit = 1 metro) per la demo horror
# SANATORIO e le misure di produzione: porte, mobili, armi, oggetti.
# Il progetto esistente usa un'altra scala (citta' kit a 0.376): questo
# standard vale per le aree nuove costruite in metri veri, non riscala
# retroattivamente il mondo esistente. Vedi tests/scale_calibration.tscn.

# PLAYER
const PLAYER_HEIGHT := 1.80
const PLAYER_EYE_HEIGHT := 1.65
const PLAYER_RADIUS := 0.28
const PLAYER_SHOULDER_WIDTH := 0.46

# COLLISION
const CAPSULE_HEIGHT := 1.80
const CAPSULE_CENTER_Y := 0.90

# ARCHITECTURE
const DOOR_WIDTH := 0.90
const DOOR_HEIGHT := 2.10
const CEILING_HEIGHT := 2.70
const FLOOR_TO_FLOOR := 3.00
const CORRIDOR_WIDTH := 2.00

# FURNITURE
const TABLE_HEIGHT := 0.75
const CHAIR_SEAT_HEIGHT := 0.45
const BED_LENGTH := 2.00
const COUNTER_HEIGHT := 0.90

# ENVIRONMENT
const ROAD_LANE_WIDTH := 3.25
const SIDEWALK_WIDTH := 1.50
const STREETLAMP_HEIGHT := 4.00

# WEAPONS
const PISTOL_LENGTH := 0.21
const SHOTGUN_LENGTH := 0.95

# INTERACTIVE ITEMS
const BEER_HEIGHT := 0.25
const CIGARETTE_LENGTH := 0.08
const LIGHTER_HEIGHT := 0.07

# GRID
const MAIN_GRID := 2.00
const DETAIL_GRID := 0.10
