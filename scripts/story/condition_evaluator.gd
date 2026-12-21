class_name StoryConditionEvaluator
extends RefCounted

## Valuta condizioni narrative definite nei JSON.
## Supporta: all, any, event, mission_completed, mission_active e flag.
static func evaluate(condition: Variant, context: Dictionary) -> bool:
	if condition == null:
		return true
	if not (condition is Dictionary):
		return false

	var conditions: Dictionary = condition
	if conditions.is_empty():
		return true

	if conditions.has("all"):
		var all_value: Variant = conditions.get("all", [])
		if not (all_value is Array):
			return false
		var all_items: Array = all_value
		for item: Variant in all_items:
			if not evaluate(item, context):
				return false
		return true

	if conditions.has("any"):
		var any_value: Variant = conditions.get("any", [])
		if not (any_value is Array):
			return false
		var any_items: Array = any_value
		for item: Variant in any_items:
			if evaluate(item, context):
				return true
		return false

	if conditions.has("event"):
		var events_value: Variant = context.get("events", [])
		if events_value is Array:
			return events_value.has(str(conditions.get("event", "")))
		return false

	if conditions.has("mission_completed"):
		var completed_value: Variant = context.get("completed_missions", [])
		if completed_value is Array:
			return completed_value.has(str(conditions.get("mission_completed", "")))
		return false

	if conditions.has("mission_active"):
		var active_value: Variant = context.get("active_missions", [])
		if active_value is Array:
			return active_value.has(str(conditions.get("mission_active", "")))
		return false

	if conditions.has("flag"):
		var flags_value: Variant = context.get("flags", {})
		if flags_value is Dictionary:
			var flags: Dictionary = flags_value
			return bool(flags.get(str(conditions.get("flag", "")), false))
		return false

	return false
