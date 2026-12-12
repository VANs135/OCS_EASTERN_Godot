extends RefCounted

## TTW 4.2 Jansen Fueling Rule（4.0 可选规则，需先 `enable-campaign-optional-rule` 打开 "4.2"）。
##
## 原文：多单位编队（MUF）可在本方**移动阶段**（不含反应/进击阶段）以**仅 1T** 给整编队加油并移动；
## 限制三条：
##  1. 拟动单位不得起始、移动或终止在任何敌方单位的相邻格（含空军基地、补给点、运输点等）；
##  2. 参与单位只能处于战斗模式；道路移动每格至少 1 MP（天气照算），道路仍否掉格内其他地形；
##  3. 编队内不强制全用 Jansen——需要油而又不满足上面两条的单枚，可改走 12.5c 单枚法。
##
## 本模块只放判定与戳记：可选开关、窗口、编队成员、敌情相邻、以及"本阶段按 Jansen 加过油"的记录。
## 付款由两个家族各自完成（01–07/09 走 `campaign_fuel.gd`，08 走 `fuel.gd`）。
## 戳记按 turn+phasing+phase 比对，阶段一换就自然失效，不需要额外的清理调用。

const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")

## 整编队 1T（不是 12.5c 的 4T 批量油）。
const COST_TOKENS := 1
## 4.2 第二条：道路移动每格至少 1 MP（普通道路是 1/2 MP）。
const COST_MP_FLOOR := 1.0


static func enabled(state: Dictionary) -> bool:
	return OptionalRules.enabled(state, OptionalRules.JANSEN)


## 只在本方移动阶段、且不处在突破/轰炸等移动段支线时可用（不含反应/进击）。
static func window_open(state: Dictionary, side: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return false
	var segment := str(state.get("movementSegment", ""))
	return segment == "" or segment == "movement"


## 两个家族的算子存放位置不同：战役剧本在 `opening.units`，08 在 `units`。
static func units_of(state: Dictionary) -> Dictionary:
	var opening: Variant = state.get("opening")
	if opening is Dictionary:
		var nested: Variant = (opening as Dictionary).get("units")
		if nested is Dictionary and not (nested as Dictionary).is_empty():
			return nested
	var direct: Variant = state.get("units")
	return direct if direct is Dictionary else {}


## 编队里在图上的战斗单位（战斗模式才是 4.2 的对象）。
static func recipients_of(state: Dictionary, side: String, formation: String) -> Array:
	var result := []
	var units := units_of(state)
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("combat") != true or str(unit.get("side", "")) != side \
				or str(unit.get("formation", "")) != formation:
			continue
		if str(unit.get("hex", "")) == "":
			continue
		# 4.2 第二条：只有战斗模式的单位参与；移动面单位留给 12.5c 单枚法。
		if unit.get("moveMode") == true:
			continue
		result.append(id)
	result.sort()
	return result


## 敌情格：敌方任何单位（战斗/非战斗、HQ、运输队）+ 具象补给站 + 空军基地。
static func enemy_presence(state: Dictionary, side: String) -> Dictionary:
	var hexes := {}
	var units := units_of(state)
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			hexes[hex] = true
	# 08 的 `dumps` 是 id → {side, hex?}（id 形如 "side:hex:HHMM"）；战役的 `supplyDumps` 是 side → hex → T。
	var dumps: Variant = state.get("dumps")
	if dumps is Dictionary:
		for key: String in (dumps as Dictionary):
			var row: Variant = (dumps as Dictionary)[key]
			if not row is Dictionary:
				continue
			var dump: Dictionary = row
			if str(dump.get("side", "")) == side or str(dump.get("location", "on-map")) != "on-map":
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
		for owner: String in (supply_dumps as Dictionary):
			if owner == side:
				continue
			var by_hex: Variant = (supply_dumps as Dictionary)[owner]
			if not by_hex is Dictionary:
				continue
			for hex: String in (by_hex as Dictionary):
				if int((by_hex as Dictionary)[hex]) > 0:
					hexes[hex] = true
	var airbases := airbase_rows(state)
	for row: Dictionary in airbases:
		if str(row.get("side", "")) != side and str(row.get("hex", "")) != "":
			hexes[str(row.hex)] = true
	return hexes


static func airbase_rows(state: Dictionary) -> Array:
	var rows := []
	for source: Variant in [state.get("airBases"), state.get("opening", {}).get("airBases")]:
		if not source is Array:
			continue
		for row: Variant in (source as Array):
			if row is Dictionary and str((row as Dictionary).get("hex", "")) != "":
				rows.append(row)
	return rows


## 该格是否"与敌方任何单位相邻"（4.2 第一条）。
static func adjacent(state: Dictionary, side: String, hex: String, data: Dictionary) -> bool:
	if hex == "":
		return false
	var presence := enemy_presence(state, side)
	if presence.is_empty():
		return false
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	for near: String in neighbors.get(hex, []):
		if presence.has(near):
			return true
	return false


## 买油前的统一校验：开关、窗口、编队、战斗模式、邻敌。
## 返回 {"ok": true, "members": [...]} 或 {"ok": false, "errorCode", "message"}。
static func validate(state: Dictionary, side: String, formation: String, data: Dictionary) -> Dictionary:
	if not enabled(state):
		return {"ok": false, "errorCode": "optional_4_2_disabled", "message": "TTW 4.2 是可选规则，请先在增援段启用"}
	if not window_open(state, side):
		return {"ok": false, "errorCode": "jansen_window", "message": "Jansen 加油只在本方移动阶段可用"}
	if formation.is_empty():
		return {"ok": false, "errorCode": "fuel_formation", "message": "请选择编队"}
	var members := recipients_of(state, side, formation)
	if members.is_empty():
		return {"ok": false, "errorCode": "fuel_formation_members", "message": "该编队没有在图上的战斗模式单位"}
	if active_for(state, side, formation):
		return {"ok": false, "errorCode": "jansen_active", "message": "该编队本阶段已按 4.2 加过油"}
	var units := units_of(state)
	for id: String in members:
		var unit: Dictionary = units[id]
		if adjacent(state, side, str(unit.get("hex", "")), data):
			return {"ok": false, "errorCode": "jansen_enemy_adjacent",
				"message": "4.2 要求参与单位不与任何敌方单位相邻（含空军基地、补给点、运输点）"}
	return {"ok": true, "members": members}


## 记一笔"这些单位本阶段按 4.2 加过油"，供移动层逐格复检。
static func mark(state: Dictionary, side: String, formation: String, unit_ids: Array) -> void:
	var rows: Array = (state.get("jansenFuel", []) as Array).duplicate()
	var units := {}
	for id: String in unit_ids:
		units[id] = true
	rows.append({"side": side, "formation": formation, "stamp": stamp(state), "units": units})
	state["jansenFuel"] = rows


static func stamp(state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	return {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", ""))}


static func active_for(state: Dictionary, side: String, formation: String) -> bool:
	var now := stamp(state)
	for row: Variant in state.get("jansenFuel", []):
		if not row is Dictionary:
			continue
		var record: Dictionary = row
		if str(record.get("side", "")) != side or str(record.get("formation", "")) != formation:
			continue
		if _same_stamp(record.get("stamp", {}), now):
			return true
	return false


## 该单位本阶段是否按 4.2 加过油（移动层据此加邻敌与 1 MP 限制）。
static func fueled_for(state: Dictionary, unit_id: String) -> bool:
	var now := stamp(state)
	for row: Variant in state.get("jansenFuel", []):
		if not row is Dictionary:
			continue
		var record: Dictionary = row
		if not _same_stamp(record.get("stamp", {}), now):
			continue
		if (record.get("units", {}) as Dictionary).has(unit_id):
			return true
	return false


static func _same_stamp(left: Variant, right: Variant) -> bool:
	if not left is Dictionary or not right is Dictionary:
		return false
	var a: Dictionary = left
	var b: Dictionary = right
	return int(a.get("turn", 0)) == int(b.get("turn", 0)) \
		and str(a.get("phasing", "")) == str(b.get("phasing", "")) \
		and str(a.get("phase", "")) == str(b.get("phase", ""))