extends RefCounted

## OCS v4.3 §2.2、§15.1、§15.2B — 整备的容量、费用和 ZOC 判定委托通规。
## 本切片只做“激活”，不处理减员恢复、转场或任务；整备费用从空军基地格的补给站支取。

const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const Result := preload("res://scripts/core/result.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")


static func base_at(state: Dictionary, side: String, hex: String) -> Dictionary:
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("side", "")) == side and str(base.get("hex", "")) == hex \
				and _capacity(base) > 0:
			return base
	return {}


static func _book(state: Dictionary) -> Dictionary:
	var book: Variant = state.get("airRefit")
	if book is Dictionary:
		return book
	return {"paid": {}, "counts": {}, "ids": []}


static func refit_count(state: Dictionary, hex: String) -> int:
	return int((_book(state).get("counts", {}) as Dictionary).get(hex, 0))


static func paid(state: Dictionary, hex: String) -> bool:
	return (_book(state).get("paid", {}) as Dictionary).has(hex)


static func _capacity(base: Dictionary) -> int:
	var level := int(base.get("level", 0))
	var is_airstrip := base.has("strip")
	if level <= 0 and not is_airstrip:
		return 0
	return Airbase.refit_capacity(level, is_airstrip)


static func _cost(state: Dictionary, hex: String) -> int:
	return Airbase.refit_cost() if Airbase.refit_once_per_phase(paid(state, hex)) else 0


## 同格本方战斗单位抵消敌方 ZOC；只有敌方 ZOC 落在空军基地格且本格没有本方战斗单位时才封锁。
static func blocked(state: Dictionary, side: String, hex: String, data: Dictionary) -> bool:
	var units: Dictionary = state.get("units", {})
	var zoc: Array = SupplyPosition.enemy_zoc(units, side, data)
	if not zoc.has(hex):
		return false
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) == side and unit.get("combat") == true \
				and str(unit.get("hex", "")) == hex:
			return false
	return true


static func pending_aircraft(state: Dictionary, side: String, hex: String) -> Array:
	var ids: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		var location: Dictionary = piece.get("location", {})
		if str(location.get("kind", "")) != "hex" or str(location.get("hex", "")) != hex:
			continue
		if piece.get("active") == true:
			continue
		ids.append(str(piece.get("id", "")))
	return ids


## 侧栏候选：每个可整备空军基地一行一架，首架带 1T（已付过的空军基地不带）。
static func base_options(state: Dictionary, side: String, data: Dictionary) -> Array:
	var options: Array = []
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("side", "")) != side:
			continue
		var hex := str(base.get("hex", ""))
		var capacity := _capacity(base)
		if capacity == 0 or not Airbase.refit_zoc_ok(blocked(state, side, hex, data)):
			continue
		var used := refit_count(state, hex)
		if used >= capacity:
			continue
		for id: String in pending_aircraft(state, side, hex):
			options.append({"hex": hex, "level": int(base.get("level", 0)), "paid": paid(state, hex),
				"cost": _cost(state, hex), "capacity": capacity, "used": used, "id": id})
	return options


static func apply(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing":
		return Result.failure("match_not_started", "请先开始对局")
	if str(state.get("cursor", {}).get("phase", "")) != "aircraft-refit":
		return Result.failure("air_refit_phase", "当前不是飞机整备阶段")
	if str(state.get("cursor", {}).get("phasing", "")) != side:
		return Result.failure("air_refit_actor", "只能整备本方飞机")
	var hex := str(action.get("hex", ""))
	var base := base_at(state, side, hex)
	if base.is_empty():
		return Result.failure("air_refit_base", "请选择本方空军基地")
	if not Airbase.refit_zoc_ok(blocked(state, side, hex, data)):
		return Result.failure("air_refit_zoc", "空军基地处于未被抵消的敌方 ZOC，不能整备")
	if refit_count(state, hex) >= _capacity(base):
		return Result.failure("air_refit_capacity", "该空军基地本阶段整备名额已满")
	var id := str(action.get("id", ""))
	var aircraft: Dictionary = {}
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("id", "")) == id:
			aircraft = piece
			break
	if aircraft.is_empty() or str(aircraft.get("side", "")) != side \
			or str(aircraft.get("kind", "")) != "aircraft":
		return Result.failure("invalid_aircraft", "请选择本方待整备飞机")
	var location: Dictionary = aircraft.get("location", {})
	if str(location.get("kind", "")) != "hex" or str(location.get("hex", "")) != hex:
		return Result.failure("air_refit_location", "飞机不在该空军基地")
	if aircraft.get("active") == true:
		return Result.failure("air_refit_active", "该飞机已经处于 Active")
	var dumps: Dictionary = state.get("dumps", {})
	var book := _book(state)
	var cost := _cost(state, hex)
	if cost > 0:
		var dump_key := "%s:hex:%s" % [side, hex]
		var dump: Dictionary = dumps.get(dump_key, {})
		if dump.is_empty() or int(dump.get("tokens", 0)) < cost:
			return Result.failure("air_refit_supply", "空军基地格没有 %dT 可支付整备费用" % cost)
		var paid_dump := dump.duplicate(true)
		paid_dump["tokens"] = int(dump.get("tokens", 0)) - cost
		dumps[dump_key] = paid_dump
		state["dumps"] = dumps
		var paid_map: Dictionary = book.get("paid", {})
		paid_map[hex] = true
		book["paid"] = paid_map
	aircraft["active"] = true
	var counts: Dictionary = book.get("counts", {})
	counts[hex] = int(counts.get(hex, 0)) + 1
	book["counts"] = counts
	var ids: Array = book.get("ids", [])
	ids.append(id)
	book["ids"] = ids
	state["airRefit"] = book
	return Result.success(state)
