extends RefCounted

## 条款：无（通规盘面契约层服务 §12.1/§12.2、§13.2、§14.2、§15.0 等需要读盘面的条款）
## L1 允许读盘面的地方只走这里：state 的键名与元素形状在这一处固定，
## 作品层按此形状供数；作品自己的私有键不进本模块。

## 顶层必备键。只列 L1 真正读过、并已有实现的那些；其余算作品私有。
const CURSOR_KEYS := ["turn", "phasing", "phase"]
## units 有两种合法形状：Array[unit] 或 Dictionary[id -> unit]（TTW 存档是后者）。
const REQUIRED := {
	"dumps": "dictionary",
	"cursor": "dictionary",
}
## 缺省可为空的键：扩展作品可以不带，带上就得是数组。
const OPTIONAL := {
	"airBases": "array",
	"airHistory": "array",
	"weather": "dictionary",
}

## 盘面键：补给站 id 的规范形状 `<side>:<location>`，地图格用 `hex`，图外点用 `off-map:<name>`。
const DUMP_LOCATION_ON_MAP := "on-map"


## 格号坐标距离：`<col>.<row>` 平顶偶列六角格；任一格号无效返回 999。
## 作品盘面若格号同形，直接委托本函数，不再自带一份算距副本。
static func distance(a: String, b: String) -> int:
	var first := a.split(".")
	var last := b.split(".")
	if first.size() != 2 or last.size() != 2 or not first[0].is_valid_int() or not first[1].is_valid_int() \
			or not last[0].is_valid_int() or not last[1].is_valid_int():
		return 999
	var af := {"col": int(first[0]), "row": int(first[1])}
	var bf := {"col": int(last[0]), "row": int(last[1])}
	var q := int(af.col) - int(bf.col)
	var r := int(af.row) - floori(float(af.col - 1) / 2.0) - int(bf.row) + floori(float(bf.col - 1) / 2.0)
	return maxi(absi(q), maxi(absi(r), absi(q + r)))


static func cursor_of(state: Dictionary) -> Dictionary:
	var cursor: Variant = state.get("cursor")
	if not cursor is Dictionary:
		return {}
	return {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", ""))}


## 阶段戳：与游标同形，用于判定「本阶段已卸载」。
static func stamp_of(cursor: Dictionary) -> Dictionary:
	return {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", ""))}


## 全部补给站（id → 条目）。
static func dumps(state: Dictionary) -> Dictionary:
	var value: Variant = state.get("dumps")
	return value if value is Dictionary else {}


static func dump_id(side: String, hex: String) -> String:
	return "%s:hex:%s" % [side, hex]


static func dump_id_off_map(side: String, name: String) -> String:
	return "%s:%s" % [side, "off-map:" + name]


## 拆 id：{side, location, hex}；形状不合返回空字典。
static func dump_parts(id: String) -> Dictionary:
	var parts := id.split(":")
	if parts.size() < 2:
		return {}
	if parts.size() == 3 and parts[1] == "hex":
		return {"side": parts[0], "location": "hex", "hex": parts[2]}
	if parts.size() == 3 and parts[1] == "off-map":
		return {"side": parts[0], "location": "off-map", "hex": parts[2]}
	return {}


static func dump_at(state: Dictionary, side: String, hex: String) -> Dictionary:
	var entry: Variant = dumps(state).get(dump_id(side, hex))
	return entry if entry is Dictionary else {}


## units 的行视图：Array 原样返回，Dictionary 取 values。
static func unit_rows(state: Dictionary) -> Array:
	var value: Variant = state.get("units")
	if value is Array:
		return value
	if value is Dictionary:
		return (value as Dictionary).values()
	return []


static func units(state: Dictionary) -> Array:
	return unit_rows(state)


## 按 id 取单位：Dictionary 形状直接取键，Array 形状逐条比 id。
static func unit_by_id(state: Dictionary, id: String) -> Dictionary:
	var value: Variant = state.get("units")
	if value is Dictionary:
		var entry: Variant = (value as Dictionary).get(id)
		return entry if entry is Dictionary else {}
	for unit: Variant in unit_rows(state):
		if unit is Dictionary and str((unit as Dictionary).get("id", "")) == id:
			return unit
	return {}


static func units_of(state: Dictionary, side: String) -> Array:
	var out: Array = []
	for unit: Variant in units(state):
		if unit is Dictionary and str(unit.get("side", "")) == side:
			out.append(unit)
	return out


## 同格同方单位；hex 走字符串比对，不做几何换算。
static func units_at(state: Dictionary, side: String, hex: String) -> Array:
	var out: Array = []
	for unit: Variant in units_of(state, side):
		if str(unit.get("hex", "")) == hex:
			out.append(unit)
	return out


static func air_bases(state: Dictionary) -> Array:
	var value: Variant = state.get("airBases")
	return value if value is Array else []


static func air_bases_of(state: Dictionary, side: String) -> Array:
	var out: Array = []
	for base: Variant in air_bases(state):
		if base is Dictionary and str(base.get("side", "")) == side:
			out.append(base)
	return out


static func air_base_at(state: Dictionary, side: String, hex: String) -> Dictionary:
	for base: Variant in air_bases_of(state, side):
		if str(base.get("kind", "")) == "hex" and str(base.get("hex", "")) == hex:
			return base
	return {}


static func air_history(state: Dictionary) -> Array:
	var value: Variant = state.get("airHistory")
	return value if value is Array else []


## 契约校验：返回 {ok:bool, violations:[{path, rule, detail}]}。
## 只校 L1 依赖的那一层；作品私有键不检查。
static func validate(state: Variant) -> Dictionary:
	var violations: Array = []
	if not state is Dictionary:
		return {"ok": false, "violations": [{"path": "state", "rule": "board",
			"detail": "state 必须是字典"}]}
	for key: String in REQUIRED.keys():
		if not state.has(key):
			violations.append({"path": key, "rule": "board", "detail": "缺少必备键 %s" % key})
			continue
		if _type_of(state[key]) != str(REQUIRED[key]):
			violations.append({"path": key, "rule": "board",
				"detail": "%s 应为 %s，实际 %s" % [key, str(REQUIRED[key]), _type_of(state[key])]})
	for key: String in OPTIONAL.keys():
		if state.has(key) and _type_of(state[key]) != str(OPTIONAL[key]):
			violations.append({"path": key, "rule": "board",
				"detail": "%s 应为 %s，实际 %s" % [key, str(OPTIONAL[key]), _type_of(state[key])]})
	var cursor: Variant = state.get("cursor")
	if cursor is Dictionary:
		for key: String in CURSOR_KEYS:
			if not cursor.has(key):
				violations.append({"path": "cursor." + key, "rule": "board",
					"detail": "游标缺少 %s" % key})
		if cursor.has("turn") and not (cursor["turn"] is int or cursor["turn"] is float):
			violations.append({"path": "cursor.turn", "rule": "board", "detail": "turn 必须是数字"})
		for key: String in ["phasing", "phase"]:
			if cursor.has(key) and not cursor[key] is String:
				violations.append({"path": "cursor." + key, "rule": "board",
					"detail": "%s 必须是字符串" % key})
	var dumps: Variant = state.get("dumps")
	if dumps is Dictionary:
		for id: Variant in dumps.keys():
			var entry: Variant = dumps[id]
			var path := "dumps." + str(id)
			if not entry is Dictionary:
				violations.append({"path": path, "rule": "board", "detail": "补给站条目必须是字典"})
				continue
			if dump_parts(str(id)).is_empty():
				violations.append({"path": path, "rule": "board",
					"detail": "补给站 id 应为 <side>:hex:<hex> 或 <side>:off-map:<name>"})
			for key: String in ["side", "location", "tokens"]:
				if not entry.has(key):
					violations.append({"path": path, "rule": "board", "detail": "缺少 %s" % key})
			if entry.has("tokens") and not (entry["tokens"] is int or entry["tokens"] is float):
				violations.append({"path": path, "rule": "board", "detail": "tokens 必须是数字"})
	var units_value: Variant = state.get("units")
	if not state.has("units"):
		violations.append({"path": "units", "rule": "board", "detail": "缺少必备键 units"})
	elif units_value is Array:
		for index: int in range((units_value as Array).size()):
			var unit: Variant = (units_value as Array)[index]
			if not unit is Dictionary:
				violations.append({"path": "units.%d" % index, "rule": "board",
					"detail": "单位必须是字典"})
				continue
			for key: String in ["id", "side"]:
				if not (unit as Dictionary).has(key):
					violations.append({"path": "units.%d.%s" % [index, key], "rule": "board",
						"detail": "缺少 %s" % key})
	elif units_value is Dictionary:
		for id: Variant in (units_value as Dictionary).keys():
			var entry: Variant = (units_value as Dictionary)[id]
			if not entry is Dictionary:
				violations.append({"path": "units." + str(id), "rule": "board",
					"detail": "单位必须是字典"})
				continue
			if not (entry as Dictionary).has("side"):
				violations.append({"path": "units." + str(id) + ".side", "rule": "board",
					"detail": "缺少 side"})
	else:
		violations.append({"path": "units", "rule": "board",
			"detail": "units 应为 Array 或 Dictionary，实际 %s" % _type_of(units_value)})
	return {"ok": violations.is_empty(), "violations": violations}


static func _type_of(value: Variant) -> String:
	if value is Array:
		return "array"
	if value is Dictionary:
		return "dictionary"
	if value is String:
		return "string"
	return "other"
