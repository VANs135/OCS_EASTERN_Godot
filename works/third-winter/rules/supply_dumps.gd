extends RefCounted

## 通规判定在 `scripts/rules/series/supply_dumps.gd`；本文件只把作品层调用转发过去。
const Series := preload("res://scripts/rules/series/supply_dumps.gd")

static func same_phase(cursor: Dictionary, stamp: Dictionary) -> bool :
	return Series.same_phase(cursor, stamp)

static func unloaded_tokens(state: Dictionary, id: String, dump: Dictionary) -> int :
	return Series.unloaded_tokens(state, id, dump)

static func credit(state: Dictionary, side: String, hex: String, tokens: int) -> Dictionary :
	return Series.credit(state, side, hex, tokens)

static func spend(state: Dictionary, id: String, dump: Dictionary, tokens: int) -> Dictionary :
	return Series.spend(state, id, dump, tokens)

