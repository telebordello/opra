class_name StoryEventManager
extends Node

signal event_reported(event_id: String, amount: int)

var occurred_events: Dictionary = {}

func report_event(event_id: String, amount: int = 1) -> void:
	if event_id.is_empty() or amount <= 0:
		return
	var previous_count: int = int(occurred_events.get(event_id, 0))
	occurred_events[event_id] = previous_count + amount
	event_reported.emit(event_id, amount)

func has_event(event_id: String) -> bool:
	return int(occurred_events.get(event_id, 0)) > 0

func get_event_count(event_id: String) -> int:
	return int(occurred_events.get(event_id, 0))

func get_event_ids() -> Array:
	return occurred_events.keys()

func restore(data: Dictionary) -> void:
	occurred_events.clear()
	for key: Variant in data.keys():
		var event_id: String = str(key)
		var count: int = maxi(0, int(data.get(key, 0)))
		if not event_id.is_empty() and count > 0:
			occurred_events[event_id] = count

func to_dict() -> Dictionary:
	return occurred_events.duplicate(true)
