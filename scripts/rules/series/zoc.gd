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


## OCS v4.3 §4.5b — 抵消记在**单位**上：敌方 ZOC 格内有友方战斗单位，且该单位至当前
## 阶段结束不再消耗 MP，该格 ZOC 才被抵消。借道时把格内当时的战斗单位记成承诺者；
## 之后只有这些承诺者能顶格，新调进来的单位不能替原承诺者解套。
## 承诺只到本阶段结束（账本随阶段重置）；敌方 ZOC 中途消失也不提前放人。
## 起点格不算（4.5a-A：阶段开始时就在敌 ZOC 内的单位可以撤出），终点格也不算
## （停在 ZOC 格本身合法）。移动者自己不能给自己抵消。
static func negated_entries(path: Array, raw_zoc: Array, units: Dictionary, side: String,
		mover_id: String) -> Array:
	var zoc := {}
	for hex: Variant in raw_zoc:
		zoc[str(hex)] = true
	var entries: Array = []
	for index in range(1, maxi(path.size() - 1, 1)):
		var hex := str(path[index])
		if not zoc.has(hex) or _entry_index(entries, hex) >= 0:
			continue
		var candidates := _candidate_ids(hex, units, side, mover_id)
		if candidates.is_empty():
			continue
		entries.append({"hex": hex, "units": candidates})
	return entries


## 把一个格上的承诺并进本阶段账本：同一格多次借道只并承诺者，不重复记格。
## 兼容旧存档的字符串条目（"hex" 视作未登记承诺者，按整格战斗单位兜底）。
static func merge_negations(existing: Variant, incoming: Variant) -> Array:
	var out: Array = []
	for raw: Variant in (existing if existing is Array else []):
		_merge_entry(out, raw)
	for raw: Variant in (incoming if incoming is Array else []):
		_merge_entry(out, raw)
	return out


## 取某格的账本条目；旧存档的字符串条目按"无承诺者名单"返回，调用方走兜底。
static func entry_for(entries: Array, hex: String) -> Dictionary:
	var index := _entry_index(entries, hex)
	if index < 0:
		return {}
	var raw: Variant = entries[index]
	if raw is Dictionary:
		return raw
	return {"hex": hex, "units": []}


## OCS v4.3 §4.5b — 该单位是否被本阶段的抵消承诺锁住。只有"格内当时在场的战斗单位"
## 之一、且是账本上最后一个还留在此格的承诺者，才不能消耗 MP 离开；敌方 ZOC 是否还在
## 不参与判定（承诺到阶段结束）。新调进格的单位不在承诺名单里，不受锁。
static func negation_locked(entries: Array, units: Dictionary, side: String, unit_id: String) -> bool:
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or unit.get("combat") != true:
		return false
	var hex := str(unit.get("hex", ""))
	if hex == "":
		return false
	var index := _entry_index(entries, hex)
	if index < 0:
		return false
	var raw: Variant = entries[index]
	var listed: Array = []
	if raw is Dictionary:
		listed = raw.get("units", [])
	if not listed.is_empty() and not listed.has(unit_id):
		return false
	return _bearers(hex, units, side, unit_id, listed) == 0


## 该格里除本人以外仍在场的承诺者数；旧格式（无名单）按任意友方战斗单位兜底。
static func _bearers(hex: String, units: Dictionary, side: String, except_id: String,
		listed: Array = []) -> int:
	if hex == "":
		return 0
	var count := 0
	if listed.is_empty():
		for id: String in units:
			if id == except_id:
				continue
			var unit: Dictionary = units[id]
			if str(unit.get("side", "")) != side or unit.get("combat") != true:
				continue
			if str(unit.get("hex", "")) == hex:
				count += 1
		return count
	for raw: Variant in listed:
		var id := str(raw)
		if id == except_id:
			continue
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == hex:
			count += 1
	return count


## 借道当时格内的友方战斗单位（承诺者候选），不含移动者本人。
static func _candidate_ids(hex: String, units: Dictionary, side: String, except_id: String) -> Array:
	var out: Array = []
	for id: String in units:
		if id == except_id:
			continue
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == hex:
			out.append(id)
	out.sort()
	return out


static func _entry_index(entries: Array, hex: String) -> int:
	for index in entries.size():
		var raw: Variant = entries[index]
		if raw is String and str(raw) == hex:
			return index
		if raw is Dictionary and str(raw.get("hex", "")) == hex:
			return index
	return -1


static func _merge_entry(out: Array, raw: Variant) -> void:
	var hex := ""
	var listed: Array = []
	if raw is String:
		hex = str(raw)
	elif raw is Dictionary:
		hex = str(raw.get("hex", ""))
		var raw_list: Variant = raw.get("units", [])
		listed = (raw_list as Array).duplicate() if raw_list is Array else []
	if hex == "":
		return
	var index := _entry_index(out, hex)
	if index < 0:
		out.append({"hex": hex, "units": listed})
		return
	var entry: Dictionary = out[index]
	var union: Array = entry.get("units", [])
	for id: Variant in listed:
		if not union.has(str(id)):
			union.append(str(id))
	entry["units"] = union


static func _sorted(dictionary: Dictionary) -> Array:
	var keys: Array = dictionary.keys()
	keys.sort()
	return keys
