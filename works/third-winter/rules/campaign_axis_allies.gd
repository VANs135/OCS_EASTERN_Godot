extends RefCounted

## TTW SR §2.5a / §2.5c — 轴心盟军的地理限制。
##
## 2.5c 匈牙利：只能在地图 A 作战；一旦进入 A10.xx 及以西的十个西侧纵列，
## 就不得再向东越过该区域（撤退也不行）。
## 2.5a 罗马尼亚：用剧本 `campaign.borders.rumania` 的边界与境内集合
## （01 包已按 Dnestr 河/海口给出）；没有边界数据的剧本不猜。
##
## 国家识别与 `campaign_rumania.is_rumanian` 同源：先读
## `view.catalog.rebuild[definition].nation`，再退回名字前缀。
## 事件 `geography-release` 写入的 `campaign.events.modifiers.geographyReleases`
## 会解除对应国籍的限制（R-35-36 National Defense Footing）。

const CampaignRumania := preload("res://works/third-winter/rules/campaign_rumania.gd")
const Borders := preload("res://works/third-winter/rules/borders.gd")

const WEST_COLUMN_MAX := 10

## 2.5a 的“罗马尼亚境内”按 01 包 `campaign.borders.rumania` 的
## inside + edge 合并；边界格（如 A30.3/A32.2 的罗军边境团）算已进入边境。
## 按数据包指纹缓存，避免每步移动都重跑 1615 格洪泛。
static var _territory_key := ""
static var _territory: Dictionary = {}


static func is_hungarian(data: Dictionary, definition: String) -> bool:
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var nationality := str(catalog.get("rebuild", {}).get(definition, {}).get("nation", ""))
	if nationality != "":
		return nationality == "Hun"
	return str(catalog.get("definitions", {}).get(definition, {}).get("name", "")).begins_with("Hun ")


static func released(state: Dictionary, nation: String) -> bool:
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	var events_value: Variant = campaign.get("events", {})
	var events: Dictionary = events_value if events_value is Dictionary else {}
	var mods_value: Variant = events.get("modifiers", {})
	var mods: Dictionary = mods_value if mods_value is Dictionary else {}
	var releases_value: Variant = mods.get("geographyReleases", {})
	var releases: Dictionary = releases_value if releases_value is Dictionary else {}
	var key := "hungarian" if nation == "Hun" else ("rumanian" if nation == "Rum" else nation.to_lower())
	return releases.has(key) or releases.has(nation)


static func step_error(state: Dictionary, data: Dictionary, unit: Dictionary, from_hex: String,
		to_hex: String) -> String:
	if unit.is_empty():
		return ""
	var definition := str(unit.get("definition", ""))
	if is_hungarian(data, definition):
		if released(state, "Hun"):
			return ""
		var target := _actual(to_hex)
		if not target.begins_with("A"):
			return "allied_hungarian_map_a"
		if _column(_actual(from_hex)) <= WEST_COLUMN_MAX and _column(target) > WEST_COLUMN_MAX:
			return "allied_hungarian_west_lock"
	if CampaignRumania.is_rumanian(data, definition):
		return _rumanian_step_error(state, data, _actual(from_hex), _actual(to_hex))
	return ""


static func stack_step_error(state: Dictionary, data: Dictionary, unit_ids: Array, from_hex: String,
		to_hex: String) -> String:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw_id: Variant in unit_ids:
		var unit: Dictionary = units.get(str(raw_id), {})
		var error := step_error(state, data, unit, from_hex, to_hex)
		if error != "":
			return error
	return ""


static func message(code: String) -> String:
	match code:
		"allied_hungarian_map_a":
			return "匈牙利单位只能在地图 A 作战"
		"allied_hungarian_west_lock":
			return "匈牙利单位进入 A10.xx 及以西后不得再向东越过"
		"allied_rumanian_cd_only":
			return "罗马尼亚境外单位必须留在地图 C/D"
		"allied_rumanian_leave":
			return "罗马尼亚单位不得离开罗马尼亚"
	return "盟军地理限制不满足"


## 2.5a：境内罗军不得离开；开局/放置在境外的罗军只能留在 C/D。
static func _rumanian_step_error(state: Dictionary, data: Dictionary, from_hex: String,
		to_hex: String) -> String:
	if released(state, "Rum"):
		return ""
	var hexes := _rumanian_territory(data)
	if hexes.is_empty():
		return ""
	var from_inside := hexes.has(from_hex) or hexes.has(_normalized(from_hex))
	var to_inside := hexes.has(to_hex) or hexes.has(_normalized(to_hex))
	if from_inside and not to_inside:
		return "allied_rumanian_leave"
	if not from_inside and not (to_hex.begins_with("C") or to_hex.begins_with("D")):
		return "allied_rumanian_cd_only"
	return ""


## 2.5a：优先用剧本 `campaign.borders.rumania`（01 包已定义）。
## 边界线本身也纳入限制集合，因为开局罗军边境团就站在 edge 上。
## 兼容旧的 `scenario.rumaniaHexes` 显式清单；两者都没有时不猜。
static func _rumanian_territory(data: Dictionary) -> Dictionary:
	var spec := Borders.spec("rumania", data)
	if not spec.is_empty():
		var key := str(data.get("fingerprint", ""))
		if key == "":
			key = "%s:%d" % [str(data.get("scenarioId", "")), (spec.get("edge", []) as Array).size()]
		if key != _territory_key:
			_territory = {}
			for hex: Variant in Borders.inside("rumania", data):
				_territory[str(hex)] = true
				_territory[_normalized(str(hex))] = true
			for hex: Variant in Borders.edge("rumania", data):
				_territory[str(hex)] = true
				_territory[_normalized(str(hex))] = true
			_territory_key = key
		return _territory
	return _legacy_rumania_hexes(data)


static func _legacy_rumania_hexes(data: Dictionary) -> Dictionary:
	var scenario_value: Variant = data.get("view", {}).get("scenario", {})
	var scenario: Dictionary = scenario_value if scenario_value is Dictionary else {}
	var raw_value: Variant = scenario.get("rumaniaHexes", [])
	var out := {}
	if raw_value is Array:
		for entry: Variant in raw_value:
			if entry is Dictionary:
				var hex := str((entry as Dictionary).get("hex", ""))
				if hex != "":
					out[hex] = true
					out[_normalized(hex)] = true
			else:
				var entry_hex := str(entry)
				if entry_hex != "":
					out[entry_hex] = true
					out[_normalized(entry_hex)] = true
	elif raw_value is Dictionary:
		for key: Variant in raw_value:
			out[str(key)] = true
			out[_normalized(str(key))] = true
	return out


static func _actual(hex_id: String) -> String:
	return hex_id.substr(4) if hex_id.begins_with("off:") else hex_id


## 母库格号不补零：A1.30 的列是 1，A10.10 的列是 10。
static func _column(hex_id: String) -> int:
	if not hex_id.begins_with("A"):
		return 999
	var body := hex_id.substr(1)
	var dot := body.find(".")
	if dot <= 0:
		return 999
	return int(body.substr(0, dot))


## 兼容补零写法（A01.30）与母库写法（A1.30）。
static func _normalized(hex_id: String) -> String:
	if hex_id.length() < 4 or not hex_id.substr(1, 1).is_valid_int():
		return hex_id
	var body := hex_id.substr(1)
	var dot := body.find(".")
	if dot <= 1:
		return hex_id
	var map := hex_id.substr(0, 1)
	var col := int(body.substr(0, dot))
	var row := body.substr(dot + 1)
	return "%s%d.%s" % [map, col, row]
