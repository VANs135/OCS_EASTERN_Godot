extends RefCounted

## 桥层运行期叠加：只改取费，不写回地图库，单位离开该格或失去资格即消失。
##   OCS §13.8b 架桥 —— 具备工程能力的单位所在格，大河格边降为小河、小河降为无额外消耗；
##     只对友军进出该格的移动生效；攻击方不能用它过 overrun；失能即消失。
##   TTW §1.5 Pontoon Track Bridge —— 朝战斗面的舟桥对所在格相邻的全部大河/小河格边
##     形成 track 桥（"as if a track is crossing"），任何友军可用；印刷桥不受影响。
## 伏尔加级格边不在此列：1.5a 渡口与 1.5b 修桥走 campaign_volga。
##
## 13.8b 例外：工程单位切到移动面/朝向而失能后，仍可用自己架的桥离开所在格（只限它自己）。
##
## 单位字段可能已铺平（01–07 战役层的 opening.units 带 kind/abilities），也可能只留
## definition（08 对局的 units 现场查编成表），所以工程/舟桥资格都允许回落到
## `view.catalog.definitions`。

const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const TRACK := "track"


## §13.8a — 工程能力：战斗模式且未翻到移动面；DG 只要朝战斗面同样算。
static func engineering_ready(unit: Dictionary) -> bool:
	if unit.get("moveMode", false) == true:
		return false
	if str(unit.get("mode", "combat")) != "combat":
		return false
	if unit.get("reserve", false) == true:
		return false
	return true


## §13.8a — 只有指挥部与工程兵具备工程能力；其他工兵类单位不算。
static func has_engineering_ability(unit: Dictionary, definitions: Dictionary = {}) -> bool:
	if unit.get("combat") != true:
		return false
	if unit_kind(unit, definitions) == "hq":
		return true
	var abilities := unit_abilities(unit, definitions)
	return abilities.has("engineer") or abilities.has("engineering")


## TTW 1.5 — 朝战斗面的舟桥（1.5 原文：whether DG or not）。
static func pontoon_ready(unit: Dictionary, definitions: Dictionary = {}) -> bool:
	if unit.get("combat") != true or not (unit_kind(unit, definitions) in ["land", "hq"]):
		return false
	if unit.get("moveMode", false) == true or unit.get("reserve", false) == true:
		return false
	if str(unit.get("mode", "combat")) != "combat":
		return false
	return unit_abilities(unit, definitions).has("pontoon")


## 单位自身带 kind/abilities 就用自身的，缺了才查编成表（08 对局只带 definition）。
static func unit_kind(unit: Dictionary, definitions: Dictionary = {}) -> String:
	if unit.has("kind"):
		return str(unit.get("kind", ""))
	var definition: Variant = definitions.get(str(unit.get("definition", "")), null)
	if definition is Dictionary:
		return str((definition as Dictionary).get("kind", ""))
	return ""


static func unit_abilities(unit: Dictionary, definitions: Dictionary = {}) -> Array:
	if unit.has("abilities"):
		var own: Variant = unit.get("abilities")
		return own if own is Array else []
	var definition: Variant = definitions.get(str(unit.get("definition", "")), null)
	if definition is Dictionary:
		var listed: Variant = (definition as Dictionary).get("abilities", [])
		return listed if listed is Array else []
	return []


## 本步 overlay：键是 edge_key，值见 scripts/rules/series/terrain_cost.gd::step_cost。
## 舟桥 track 桥优先于工程兵降档：两者都能过河时按 track（1 MP）算。
## with_engineering=false 用于补给追溯：13.8b 只对"友军单位进出该格"生效，
## 追溯里的假想运输单位不享受架桥降档（12.3d 只并入 6.1 的移动限制）。
static func overlay(state: Dictionary, graph: Dictionary, side: String, from: String, to: String,
		with_engineering := true, definitions: Dictionary = {}, moving: Dictionary = {}) -> Dictionary:
	return overlay_from(occupied(state, definitions), graph, side, from, to, with_engineering,
		definitions, moving)


## 同一判定，但用调用方预先建好的 hex → 单位索引（补给网逐边取费必须这样用，别逐边重建）。
## moving：正在移动的单位；只为 13.8b"失能后可用自己的桥离开"这一条例外服务。
static func overlay_from(by_hex: Dictionary, graph: Dictionary, side: String, from: String,
		to: String, with_engineering := true, definitions: Dictionary = {},
		moving: Dictionary = {}) -> Dictionary:
	var key := TerrainCost.edge_key(from, to)
	var edge: Variant = graph.get("edges", {}).get(key, null)
	if not edge is Dictionary:
		return {}
	var barrier := str((edge as Dictionary).get("river", ""))
	if barrier != "major" and barrier != "minor":
		return {}
	if (edge as Dictionary).get("bridge") == true:
		return {}
	if _has_pontoon(by_hex, side, from, definitions) or _has_pontoon(by_hex, side, to, definitions):
		return {key: {"bridge": true, "route": TRACK}}
	if not with_engineering:
		return {}
	if _has_engineer(by_hex, side, from, definitions) or _has_engineer(by_hex, side, to, definitions):
		return {key: {"river": "minor" if barrier == "major" else "none"}}
	if _own_bridge(moving, side, from, definitions):
		return {key: {"river": "minor" if barrier == "major" else "none"}}
	return {}


## 13.8b 例外：该单位原本有工程资格，因切到移动面/朝向而失能，且正要离开自己所在格。
## reserve 不是"切换"，不算例外；舟桥在切移动面后本来就不成桥（1.5），所以也不适用。
static func _own_bridge(unit: Dictionary, side: String, from: String,
		definitions: Dictionary = {}) -> bool:
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return false
	if str(unit.get("hex", "")) != from:
		return false
	if not has_engineering_ability(unit, definitions):
		return false
	if engineering_ready(unit):
		return false
	if unit.get("reserve", false) == true:
		return false
	return unit.get("moveMode", false) == true or str(unit.get("mode", "combat")) != "combat"


## hex → 图上的单位（只索引有格号的）。
## 08 对局的 playing 盘面把单位放在顶层 `units`，01–07 战役层放在 `opening.units`。
static func occupied(state: Dictionary, definitions: Dictionary = {}) -> Dictionary:
	var units: Dictionary = {}
	var opening: Variant = state.get("opening", null)
	if str(state.get("kind", "")) == "playing":
		units = state.get("units", {})
	elif opening is Dictionary and (opening as Dictionary).get("units") is Dictionary:
		units = (opening as Dictionary).get("units", {})
	else:
		units = state.get("units", {})
	var by_hex := {}
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if hex == "" or hex.begins_with("off:") or hex.begins_with("box:"):
			continue
		if not by_hex.has(hex):
			by_hex[hex] = []
		by_hex[hex].append(unit)
	return by_hex


## 该格是否有本方朝战斗面的舟桥。
static func _has_pontoon(by_hex: Dictionary, side: String, hex: String,
		definitions: Dictionary = {}) -> bool:
	for raw: Variant in by_hex.get(hex, []):
		var unit: Dictionary = raw
		if str(unit.get("side", "")) == side and pontoon_ready(unit, definitions):
			return true
	return false


## 该格是否有本方具备工程能力的单位（13.8b 架桥）。
static func _has_engineer(by_hex: Dictionary, side: String, hex: String,
		definitions: Dictionary = {}) -> bool:
	for raw: Variant in by_hex.get(hex, []):
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side:
			continue
		if has_engineering_ability(unit, definitions) and engineering_ready(unit):
			return true
	return false


## 舟桥 track 桥的覆盖边（UI/自检用，按单位算）。
static func pontoon_edges(state: Dictionary, graph: Dictionary, unit: Dictionary,
		definitions: Dictionary = {}) -> Array:
	var edges := []
	if not pontoon_ready(unit, definitions):
		return edges
	var hex := str(unit.get("hex", ""))
	if hex == "":
		return edges
	for raw: Variant in graph.get("neighbors", {}).get(hex, []):
		var other := str(raw)
		var edge: Variant = graph.get("edges", {}).get(TerrainCost.edge_key(hex, other), null)
		if not edge is Dictionary:
			continue
		var barrier := str((edge as Dictionary).get("river", ""))
		if (barrier == "major" or barrier == "minor") and (edge as Dictionary).get("bridge") != true:
			edges.append(TerrainCost.edge_key(hex, other))
	return edges