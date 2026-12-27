class_name WorldStimulus
extends RefCounted

# Stimolo di mondo strutturato (Fase 6, T6.1): tipo, posizione, intensita',
# sorgente, timestamp, hop di propagazione e tags. Gli NPC lo ricevono solo
# se possono percepirlo (distanza/LOS nel loro receive_stimulus): nessun
# evento globale onnisciente.

static func make(kind: StringName, pos: Vector3, intensity: float, source_id: int = 0, hops: int = 0, tags: Array = []) -> Dictionary:
	return {
		"type": kind,
		"position": pos,
		"intensity": intensity,
		"source_id": source_id,
		"hops": hops,
		"msec": Time.get_ticks_msec(),
		"tags": tags.duplicate(),
		"visited": [],
	}


static func emit(tree: SceneTree, stim: Dictionary) -> void:
	if tree == null:
		return
	for node in tree.get_nodes_in_group("npc_perception"):
		if is_instance_valid(node) and node.has_method("receive_stimulus"):
			node.call("receive_stimulus", stim)
