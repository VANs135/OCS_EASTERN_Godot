extends RefCounted

## 条款：§4.5a–§4.5c — 地面控制区（ZOC）：战斗面、可攻击、有补给且非混乱／预备／移动面的
## 单位把 ZOC 投射到相邻格；铁路运输、铁路转换、海运与预备模式不受未抵消 ZOC 阻断，
## 卡车侧动作用友军占领格抵消。判定属于通规，作品/剧本只保留调用点。

const Modes := preload("res://scripts/rules/series/modes.gd")

## 4.5a：这些动作在敌方 ZOC 中**不可**被友军单位抵消（原文无 <Negation> 标记）。
## 口径与斯摩棱斯克 `zoc-effects.ts::ZOC_ACTION_POLICIES` 一致：铁路运输/轨距转换/海运/
## 预备与战略模式/战略移动/重建/撤退一律按未抵消处理；卡车侧动作才可抵消。
const NEGATION_EXEMPT := ["railTransport", "railConversion", "shipping", "reserveMode",
	"stratMode", "stratMovement", "rebuild", "retreat"]
const NON_COMBAT_ACTIONS := ["truckMovement", "truckSupply", "railSupply", "portSupply", "aircraftRefit"]


## OCS v4.3 §4.5a — 只有战斗面的可攻击、有补给单位投射 ZOC；DG、预备与移动面不投射。
static func projects_zoc(unit: Dictionary) -> bool:
	if unit.get("attackCapable") != true or unit.get("outOfSupply") == true:
		return false
	if Modes.is_strategic(unit) or unit.get("moveMode") == true or str(unit.get("mode", "combat")) != "combat":
		return false
	return unit.get("disorganized") != true and not Modes.has_reserve_marker(unit)


## OCS v4.3 §4.5a — 敌方战斗单位投射出的相邻格集合，按格号排序。
static func enemy_zoc(units: Dictionary, side: String, neighbors: Dictionary) -> Array:
	var reached := {}
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) == side or unit.get("combat") != true or not projects_zoc(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		for near: Variant in neighbors.get(hex, []):
			reached[str(near)] = true
	return _sorted(reached)


## OCS v4.3 §4.5a — 友军战斗单位所在格抵消该格的敌方 ZOC。
static func unnegated(zoc: Array, friendly_hexes: Dictionary) -> Array:
	var kept := {}
	for hex: Variant in zoc:
		if not friendly_hexes.has(str(hex)):
			kept[str(hex)] = true
	return _sorted(kept)


## OCS v4.3 §4.5a-B/D — 原始／已抵消 ZOC 对各类追溯动作的阻断结果。
static func zoc_affects(action: String, raw: bool, negated: bool) -> bool:
	if not raw:
		return false
	if NEGATION_EXEMPT.has(action):
		return true
	if NON_COMBAT_ACTIONS.has(action):
		return not negated
	return not negated


## OCS v4.3 §4.5b — 穿过一个已由友军抵消的敌方 ZOC 格，就把该格的抵消用掉了。
## 只要有一个友方战斗单位就能抵消，不必是全部；所以账记在格上，不记在单位上。
## 起点格不算（4.5b 末句：阶段开始时就在敌方 ZOC 内的单位离开该格不需要抵消），
## 终点格也不算（停在 ZOC 格本身合法，不需要抵消）。移动者自己当然不算抵消者。
static func negated_hexes(path: Array, raw_zoc: Array, units: Dictionary, side: String,
		mover_id: String) -> Array:
	var zoc := {}
	for hex: Variant in raw_zoc:
		zoc[str(hex)] = true
	var kept := {}
	for index in range(1, maxi(path.size() - 1, 1)):
		var hex := str(path[index])
		if not zoc.has(hex) or kept.has(hex):
			continue
		if _bearers(hex, units, side, mover_id) > 0:
			kept[hex] = true
	return _sorted(kept)


## OCS v4.3 §4.5b — 抵消债还在（该格仍未被抵消地受敌方 ZOC 压制）时，该格必须留一个
## 友方战斗单位：最后一个战斗单位不能再消耗 MP 离开，别人接手的或敌方 ZOC 已经消失的
## 都可以照常移动。
static func negation_locked(debt_hexes: Array, raw_zoc: Array, units: Dictionary,
		side: String, unit_id: String) -> bool:
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or unit.get("combat") != true:
		return false
	var hex := str(unit.get("hex", ""))
	if hex == "" or not debt_hexes.has(hex):
		return false
	if not raw_zoc.has(hex):
		return false
	return _bearers(hex, units, side, unit_id) == 0


## 该格里除本人以外的友方战斗单位数：只有一个单位的格也能抵消 ZOC，所以判"还有人顶"。
static func _bearers(hex: String, units: Dictionary, side: String, except_id: String) -> int:
	if hex == "":
		return 0
	var count := 0
	for id: String in units:
		if id == except_id:
			continue
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == hex:
			count += 1
	return count


static func _sorted(dictionary: Dictionary) -> Array:
	var keys: Array = dictionary.keys()
	keys.sort()
	return keys
