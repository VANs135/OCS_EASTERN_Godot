extends RefCounted

## 条款：§12.6a（补给源）、§12.3a（直接拖取补给）
## Index a target and its neighbors, preserving target insertion order
## (packages/series/src/trace-targets.ts). Used to answer "does this reach touch a source".

var _ids: Array = []
var _by_hex: Dictionary = {}
var _seen: Dictionary = {}
var _neighbors: Callable


func _init(neighbors: Callable) -> void:
	_neighbors = neighbors


func add(id: String) -> void:
	if _seen.has(id):
		return
	_seen[id] = true
	var index := _ids.size()
	_ids.append(id)
	var touched := {id: true}
	for near: String in _neighbors.call(id):
		touched[near] = true
	for hex: String in touched:
		if not _by_hex.has(hex):
			_by_hex[hex] = []
		_by_hex[hex].append(index)


func intersects(within: Dictionary) -> bool:
	for hex: String in within:
		if _by_hex.has(hex):
			return true
	return false


## 全部已登记目标（按插入顺序），供预计算覆盖等批量消费方使用。
func ids() -> Array:
	return _ids.duplicate()


func matching(within: Dictionary) -> Array:
	var found := {}
	for hex: String in within:
		for index: int in _by_hex.get(hex, []):
			found[index] = true
	var order := found.keys()
	order.sort()
	var result := []
	for index: int in order:
		result.append(_ids[index])
	return result


## 只匹配目标格本身，不把目标的相邻格算进来。用于必须排除“相邻通融”的场景，
## 例如 12.3c 已经在该格用过一次相邻之后，不能再借该格的相邻续一次。
func matching_exact(within: Dictionary) -> Array:
	var result := []
	for id: String in _ids:
		if within.has(id):
			result.append(id)
	return result
