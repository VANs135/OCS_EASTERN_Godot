extends RefCounted

## 通规判定在 `scripts/rules/series/ground_activity.gd`；本文件只把作品层调用转发过去。
const Series := preload("res://scripts/rules/series/ground_activity.gd")

static func activity(state: Dictionary) -> Dictionary :
	return Series.activity(state)

static func airlifted(state: Dictionary) -> Array :
	return Series.airlifted(state)

static func _same_phase(cursor: Dictionary, record: Dictionary) -> bool :
	return Series._same_phase(cursor, record)

static func can_move(unit: Dictionary, phase: String) -> bool :
	return Series.can_move(unit, phase)

static func allowance(unit: Dictionary, phase: String, data: Dictionary = {}) -> float :
	return Series.allowance(unit, phase, data)

static func movement_segment_closed(state: Dictionary) -> bool :
	return Series.movement_segment_closed(state)

