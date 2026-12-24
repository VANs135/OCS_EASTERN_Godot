extends RefCounted

## 条款：§4.2（通规可选规则）
## 通规可选规则 4.2 Jansen 整编队加油：判定与阶段戳记（作品/剧本中立）。
## 原文：多单位编队可在本方移动阶段（不含反应/进击阶段）以仅 1T 给整编队加油并移动；
##  ① 拟动单位不得起始、移动或终止在任何敌方单位（含空军基地、补给站、运输点等）相邻格；
##  ② 参与单位只能处于战斗模式；道路移动每格至少 1 MP（天气照算）；
##  ③ 编队内不强制全用 Jansen，未覆盖的单位可改走 12.5c 单枚法。
## 本模块只负责开关、窗口、成员、邻敌与戳记；付款与落盘由各运行的命令入口完成。

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const RULE_CODE := "4.2"
const OPTION_KEY := "jansenFuel"
const COST_TOKENS := 1
const COST_MP_FLOOR := 1.0


## 通规选项 jansenFuel 优先；旧对局/夹具的 optionalRules=["4.2"] 保持兼容。
static func enabled(state: Dictionary) -> bool:
	if SeriesRules.options_from_state(state).get(OPTION_KEY, false) == true:
		return true
	var legacy: Variant = state.get("optionalRules", [])
	return legacy is Array and (legacy as Array).has(RULE_CODE)


## 仅在本方移动阶段、且不处于移动段支线时开放（不含反应/进击阶段）。
static func window_open(state: Dictionary, side: String) -> bool:
	var kind := str(state.get("kind", ""))
	if kind != "" and kind not in ["playing", "campaign"]:
		return false
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return false
	var segment := str(state.get("movementSegment", ""))
	return segment == "" or segment == "movement"


## 状态里可能把地面算子放在 `opening.units`（战役族）或直接 `units`（对局族）。
static func units_of(state: Dictionary) -> Dictionary:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary and not (nested as Dictionary).is_empty():
			return nested
	var direct: Variant = state.get("units")
	return direct if direct is Dictionary else {}


static func _unit_containers(state: Dictionary) -> Array:
	var out: Array = []
	var direct: Variant = state.get("units")
	if direct is Dictionary:
		out.append(direct)
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary:
			out.append(nested)
	return out


## 编队里在图上的战斗模式单位（第二条：移动面单位留给 12.5c 单枚法）。
static func recipients_of(state: Dictionary, side: String, formation: String) -> Array:
	var result: Array = []
	var units := units_of(state)
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var id := str(raw_id)
		var unit: Dictionary = units[raw_id]
		if unit.get("combat") != true or str(unit.get("side", "")) != side \
				or str(unit.get("formation", "")) != formation:
			continue
		if str(unit.get("hex", "")) == "":
			continue
		if unit.get("moveMode") == true or str(unit.get("mode", "")) == "move":
			continue
		result.append(id)
	result.sort()
	return result


static func airbase_rows(state: Dictionary) -> Array:
	var rows: Array = []
	var opening: Variant = state.get("opening")
	var dict_sources: Array = [state.get("openingAirbases")]
	if opening is Dictionary:
		dict_sources.append((opening as Dictionary).get("airBases"))
		dict_sources.append((opening as Dictionary).get("openingAirbases"))
	for source: Variant in dict_sources:
		if source is Dictionary:
			for raw_hex: Variant in (source as Dictionary):
				var row: Variant = (source as Dictionary)[raw_hex]
				if row is Dictionary:
					var copy: Dictionary = (row as Dictionary).duplicate(true)
					if str(copy.get("hex", "")) == "":
						copy["hex"] = str(raw_hex)
					rows.append(copy)
	for source: Variant in [state.get("airBases"), opening.get("airBases") if opening is Dictionary else null]:
		if not source is Array:
			continue
		for row: Variant in (source as Array):
			if row is Dictionary and str((row as Dictionary).get("hex", "")) != "":
				rows.append(row)
	return rows


## 敌方任何单位（含地面/空军、空军基地、补给站、运输点）所在格。
static func enemy_presence(state: Dictionary, side: String) -> Dictionary:
	var hexes := {}
	for raw_container: Variant in _unit_containers(state):
		var container: Dictionary = raw_container
		for raw_id: Variant in container:
			if not container[raw_id] is Dictionary:
				continue
			var unit: Dictionary = container[raw_id]
			if str(unit.get("side", "")) == side:
				continue
			var hex := str(unit.get("hex", ""))
			if hex != "":
				hexes[hex] = true
	var aircraft: Variant = state.get("aircraft")
	if aircraft is Dictionary:
		for raw_id: Variant in (aircraft as Dictionary):
			if not (aircraft as Dictionary)[raw_id] is Dictionary:
				continue
			var plane: Dictionary = (aircraft as Dictionary)[raw_id]
			if str(plane.get("side", "")) == side or plane.get("active", true) == false:
				continue
			var hex := str(plane.get("hex", ""))
			if hex != "":
				hexes[hex] = true
	# 具象补给站：对局族 `dumps`（id → 行，可为 map 或 off-map）；战役族 `supplyDumps`（方 → 格 → T）。
	var dumps: Variant = state.get("dumps")
	if dumps is Dictionary:
		for raw_key: Variant in (dumps as Dictionary):
			var key := str(raw_key)
			var row: Variant = (dumps as Dictionary)[raw_key]
			if not row is Dictionary:
				continue
			var dump: Dictionary = row
			if str(dump.get("side", "")) == side:
				continue
			var location := str(dump.get("location", "hex"))
			if location not in ["", "hex", "on-map"]:
				continue
			if dump.has("tokens") and int(dump.get("tokens", 0)) <= 0:
				continue
			var hex := str(dump.get("hex", ""))
			if hex == "":
				var parts := key.split(":")
				if parts.size() >= 3 and parts[1] == "hex":
					hex = parts[2]
			if hex != "":
				hexes[hex] = true
	var supply_dumps: Variant = state.get("supplyDumps")
	if supply_dumps is Dictionary:
		for raw_owner: Variant in (supply_dumps as Dictionary):
			if str(raw_owner) == side:
				continue
			var by_hex: Variant = (supply_dumps as Dictionary)[raw_owner]
			if not by_hex is Dictionary:
				continue
			for raw_hex: Variant in (by_hex as Dictionary):
				if int((by_hex as Dictionary)[raw_hex]) > 0:
					hexes[str(raw_hex)] = true
	for row: Dictionary in airbase_rows(state):
		if str(row.get("side", "")) != side and str(row.get("hex", "")) != "":
			hexes[str(row.hex)] = true
	return hexes


static func _neighbors_of(context: Dictionary, hex: String) -> Array:
	var raw: Variant = context.get("neighbors")
	if raw is Dictionary:
		return (raw as Dictionary).get(hex, [])
	var board: Variant = context.get("board")
	if board is Dictionary:
		var board_neighbors: Variant = (board as Dictionary).get("neighbors")
		if board_neighbors is Dictionary:
			return (board_neighbors as Dictionary).get(hex, [])
	var view: Variant = context.get("view")
	var graph: Variant = (view as Dictionary).get("mapGraph") if view is Dictionary else null
	var map_graph: Variant = context.get("mapGraph")
	if graph is Dictionary:
		var neighbors: Variant = (graph as Dictionary).get("neighbors")
		if neighbors is Dictionary:
			return (neighbors as Dictionary).get(hex, [])
	if map_graph is Dictionary:
		var neighbors: Variant = (map_graph as Dictionary).get("neighbors")
		if neighbors is Dictionary:
			return (neighbors as Dictionary).get(hex, [])
	return []


## 该格是否与敌方任何单位相邻（第一条）。context 可为棋盘（含 neighbors）或地图数据。
static func adjacent(state: Dictionary, side: String, hex: String, context: Dictionary) -> bool:
	if hex == "":
		return false
	var presence := enemy_presence(state, side)
	if presence.is_empty():
		return false
	for raw_near: Variant in _neighbors_of(context, hex):
		if presence.has(str(raw_near)):
			return true
	return false


## 买油前统一校验：开关、窗口、编队、战斗模式、邻敌筛选。
## 原文允许编队内混用：邻敌/移动面成员不纳入本次加油，其余安全成员照常可付 1T。
## 返回 {"ok": true, "members": [...]} 或 {"ok": false, "reason", "errorCode", "message"}。
static func validate(state: Dictionary, side: String, formation: String, context: Dictionary) -> Dictionary:
	if not enabled(state):
		return {"ok": false, "reason": "disabled", "errorCode": "optional_4_2_disabled",
			"message": "Jansen 整编队加油是可选规则，请先在选剧本页启用"}
	if not window_open(state, side):
		return {"ok": false, "reason": "window", "errorCode": "jansen_window",
			"message": "Jansen 加油只在本方移动阶段可用"}
	if formation.is_empty():
		return {"ok": false, "reason": "formation", "errorCode": "fuel_formation", "message": "请选择编队"}
	var members := recipients_of(state, side, formation)
	if members.is_empty():
		return {"ok": false, "reason": "formation", "errorCode": "fuel_formation_members",
			"message": "该编队没有在图上的战斗模式单位"}
	if active_for(state, side, formation):
		return {"ok": false, "reason": "active", "errorCode": "jansen_active",
			"message": "该编队本阶段已按 4.2 加过油"}
	var units := units_of(state)
	var safe_members: Array = []
	for raw_id: Variant in members:
		var unit: Dictionary = units[str(raw_id)]
		if not adjacent(state, side, str(unit.get("hex", "")), context):
			safe_members.append(str(raw_id))
	if safe_members.is_empty():
		return {"ok": false, "reason": "enemy_adjacent", "errorCode": "jansen_enemy_adjacent",
			"message": "4.2 要求参与单位起始时不与任何敌方单位相邻"}
	return {"ok": true, "members": safe_members}


## 记一笔"这些单位本阶段按 4.2 加过油"，供移动层逐格复检；旧阶段记录同时清掉。
static func mark(state: Dictionary, side: String, formation: String, unit_ids: Array) -> void:
	var rows: Array = []
	var now := stamp(state)
	for raw_row: Variant in state.get("jansenFuel", []):
		if raw_row is Dictionary and _same_stamp((raw_row as Dictionary).get("stamp", {}), now):
			rows.append((raw_row as Dictionary).duplicate(true))
	var units := {}
	for raw_id: Variant in unit_ids:
		units[str(raw_id)] = true
	rows.append({"side": side, "formation": formation, "stamp": now, "units": units})
	state["jansenFuel"] = rows


static func _as_int(value: Variant) -> int:
	if value is int or value is float:
		return int(value)
	if value is String and (value as String).is_valid_int():
		return int(value)
	return 0


static func stamp(state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	var turn_v: Variant = cursor.get("turn", null)
	if turn_v == null:
		turn_v = state.get("turn", 0)
	return {"turn": _as_int(turn_v),
		"phasing": str(cursor.get("phasing", "")), "phase": str(cursor.get("phase", ""))}


static func active_for(state: Dictionary, side: String, formation: String) -> bool:
	var now := stamp(state)
	var rows: Variant = state.get("jansenFuel", [])
	if not rows is Array:
		return false
	for raw_row: Variant in (rows as Array):
		if not raw_row is Dictionary:
			continue
		var record: Dictionary = raw_row
		if str(record.get("side", "")) != side or str(record.get("formation", "")) != formation:
			continue
		if _same_stamp(record.get("stamp", {}), now):
			return true
	return false


## 该单位本阶段是否按 4.2 加过油（移动层据此加邻敌与 1 MP 限制）。
static func fueled_for(state: Dictionary, unit_id: String) -> bool:
	if unit_id == "":
		return false
	var now := stamp(state)
	var rows: Variant = state.get("jansenFuel", [])
	if not rows is Array:
		return false
	for raw_row: Variant in (rows as Array):
		if not raw_row is Dictionary:
			continue
		var record: Dictionary = raw_row
		if not _same_stamp(record.get("stamp", {}), now):
			continue
		var units: Variant = record.get("units", {})
		if units is Dictionary and (units as Dictionary).has(unit_id):
			return true
	return false


static func _same_stamp(left: Variant, right: Variant) -> bool:
	if not left is Dictionary or not right is Dictionary:
		return false
	var a: Dictionary = left
	var b: Dictionary = right
	return _as_int(a.get("turn", 0)) == _as_int(b.get("turn", 0)) \
		and str(a.get("phasing", "")) == str(b.get("phasing", "")) \
		and str(a.get("phase", "")) == str(b.get("phase", ""))