extends RefCounted

## 斯摩棱斯克战斗补给账本：把盘上补给站与运输车货载按可达性提供给通规 combat_supply.gd。
## 扣款先记在本地副本，roll 成功后才 commit，避免掷骰/校验失败时漏扣或污染盘面。

const Result := preload("res://scripts/core/result.gd")

var _game: RefCounted
var _dumps: Dictionary
var _cargo: Dictionary = {}


func _init(game: RefCounted) -> void:
	_game = game
	_dumps = game.state.dumps.duplicate(true)


func _source(id: String) -> Dictionary:
	if _dumps.has(id):
		var dump: Dictionary = _dumps[id]
		if int(dump.get("tokens", 0)) <= 0:
			return {}
		return {"id": id, "tokens": int(dump.tokens), "wagon": false, "side": str(dump.get("side", ""))}
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty() or unit.get("cargo") == null:
		return {}
	var tokens := int(_cargo.get(id, int(unit.get("cargo", 0))))
	if tokens <= 0:
		return {}
	return {"id": id, "tokens": tokens, "wagon": true, "side": str(unit.get("side", ""))}


func can_use(unit: Dictionary, id: String) -> bool:
	if _source(id).is_empty():
		return false
	for row: Dictionary in _game.payment_sources(unit, 1, "combat"):
		if str(row.get("id", "")) == id:
			return true
	return false


## 返回能供 units 全部成员使用的来源与剩余 T；供 combat_supply.defense_options 枚举。
func available(units: Array, _include_organic: bool = true) -> Array:
	if units.is_empty():
		return []
	var candidates: Array = _game.payment_sources(units[0], 1, "combat")
	var result: Array = []
	for candidate: Dictionary in candidates:
		var id := str(candidate.get("id", ""))
		var reachable := true
		for unit: Dictionary in units:
			if not can_use(unit, id):
				reachable = false
				break
		if not reachable:
			continue
		var source := _source(id)
		if source.is_empty():
			continue
		result.append({"dumpId": id, "tokens": int(source.tokens)})
	return result


func spend(payments: Array, permitted: Callable) -> Dictionary:
	var debits: Dictionary = {}
	var totals: Dictionary = {}
	for entry: Variant in payments:
		if not entry is Dictionary:
			return Result.failure("supply_payment", "无法识别所选补给付款")
		var row: Dictionary = entry
		var id := str(row.get("dumpId", ""))
		var tokens := int(row.get("tokens", 0))
		if tokens <= 0:
			return Result.failure("supply_payment", "补给付款须为正整数 T")
		if not bool(permitted.call(row)):
			return Result.failure("supply_payment", "这枚单位无法使用该补给来源")
		var source := _source(id)
		if source.is_empty() or tokens > int(source.tokens) - int(totals.get(id, 0)):
			return Result.failure("supply_payment", "补给须来自可追溯的本方补给站或运输车，且 T 数足够")
		totals[id] = int(totals.get(id, 0)) + tokens
		debits[id] = int(totals[id])
	for id: String in debits:
		if _dumps.has(id):
			_dumps[id].tokens = int(_dumps[id].tokens) - int(debits[id])
		else:
			var unit: Dictionary = _game.state.units[id]
			_cargo[id] = int(_cargo.get(id, int(unit.get("cargo", 0)))) - int(debits[id])
	return Result.success({})


func commit() -> void:
	for id: String in _dumps:
		if _game.state.dumps.has(id):
			_game.state.dumps[id].tokens = int(_dumps[id].tokens)
	for id: String in _cargo:
		if _game.state.units.has(id):
			_game.state.units[id]["cargo"] = int(_cargo[id])