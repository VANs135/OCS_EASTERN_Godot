extends RefCounted

## 08 空军基地、航程与机群档案（src/match/scorpion-air-bases.ts）。
## 基地只有两种：地图格上的空军基地与盒外空军盒（TTW p.53 允许双方飞机驻盒）。
## 飞机面数值来自数据包 `view.catalog.definitions[definition].air`（由
## `scripts/godot-scorpion-opening-data.mjs` 从 `aircraftProfile` 直接导出），原生侧不再重算。

const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const SeriesAirMission := preload("res://scripts/rules/series/air_mission.gd")
const SeriesAircraft := preload("res://scripts/rules/series/aircraft.gd")
const Result := preload("res://scripts/core/result.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")

## 14.11：转场可用两倍印刷航程。
const BASE_TRANSFER_RANGE_MULTIPLIER := SeriesAircraft.TRANSFER_RANGE_MULTIPLIER


## 规范化基地：`{kind:"hex", hex}` 或 `{kind:"off-map-air"}`；非法返回空字典。
static func normalize_base(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var kind := str(value.get("kind", ""))
	if kind == "hex":
		var hex := HexGrid.hex_id(str(value.get("hex", "")))
		if hex == "":
			return {}
		return {"kind": "hex", "hex": hex}
	if kind == "off-map-air":
		return {"kind": "off-map-air"}
	return {}


## 位置是否落在该基地：地图格比对格号，盒外只比对 kind。
static func at_base(location: Variant, base: Dictionary) -> bool:
	if not location is Dictionary:
		return false
	var kind := str(location.get("kind", ""))
	if kind == "hex":
		return str(base.get("kind", "")) == "hex" \
			and HexGrid.hex_id(str(location.get("hex", ""))) == str(base.get("hex", ""))
	return kind == str(base.get("kind", ""))


## 本方全部可用基地：地图上的本方空军基地 + 盒外空军盒。
static func friendly_bases(state: Dictionary, side: String) -> Array:
	var bases: Array = []
	for entry: Dictionary in (state.get("airBases", []) as Array):
		if str(entry.get("side", "")) == side:
			var hex := HexGrid.hex_id(str(entry.get("hex", "")))
			if hex != "":
				bases.append({"kind": "hex", "hex": hex})
	bases.append({"kind": "off-map-air"})
	return bases


## 航程判定：地图格之间按印刷格距；涉及盒外时，若剧本配了罗马尼亚盒（01），
## 盒对 C 图西缘任意格计 10 格（TTW 1.3）；未配边界的剧本仍按「涉及盒外算正常航程」。
static func in_range(from: Dictionary, to: Dictionary, range_value: int, data: Dictionary = {}) -> bool:
	var from_hex := "" if str(from.get("kind", "")) != "hex" else str(from.get("hex", ""))
	var to_hex := "" if str(to.get("kind", "")) != "hex" else str(to.get("hex", ""))
	if from_hex != "" and to_hex != "":
		return HexGrid.distance(from_hex, to_hex) <= range_value
	if from_hex != "" or to_hex != "":
		var hex := to_hex if from_hex == "" else from_hex
		if not data.is_empty() and RumaniaAirBox.configured(data):
			return RumaniaAirBox.distance_to(hex, data) <= range_value
	return true


## 印刷面数值：`normal` 为战斗面，`reduced` 为减员后的移动面。
static func profile(data: Dictionary, definition: String, reduced: bool) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var entry: Variant = definitions.get(definition)
	if not entry is Dictionary:
		return {}
	var air: Variant = entry.get("air")
	if not air is Dictionary:
		return {}
	var face: Variant = air.get("reduced" if reduced else "normal")
	return face if face is Dictionary else {}


static func profile_of(data: Dictionary, piece: Dictionary) -> Dictionary:
	return profile(data, str(piece.get("definition", "")), piece.get("reduced") == true)


## 某基地内处于 Active 的本方飞机。
static func active_at(state: Dictionary, side: String, base: Dictionary) -> Array:
	var result: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		if piece.get("active") != true:
			continue
		if at_base(piece.get("location", {}), base):
			result.append(piece)
	return result


## 飞机当前驻地：只认本方基地；空军基地易手后飞机失去驻地（与 TS `basedAt` 同口径）。
static func based_at(state: Dictionary, piece: Dictionary) -> Dictionary:
	for base: Dictionary in friendly_bases(state, str(piece.get("side", ""))):
		if at_base(piece.get("location", {}), base):
			return base
	return {}


## 14.2a：降落后若超过空军基地活跃容量，返回超额选择请求；未超额返回空字典。
static func active_excess(state: Dictionary, side: String, base: Dictionary) -> Dictionary:
	if str(base.get("kind", "")) != "hex":
		return {}
	var hex := str(base.get("hex", ""))
	var level := -1
	for entry: Dictionary in (state.get("airBases", []) as Array):
		if str(entry.get("side", "")) == side and str(entry.get("hex", "")) == hex:
			level = int(entry.get("level", 0))
			break
	if level < 0:
		return {}
	var active := active_at(state, side, base).size()
	var excess := active - Airbase.active_capacity(level)
	if excess <= 0:
		return {}
	return {"side": side, "hex": hex, "excess": excess}


## 14.5 巡逻区：目标格 10 格内的敌方 Active 战斗机。
static func patrol_fighters(state: Dictionary, side: String, target: Dictionary, data: Dictionary) -> Array:
	var result: Array = []
	if str(target.get("kind", "")) != "hex":
		return result
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft" or piece.get("active") != true:
			continue
		if str(piece.get("side", "")) != side:
			continue
		var base := based_at(state, piece)
		if str(base.get("kind", "")) != "hex":
			continue
		if not SeriesAirMission.in_patrol_zone(
				HexGrid.distance(str(base.get("hex", "")), str(target.get("hex", ""))), true):
			continue
		if profile_of(data, piece).get("fighter") != true:
			continue
		result.append(piece)
	return result


## 14.11 / 返航：友方基地中距任务目标不超过 `印刷航程 × 倍率` 的选项。
static func return_options(state: Dictionary, side: String, id: String, data: Dictionary,
		range_multiplier: float = 1.0) -> Array:
	var mission: Variant = state.get("airMission")
	if not mission is Dictionary:
		return []
	var returning: Array = mission.get("returning", [])
	if not returning.has(id):
		return []
	var piece := piece_of(state, id)
	if piece.is_empty() or str(piece.get("side", "")) != side:
		return []
	var target: Dictionary = normalize_base(mission.get("target", {}))
	var range_value := float(profile_of(data, piece).get("range", 0)) * range_multiplier
	var options: Array = []
	for base: Dictionary in friendly_bases(state, side):
		if in_range(target, base, int(floor(range_value)), data):
			options.append(base)
	return options


## 苏军空军任务门禁：3.2a 禁低空扫射（hip shoot）、3.2d 不同集团军不得混编；
## 剧本另给列号分区时（08 p.53：2 集团军 ≤s8.xx、5 集团军 ≥s9.xx）按剧本数据判，
## 没登记的剧本不加分区，独立飞机（无 stripe）始终不限。
## 返回 null 表示放行，否则返回拒绝码。
static func soviet_restriction(mission: String, profiles: Array, target: Dictionary,
		data: Dictionary) -> Variant:
	if mission == "hip-shoot":
		return "ttw:3.2a"
	var armies := {}
	for profile: Dictionary in profiles:
		var army: Variant = profile.get("airArmy")
		if army != null:
			armies[str(army)] = true
	if armies.size() > 1:
		return "ttw:3.2d"
	if armies.is_empty() or str(target.get("kind", "")) != "hex":
		return null
	if CampaignScenarioRules.air_army_columns(data).is_empty():
		return null
	var column := HexGrid.column(str(target.get("hex", "")))
	for army: String in armies:
		var refusal := CampaignScenarioRules.air_army_column_refusal(data, army, column)
		if refusal != "":
			return refusal
	return null


static func piece_of(state: Dictionary, id: String) -> Dictionary:
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("id", "")) == id:
			return piece
	return {}
