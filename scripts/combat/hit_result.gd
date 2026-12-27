class_name HitResult
extends RefCounted

# Esito strutturato di un colpo (proiettile o mischia).
# Sostituisce il passaggio sparso di punto/normale/collider dentro gun.gd:
# chi spara produce il risultato, chi presenta (ImpactFeedback) lo consuma.
# La superficie arriva da HitSurface.resolve(); il danno è già calcolato
# da chi spara (sfaso incluso), qui non si ricalcola nulla.

var position: Vector3 = Vector3.ZERO
var normal: Vector3 = Vector3.UP
var collider: Object = null
var surface: int = HitSurface.Kind.CONCRETE
var damage: int = 0
var attacker: Node3D = null
