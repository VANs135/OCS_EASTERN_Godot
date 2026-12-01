extends RefCounted

## 通规判定在 `scripts/rules/series/breakdown.gd`；本文件只把作品层调用转发过去。
const Series := preload("res://scripts/rules/series/breakdown.gd")

static func parent_pool(state: Dictionary, parent_id: String, data: Dictionary) -> String :
	return Series.parent_pool(state, parent_id, data)

static func _used(state: Dictionary, definition: String) -> int :
	return Series._used(state, definition)

static func copy_count(state: Dictionary, definition: String, data: Dictionary) -> int :
	return Series.copy_count(state, definition, data)

static func _free_id(state: Dictionary, definition: String) -> String :
	return Series._free_id(state, definition)

static func can_detach(parent: Dictionary, count: int) -> bool :
	return Series.can_detach(parent, count)

static func at_start_of_move(state: Dictionary, side: String, parent_id: String) -> bool :
	return Series.at_start_of_move(state, side, parent_id)

static func _options_raw(state: Dictionary, side: String, parent_id: String, data: Dictionary) -> Array :
	return Series._options_raw(state, side, parent_id, data)

static func options(state: Dictionary, side: String, parent_id: String, data: Dictionary) -> Array :
	return Series.options(state, side, parent_id, data)

static func advance_options(state: Dictionary, side: String, parent_id: String, data: Dictionary,
		departing: Array) -> Array :
	return Series.advance_options(state, side, parent_id, data, departing)

static func retreat_options(state: Dictionary, side: String, parent_id: String, data: Dictionary,
		departing: Array) -> Array :
	return Series.retreat_options(state, side, parent_id, data, departing)

static func _clone(state: Dictionary, parent: Dictionary, definition: String, data: Dictionary) -> Dictionary :
	return Series._clone(state, parent, definition, data)

static func detach(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary :
	return Series.detach(state, side, action, data)

static func detach_orders(state: Dictionary, side: String, orders: Array, departing: Array,
		data: Dictionary) -> Dictionary :
	return Series.detach_orders(state, side, orders, departing, data)

static func _detach_orders(state: Dictionary, side: String, orders: Array, departing: Array,
		data: Dictionary) -> Dictionary :
	return Series._detach_orders(state, side, orders, departing, data)

static func can_absorb(parent: Dictionary, detached: Dictionary) -> bool :
	return Series.can_absorb(parent, detached)

static func obligations(state: Dictionary, side: String) -> Array :
	return Series.obligations(state, side)

static func absorb(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary :
	return Series.absorb(state, side, action, data)

