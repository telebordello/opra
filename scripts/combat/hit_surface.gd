class_name HitSurface
extends RefCounted

# Famiglie di superficie per il feedback d'impatto.
# La mappa principale ha un solo materiale atlas: la superficie NON si
# legge dai materiali, ma dai metadati dei collider ("surface" = Kind,
# oppure gruppo "surface_metal" / "surface_wood" / "surface_glass").
# Ordine di risoluzione: corpo (FLESH) > meta > gruppo > default CONCRETE.

enum Kind { CONCRETE, METAL, WOOD, GLASS, FLESH }

const NAMES := {
	Kind.CONCRETE: "cemento",
	Kind.METAL: "metallo",
	Kind.WOOD: "legno",
	Kind.GLASS: "vetro",
	Kind.FLESH: "corpo",
}

const META_KEY := "surface"


static func resolve(collider: Object) -> int:
	if collider == null:
		return Kind.CONCRETE
	if collider is Enemy:
		return Kind.FLESH
	var node := collider as Node
	if node != null:
		if node.has_meta(META_KEY):
			var meta: Variant = node.get_meta(META_KEY)
			if meta is String:
				return kind_from_name(str(meta))
			var v := int(meta)
			if v >= Kind.CONCRETE and v <= Kind.FLESH:
				return v
		if node.is_in_group("surface_metal"):
			return Kind.METAL
		if node.is_in_group("surface_wood"):
			return Kind.WOOD
		if node.is_in_group("surface_glass"):
			return Kind.GLASS
	return Kind.CONCRETE


static func name_of(kind: int) -> String:
	return str(NAMES.get(kind, "cemento"))


static func kind_from_name(surface_name: String) -> int:
	match surface_name:
		"metallo":
			return Kind.METAL
		"legno":
			return Kind.WOOD
		"vetro":
			return Kind.GLASS
		"corpo":
			return Kind.FLESH
		_:
			return Kind.CONCRETE
