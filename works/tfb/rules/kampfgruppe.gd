extends RefCounted

## TFB §2.4e：轴心 Kampfgruppe（KG）标记。
## 只在本作品层处理状态与校验；单位资格看德军国籍与轮式/履带 MA。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")

const TYPE_PLACE := "place-kampfgruppe"
const TYPE_RECALL := "recall-kampfgruppe"
const TYPE_ROLL := "roll-kampfgruppe"
const TYPE_CLAIM := "claim-kampfgruppe"
const TYPE_SUPPLY := "place-kampfgruppe-supply"

## 标记装甲符号内印值：可容纳的装甲/战斗 RE 上限，另加一个连。
const MARKER_LIMIT := [
	["gollw", 2.0],
	["von sauc", 3.0],
	["von chol", 3.0],
	["vorman", 3.0],
]


static func initialize(state: Dictionary, setup: Dictionary) -> void:
	state["kgMarkers"] = {}
	state["kgReaction"] = {}
	var markers: Variant = setup.get("markers", {})
	if not markers is Dictionary:
		return
	var raw_names: Variant = (markers as Dictionary).get("kg_markers", [])
	if not raw_names is Array:
		return
	var names: Array = raw_names
	var placed := str((markers as Dictionary).get("kg_marker_hex", ""))
	var table := {}
	for raw_name: Variant in names:
		var name := str(raw_name).strip_edges()
		if name == "":
			continue
		var hex := placed if names.size() == 1 else ""
		table[name] = {"name": name, "hex": hex, "enteredTurn": 0}
	state["kgMarkers"] = table


static func markers(state: Dictionary) -> Dictionary:
	return state.get("kgMarkers", {}) if state.get("kgMarkers") is Dictionary else {}


static func has_markers(state: Dictionary) -> bool:
	return not markers(state).is_empty()


static func re_limit(marker_name: String) -> float:
	var key := marker_name.to_lower()
	for entry: Array in MARKER_LIMIT:
		if key.begins_with(str(entry[0])):
			return float(entry[1])
	return 3.0


static func _is_company(definition: Dictionary) -> bool:
	var kind := str(definition.get("type", ""))
	return kind == "Co" or kind.ends_with(" Co") or str(definition.get("sizeClass", "")) == "company"


## 必须是德军，且 Move Mode MA 为 Truck 或 Track。资料里移动面颜色记在 front.ma_color。
static func is_eligible(unit: Dictionary, definition: Dictionary) -> bool:
	if definition.is_empty():
		return false
	if str(unit.get("kind", "ground")) == "transport":
		return false
	var nation := str(definition.get("nation", ""))
	var name := str(definition.get("name", ""))
	if nation != "Ge" and not name.begins_with("Ge "):
		return false
	var mobility := str(unit.get("mobility", ""))
	var color := ""
	for face_key: String in ["front", "back"]:
		var face: Variant = definition.get(face_key)
		if face is Dictionary and str((face as Dictionary).get("ma_color", "")) != "":
			color = str((face as Dictionary).get("ma_color", ""))
			break
	if color == "":
		var move_face: Variant = definition.get("back")
		if move_face is Dictionary:
			color = str((move_face as Dictionary).get("ma_color", ""))
	if color != "":
		mobility = {"yellow": "track", "red": "track", "black": "wheel", "white": "leg"}.get(color, mobility)
	return mobility in ["wheel", "track"]


static func units_at(state: Dictionary, hex: String, defs: Dictionary) -> Array:
	var result: Array = []
	if hex == "":
		return result
	var units: Variant = state.get("units", {})
	if not units is Dictionary:
		return result
	for raw_id: Variant in (units as Dictionary):
		var unit: Variant = (units as Dictionary)[raw_id]
		if not unit is Dictionary:
			continue
		var piece: Dictionary = unit
		if str(piece.get("hex", "")) != hex or piece.get("active", true) == false:
			continue
		var definition: Dictionary = defs.get(str(piece.get("ref", "")), {})
		if is_eligible(piece, definition):
			result.append(piece)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", "")))
	return result


## 容量 = 装甲符号内数字 RE + 一个连（连的 RE 不占数字上限）。
static func capacity(units: Array, marker_name: String) -> Dictionary:
	var limit := re_limit(marker_name)
	var base_re := 0.0
	var total_re := 0.0
	var company_used := false
	var company_re := 0.0
	for raw: Variant in units:
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		var definition: Dictionary = piece.get("_definition", {}) if piece.get("_definition") is Dictionary else {}
		var re := UnitModel.re_of(piece)
		total_re += re
		if not company_used and (piece.get("_isCompany", false) == true or _is_company(definition)):
			company_used = true
			company_re = re
			continue
		base_re += re
	var ok := base_re <= limit + 0.0001
	return {"ok": ok, "limit": limit, "baseRe": base_re, "companyRe": company_re,
		"company": company_used, "totalRe": total_re}


## 传入带 `_definition` / `_isCompany` 标记的单位副本，避免重复查定义。
static func annotated(units: Array, defs: Dictionary) -> Array:
	var result: Array = []
	for raw: Variant in units:
		if not raw is Dictionary:
			continue
		var piece: Dictionary = (raw as Dictionary).duplicate(true)
		var definition: Dictionary = defs.get(str(piece.get("ref", "")), {})
		piece["_definition"] = definition
		piece["_isCompany"] = _is_company(definition)
		result.append(piece)
	return result


static func marker_at(state: Dictionary, hex: String) -> String:
	if hex == "":
		return ""
	for raw_name: Variant in markers(state):
		var marker: Variant = markers(state)[raw_name]
		if marker is Dictionary and str((marker as Dictionary).get("hex", "")) == hex:
			return str(raw_name)
	return ""


static func eligible_units_at(state: Dictionary, hex: String, defs: Dictionary) -> Array:
	return units_at(state, hex, defs)


static func place(state: Dictionary, side: String, marker_name: String, hex: String,
		defs: Dictionary, in_play: bool = true) -> Dictionary:
	if side != "axis":
		return Result.failure("tfb:kg-side", "只有轴心可以放置或收回战斗群标记")
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	if phase != Phase.MOVEMENT:
		return Result.failure("tfb:kg-phase", "战斗群标记只能在轴心移动阶段放置")
	var table := markers(state)
	if not table.has(marker_name):
		return Result.failure("tfb:kg-marker", "没有这枚战斗群标记：%s" % marker_name)
	var marker: Dictionary = table[marker_name]
	if str(marker.get("hex", "")) != "":
		return Result.failure("tfb:kg-placed", "这枚战斗群标记已经在盘上")
	if not in_play:
		return Result.failure("tfb:kg-hex", "请选择地图内的格")
	if marker_at(state, hex) != "":
		return Result.failure("tfb:kg-occupied", "该格已有另一枚战斗群标记")
	var units := annotated(units_at(state, hex, defs), defs)
	if units.is_empty():
		return Result.failure("tfb:kg-units", "该格没有德军轮式/履带单位")
	var cap := capacity(units, marker_name)
	if not bool(cap.ok):
		return Result.failure("tfb:kg-re",
			"该格超编：%.1f RE 超过上限 %.0f RE + 一个连" % [float(cap.baseRe), float(cap.limit)])
	marker["hex"] = hex
	marker["enteredTurn"] = int((state.get("cursor", {}) as Dictionary).get("turn", state.get("turn", 1)))
	table[marker_name] = marker
	state["kgMarkers"] = table
	return Result.success(state)


static func can_recall(state: Dictionary, side: String, marker_name: String) -> Dictionary:
	if side != "axis":
		return Result.failure("tfb:kg-side", "只有轴心可以放置或收回战斗群标记")
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	if phase != Phase.MOVEMENT:
		return Result.failure("tfb:kg-phase", "战斗群标记只能在轴心移动阶段收回")
	var table := markers(state)
	if not table.has(marker_name):
		return Result.failure("tfb:kg-marker", "没有这枚战斗群标记：%s" % marker_name)
	var marker: Dictionary = table[marker_name]
	if str(marker.get("hex", "")) == "":
		return Result.failure("tfb:kg-pool", "这枚战斗群标记已经在池中")
	var turn := int((state.get("cursor", {}) as Dictionary).get("turn", state.get("turn", 1)))
	if turn <= int(marker.get("enteredTurn", 0)):
		return Result.failure("tfb:kg-recall-turn", "标记只能在后续的轴心移动阶段收回")
	return Result.success(state)


static func recall(state: Dictionary, side: String, marker_name: String) -> Dictionary:
	var checked := can_recall(state, side, marker_name)
	if not checked.ok:
		return checked
	var table := markers(state)
	var marker: Dictionary = table[marker_name]
	marker["hex"] = ""
	table[marker_name] = marker
	state["kgMarkers"] = table
	return Result.success(state)


## 最后一名合格单位离开/被消灭时标记立即回池。
static func prune(state: Dictionary, defs: Dictionary) -> void:
	var table := markers(state)
	var changed := false
	for raw_name: Variant in table.keys():
		var marker: Variant = table[raw_name]
		if not marker is Dictionary:
			continue
		var piece: Dictionary = marker
		var hex := str(piece.get("hex", ""))
		if hex == "":
			continue
		if units_at(state, hex, defs).is_empty():
			piece["hex"] = ""
			table[raw_name] = piece
			changed = true
	if changed:
		state["kgMarkers"] = table


## 移动入格拒绝：留在唯一 KG 格的单位不能全部走空（最后一名合格单位不得离开）。
static func entry_refusal(state: Dictionary, unit: Dictionary, target_hex: String, defs: Dictionary) -> bool:
	var from := str(unit.get("hex", ""))
	if from == "" or from == target_hex or marker_at(state, from) == "":
		return false
	var definition: Dictionary = defs.get(str(unit.get("ref", "")), {})
	if not is_eligible(unit, definition):
		return false
	var remaining := 0
	var units: Variant = state.get("units", {})
	if units is Dictionary:
		for raw_id: Variant in (units as Dictionary):
			var other: Variant = (units as Dictionary)[raw_id]
			if not other is Dictionary or other == unit:
				continue
			var piece: Dictionary = other
			if str(piece.get("hex", "")) != from or piece.get("active", true) == false:
				continue
			if str(piece.get("id", "")) == str(unit.get("id", "")):
				continue
			if is_eligible(piece, defs.get(str(piece.get("ref", "")), {})):
				remaining += 1
	return remaining == 0


static func _current_window(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("kgReaction")
	if not raw is Dictionary:
		return {}
	var window: Dictionary = raw
	if str(window.get("key", "")) != Fuel.phase_key(state):
		return {}
	return window


static func roll_reaction(state: Dictionary, side: String) -> Dictionary:
	if side != "axis":
		return Result.failure("tfb:kg-side", "只有轴心掷战斗群反应骰")
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	if phase != Phase.REACTION:
		return Result.failure("tfb:kg-phase", "战斗群反应骰只在反应阶段掷")
	if has_markers(state) == false:
		return Result.failure("tfb:kg-none", "本剧本没有战斗群标记")
	if not _current_window(state).is_empty():
		return Result.failure("tfb:kg-rolled", "本反应阶段已经掷过战斗群骰")
	var rolled := Rng.roll_die(state.get("rng", {}) if state.get("rng") is Dictionary else {})
	if not rolled.ok:
		return rolled
	var die := int(rolled.value.value)
	state["rng"] = rolled.value.rng
	state["kgReaction"] = {"key": Fuel.phase_key(state), "die": die,
		"quota": int(floor(float(die) / 2.0)), "used": [], "acted": [], "unitIds": [],
		"supplyUsed": false}
	return Result.success(state)


static func _all_in_modes(units: Array) -> bool:
	for raw: Variant in units:
		if not raw is Dictionary:
			return false
		var piece: Dictionary = raw
		if str(piece.get("mode", "combat")) not in ["combat", "move"]:
			return false
		if piece.get("strategic", false) == true:
			return false
	return true


static func can_claim(state: Dictionary, side: String, marker_name: String, defs: Dictionary) -> Dictionary:
	if side != "axis":
		return Result.failure("tfb:kg-side", "只有轴心认领战斗群")
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	if phase != Phase.REACTION:
		return Result.failure("tfb:kg-phase", "战斗群只能在反应阶段认领")
	var window := _current_window(state)
	if window.is_empty():
		return Result.failure("tfb:kg-not-rolled", "先掷战斗群反应骰")
	var table := markers(state)
	if not table.has(marker_name):
		return Result.failure("tfb:kg-marker", "没有这枚战斗群标记：%s" % marker_name)
	var marker: Dictionary = table[marker_name]
	var hex := str(marker.get("hex", ""))
	if hex == "":
		return Result.failure("tfb:kg-pool", "这枚战斗群标记在池中")
	var used: Array = window.get("used", []) if window.get("used") is Array else []
	if used.has(marker_name):
		return Result.failure("tfb:kg-claimed", "这枚战斗群本反应阶段已经认领过")
	if used.size() >= int(window.get("quota", 0)):
		return Result.failure("tfb:kg-quota", "本反应阶段可行动的战斗群已用完")
	var units := units_at(state, hex, defs)
	if units.is_empty():
		return Result.failure("tfb:kg-units", "该格没有合格的德军轮式/履带单位")
	if not _all_in_modes(units):
		return Result.failure("tfb:kg-modes", "战斗群所有单位须处于战斗或移动模式")
	return Result.success(state)


static func claim(state: Dictionary, side: String, marker_name: String, defs: Dictionary) -> Dictionary:
	var checked := can_claim(state, side, marker_name, defs)
	if not checked.ok:
		return checked
	var window: Dictionary = _current_window(state)
	var marker: Dictionary = markers(state)[marker_name]
	var hex := str(marker.get("hex", ""))
	var units := units_at(state, hex, defs)
	var unit_ids: Array = []
	var key := Fuel.phase_key(state)
	for raw: Variant in units:
		var piece: Dictionary = raw
		piece["released"] = true
		piece["fueled"] = true
		piece["fueledPhase"] = key
		unit_ids.append(str(piece.get("id", "")))
	var used: Array = window.get("used", []) if window.get("used") is Array else []
	used.append(marker_name)
	window["used"] = used
	var claimed_units: Dictionary = window.get("claimedUnits", {}) if window.get("claimedUnits") is Dictionary else {}
	claimed_units[marker_name] = unit_ids
	window["claimedUnits"] = claimed_units
	state["kgReaction"] = window
	return Result.success(state)


static func mark_acted(state: Dictionary, unit_ids: Array) -> void:
	if unit_ids.is_empty():
		return
	var window := _current_window(state)
	if window.is_empty():
		return
	var claimed_units: Dictionary = window.get("claimedUnits", {}) if window.get("claimedUnits") is Dictionary else {}
	var acted: Array = window.get("acted", []) if window.get("acted") is Array else []
	for raw_name: Variant in claimed_units.keys():
		var ids: Variant = claimed_units[raw_name]
		if not ids is Array:
			continue
		var hit := false
		for raw_id: Variant in (ids as Array):
			if unit_ids.has(str(raw_id)):
				hit = true
				break
		if hit and not acted.has(str(raw_name)):
			acted.append(str(raw_name))
	window["acted"] = acted
	state["kgReaction"] = window


static func can_supply(state: Dictionary, side: String, defs: Dictionary, marker_name: String = "") -> Dictionary:
	if side != "axis":
		return Result.failure("tfb:kg-side", "只有轴心放置战斗群补给")
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	if phase != Phase.REACTION:
		return Result.failure("tfb:kg-phase", "战斗群 2T 只在反应阶段放置")
	var window := _current_window(state)
	if window.is_empty():
		return Result.failure("tfb:kg-not-rolled", "先掷战斗群反应骰")
	if window.get("supplyUsed", false) == true:
		return Result.failure("tfb:kg-supply-used", "本反应阶段的 2T 已经放置")
	var acted: Array = window.get("acted", []) if window.get("acted") is Array else []
	if acted.is_empty():
		return Result.failure("tfb:kg-not-acted", "本反应阶段还没有实际移动或突袭的战斗群")
	if marker_name != "" and not acted.has(marker_name):
		return Result.failure("tfb:kg-not-acted", "该战斗群本反应阶段没有实际移动或突袭")
	return Result.success(state)


static func supply(state: Dictionary, side: String, defs: Dictionary, marker_name: String = "") -> Dictionary:
	var checked := can_supply(state, side, defs, marker_name)
	if not checked.ok:
		return checked
	var window := _current_window(state)
	var acted: Array = window.get("acted", []) if window.get("acted") is Array else []
	var chosen := marker_name if marker_name != "" else str(acted[0])
	var marker: Variant = markers(state).get(chosen, {})
	if not marker is Dictionary or str((marker as Dictionary).get("hex", "")) == "":
		return Result.failure("tfb:kg-marker", "用于补给的战斗群标记不在盘上")
	var hex := str((marker as Dictionary).get("hex", ""))
	var dump_id := Board.dump_id(side, hex)
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var dump: Dictionary = dumps.get(dump_id, {"side": side, "location": "hex", "hex": hex, "tokens": 0})
	dump["tokens"] = int(dump.get("tokens", 0)) + 2
	dumps[dump_id] = dump
	state["dumps"] = dumps
	window["supplyUsed"] = true
	window["supplyMarker"] = chosen
	window["supplyHex"] = hex
	state["kgReaction"] = window
	return Result.success(state)


static func status(state: Dictionary) -> Dictionary:
	var table := markers(state)
	var rows: Array = []
	for raw_name: Variant in table.keys():
		var marker: Variant = table[raw_name]
		if not marker is Dictionary:
			continue
		var piece: Dictionary = marker
		rows.append({"name": str(piece.get("name", raw_name)), "hex": str(piece.get("hex", "")),
			"enteredTurn": int(piece.get("enteredTurn", 0)), "limit": re_limit(str(raw_name))})
	return {"markers": rows, "reaction": _current_window(state).duplicate(true)}