extends RefCounted

## OCS v4.3 §12.7d–f、TTW 3.6 — 延补队（Supply Extender）崩溃。
## 判定只对照 src/match/scorpion-extender.ts：崩溃前在投递距离内找有补给 trace 的落点；
## 崩溃后延补队翻回普通运输队、清空延补标记与载货，并记为已行动。

const Result := preload("res://scripts/core/result.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")
const ReinforcementBoard := preload("res://works/third-winter/rules/reinforcement_board.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")
const TransportPoints := preload("res://works/third-winter/rules/transport_points.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const SeriesExtenders := preload("res://scripts/rules/series/supply_extenders.gd")


## 崩溃落点：先移除所有待崩溃延补队，再按剩余补给网算每枚的投递距离内 trace 格。
## 返回 [{id, destinations}]；destinations 为空表示无处可去，按 TS 原地翻回运输队。
static func displacements(state: Dictionary, side: String, ids: Array, data: Dictionary) -> Array:
	if ids.is_empty():
		return []
	var units: Dictionary = (state.get("units", {}) as Dictionary).duplicate(true)
	for id: Variant in ids:
		units.erase(str(id))
	var position := SupplyPosition.position(units, state.get("railControl", {}), side, data)
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var network := SupplyTrace.network_for(data, graph, position, side, str(position.get("weather", "freeze")))
	network.prepare_trace_coverage()
	var all_hexes: Array = (graph.get("terrains", {}) as Dictionary).keys()
	var supplied := {}
	var result: Array = []
	for id: Variant in ids:
		var unit: Dictionary = (state.get("units", {}) as Dictionary).get(str(id), {})
		var from := str(unit.get("hex", ""))
		var extender: Variant = unit.get("extender")
		var reach := int(extender.get("range", 0)) if extender is Dictionary else 0
		var candidates: Array = SpecialCombat.extender_displacement_candidates(from, reach, all_hexes)
		var trace_at := func(hex: String, _owner: String) -> bool:
			if not supplied.has(hex):
				supplied[hex] = network.has_trace(hex)
			return bool(supplied[hex])
		var collapse: Dictionary = SpecialCombat.resolve_extender_collapse({
			"extender": {"id": str(id), "hex": from, "side": side, "rangeMp": reach},
			"candidates": candidates,
			"hasTraceSupplyAt": trace_at,
		})
		result.append({"id": str(id), "destinations": (collapse.get("legalHexes", []) as Array).duplicate()})
	return result


## collapse-extender：移动阶段由本方选择一枚本回合未行动的延补队，崩溃到投递距离内有补给的格。
static func collapse(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _assert_window(state, side)
	if not window.ok:
		return window
	var unit_id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("extender") == null:
		return Result.failure("extender_unit", "请选择本方延补队")
	if (state.get("moved", []) as Array).has(unit_id):
		return Result.failure("extender_moved", "该延补队本阶段已行动")
	var destination := _hex_id(str(action.get("destination", "")))
	var choices: Array = displacements(state, side, [unit_id], data)
	var allowed: Array = choices[0].get("destinations", []) if not choices.is_empty() else []
	if not allowed.has(destination):
		return Result.failure("extender_destination", "崩溃落点须在投递距离内且有补给 trace")
	return Result.success(_flip(state, unit_id, destination, true))


## 夺取窗口用：无处可去的延补队在被夺取格原地翻回运输队，不标记已行动。
static func flip_in_place(state: Dictionary, unit_id: String, hex_id: String) -> Dictionary:
	return _flip(state, unit_id, hex_id, false)


static func _flip(state: Dictionary, unit_id: String, hex_id: String, spent: bool) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var unit: Dictionary = (next.get("units", {}) as Dictionary).get(unit_id, {}).duplicate(true)
	unit["hex"] = hex_id
	unit.erase("extender")
	unit["transportCargoTokens"] = 0
	next["units"][unit_id] = unit
	if spent:
		var moved: Array = (next.get("moved", []) as Array).duplicate()
		if not moved.has(unit_id):
			moved.append(unit_id)
		next["moved"] = moved
	return next


static func _assert_window(state: Dictionary, side: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(state.get("turn", {}).get("step", {}).get("kind", "")) != "player-turn" \
			or str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return Result.failure("extender_window", "延补队崩溃只能在本方移动阶段进行")
	if str(state.get("turn", {}).get("weather", {}).get("ground", "")) == "thaw":
		return Result.failure("extender_window", "解冻天气不能重整运输队")
	if state.get("combat") != null or state.get("barrage") != null \
			or not (state.get("combatTargets", []) as Array).is_empty():
		return Result.failure("extender_window", "战斗或轰炸待决时不能崩溃延补队")
	return Result.success({})


static func _hex_id(source: String) -> String:
	var match := RegEx.create_from_string("^s(\\d+)\\.(\\d{1,2})$").search(source)
	if match == null:
		return source
	return "s%s.%s" % [match.get_string(1), match.get_string(2).pad_zeros(2)]


## ─────────────── TTW 3.6 苏军特殊卡车延补队（Special Truck Extenders） ───────────────
##
## 苏军不得按通规 12.7 常规使用卡车延补队，只有两枚 STE。STE 在地图上时按 12.7 作
## 卡车延补队（20MP）延伸 trace 投递距离。3.6 只给一种移动方式：本方移动阶段把它从地图取回
## Holding Box 的 Moving 区；本方清理阶段由 Moving 转 Ready；之后的本方移动阶段可从 Ready
## 区部署到任意格。轴心战斗单位进入 STE 所在格，即刻把它放回 Moving 区。
## STE 不能转换为运输点数（12.7a 的运输点数互换对苏军不适用）。
##
## 池子只记未在地图上的 STE（`state.steHolding`：id → "ready" / "moving"）；
## 在地图上的 STE 就是 `state.units` 里带 `extender` 的条目，因此 12.7 的投递距离判定、
## 补给 trace 与崩溃落点都沿用同一条路径，不需要另开一套事实。

const STE_SIDE := "soviet"
const STE_DEFAULT_LIMIT := 2
const STE_RANGE_MP := 20.0


## 3.6 的枚数：作品数据可覆盖（`campaign.steLimit`），缺省两枚。
static func ste_limit(data: Dictionary) -> int:
	var explicit: Variant = (data.get("campaign", {}) as Dictionary).get("steLimit")
	if explicit is int or explicit is float:
		return int(explicit)
	return STE_DEFAULT_LIMIT


## 3.6 末段：STE 不能转换为运输点数，故苏军没有 12.7a 的"运输点数 → 延补队"通道。
static func ste_may_convert_to_transport(side: String) -> bool:
	return side != STE_SIDE


## 未在地图上的 STE 池；首次访问时按 3.6 的枚数全置 ready，调用方负责写回 state。
static func ste_pool(state: Dictionary, data: Dictionary) -> Dictionary:
	var pool: Variant = state.get("steHolding")
	if pool is Dictionary:
		return pool
	var fresh := {}
	for index in range(ste_limit(data)):
		fresh["ste:%s:%d" % [STE_SIDE, index + 1]] = "ready"
	return fresh


## 地图上的本方 STE：与普通延补队不同，它们带 `ste` 标记，用于崩溃与池子的分流。
static func ste_on_map(units: Dictionary, side: String) -> Array:
	var ids: Array = []
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if unit.get("ste") == true and str(unit.get("side", "")) == side:
			ids.append(unit_id)
	return ids


## 12.7 / 13.3c：地图上的 STE 按轮式延补队参与补给 trace 的接续。
static func ste_links(units: Dictionary, side: String) -> Array:
	var links: Array = []
	for unit_id: String in ste_on_map(units, side):
		var unit: Dictionary = units[unit_id]
		links.append({"id": unit_id, "hex": str(unit.get("hex", "")), "range": STE_RANGE_MP,
			"mobility": "wheel"})
	return links


## 3.6：地图上的 STE 进入地图的条目形状（`extender` 与 `mobility` 是 12.7 判定要吃的事实）。
static func ste_unit(id: String, hex: String) -> Dictionary:
	return {"id": id, "side": STE_SIDE, "definition": id, "hex": hex, "combat": false,
		"kind": "marker", "mobility": "wheel", "allowance": 0, "stepsLost": 0,
		"transportCargoTokens": 0, "ste": true,
		"extender": {"range": int(STE_RANGE_MP), "kind": "wheel", "ste": true}}


## 3.6：本方移动阶段把地图上的 STE 取回 Holding Box 的 Moving 区。
static func ste_recall(state: Dictionary, side: String, unit_id: String, data: Dictionary) -> Dictionary:
	var guard := _ste_phase(state, side, PhaseNames.MOVEMENT)
	if not guard.ok:
		return guard
	var unit: Dictionary = (state.get("units", {}) as Dictionary).get(unit_id, {})
	if unit.get("ste") != true or str(unit.get("side", "")) != side:
		return Result.failure("ste_unit", "请选择本方在地图上的特殊卡车延补队")
	var next: Dictionary = state.duplicate(true)
	(next.get("units") as Dictionary).erase(unit_id)
	var pool: Dictionary = ste_pool(state, data).duplicate()
	pool[unit_id] = "moving"
	next["steHolding"] = pool
	return Result.success(next)


## 3.6：本方清理阶段把 Moving 区的 STE 全部转入 Ready 区。
static func ste_promote(state: Dictionary, side: String, data: Dictionary) -> Dictionary:
	var guard := _ste_phase(state, side, PhaseNames.CLEANUP)
	if not guard.ok:
		return guard
	var next: Dictionary = state.duplicate(true)
	next["steHolding"] = promoted_ste_pool(ste_pool(state, data))
	return Result.success(next)


static func promoted_ste_pool(holding: Dictionary) -> Dictionary:
	var pool := holding.duplicate()
	for unit_id: String in pool.keys():
		if str(pool[unit_id]) == "moving":
			pool[unit_id] = "ready"
	return pool


## 3.6：本方移动阶段从 Ready 区部署到地图上任意格（同格已有本方/敌方单位都可以，
## 规则只限制阶段与来源，不限制落点；落点必须是盘上的格）。
static func ste_deploy(state: Dictionary, side: String, unit_id: String, hex: String,
		data: Dictionary) -> Dictionary:
	var guard := _ste_phase(state, side, PhaseNames.MOVEMENT)
	if not guard.ok:
		return guard
	var pool: Dictionary = ste_pool(state, data)
	if not pool.has(unit_id):
		return Result.failure("ste_unit", "该特殊卡车延补队不在 Holding Box 中")
	if str(pool[unit_id]) != "ready":
		return Result.failure("ste_not_ready", "该特殊卡车延补队还在 Moving 区，须先经清理阶段转入 Ready")
	var target := _hex_id(hex)
	var hexes: Variant = data.get("hexIds", [])
	if hexes is Array and not (hexes as Array).has(target):
		return Result.failure("ste_hex", "落点不是盘上的格")
	var next: Dictionary = state.duplicate(true)
	var units: Dictionary = next.get("units", {})
	units[unit_id] = ste_unit(unit_id, target)
	next["units"] = units
	var kept: Dictionary = pool.duplicate()
	kept.erase(unit_id)
	next["steHolding"] = kept
	return Result.success(next)


## 3.6：轴心战斗单位进入 STE 所在格，即刻把该格的 STE 放回 Moving 区（不分阶段）。
static func ste_axis_entry(state: Dictionary, side: String, hex: String, data: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var units: Dictionary = next.get("units", {})
	var pool: Dictionary = ste_pool(state, data).duplicate()
	if not return_ste_on_entry(units, pool, side, [_hex_id(hex)]):
		return Result.failure("ste_none", "该格没有本方特殊卡车延补队")
	next["units"] = units
	next["steHolding"] = pool
	return Result.success(next)


static func return_ste_on_entry(units: Dictionary, pool: Dictionary, side: String, path: Array) -> bool:
	var captured := false
	for id: String in ste_on_map(units, side):
		if _hex_id(str(units[id].get("hex", ""))) in path:
			units.erase(id)
			pool[id] = "moving"
			captured = true
	return captured


## 3.6 的两次窗口：取回与部署只在本方移动阶段，转 Ready 只在本方清理阶段。
static func _ste_phase(state: Dictionary, side: String, phase: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if side != STE_SIDE or str(cursor.get("phasing", "")) != side:
		return Result.failure("ste_window", "特殊卡车延补队只能由本方操作")
	if str(cursor.get("phase", "")) != phase:
		return Result.failure("ste_window", "特殊卡车延补队只能在指定阶段操作")
	var step: Dictionary = state.get("turn", {}).get("step", {})
	if str(step.get("kind", "")) != "player-turn":
		return Result.failure("ste_window", "特殊卡车延补队只能在玩家回合内操作")
	return Result.success({})


## ─────────────── 通规 12.7d–f：普通延补队的生成与翻回 ───────────────
##
## 12.7：同一格的五点同类型运输点数可以花一半 MA 翻成延补队；延补队不能移动。
## 12.7d 还要求生成时该格能与补给源相连，否则不能在该格生成。
## 12.7f：翻回后这些运输点数可以各自分散到不同格。
## 苏军不适用（专规 3.6 只给两枚 STE），`ste_may_convert_to_transport` 已表达这一条。

## §12.7d：现有单枚翻面入口使用实印 5 点算子，载货须先卸。
static func form(state: Dictionary, side: String, unit_id: String, data: Dictionary) -> Dictionary:
	var guard := _assert_window(state, side)
	if not guard.ok:
		return guard
	if not ste_may_convert_to_transport(side):
		return Result.failure("extender_forbidden", "苏军不得按 12.7 生成普通延补队")
	var units: Dictionary = state.get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "transport":
		return Result.failure("extender_unit", "请选择本方运输点数")
	if not (unit.get("abilities", []) as Array).has("extender_capable"):
		return Result.failure("extender_capable", "该运输点数不能生成为延补队")
	if unit.get("extender") != null:
		return Result.failure("extender_already_formed", "该算子已经翻到延补队一面")
	var profile := _flip_profile(unit, data)
	if not profile.ok:
		return profile
	if int(unit.get("transportCargoTokens", 0)) > 0:
		return Result.failure("extender_cargo", "载货的运输点数须先卸载")
	if unit.get("isOrganicTruck") == true or unit.get("organicTruck") != null:
		return Result.failure("extender_organic", "编内卡车永远不能生成延补队")
	var payment := _flip_activity(state, unit_id, unit, data, float(profile.value.ma))
	if not payment.ok:
		return payment
	var mobility := str(profile.value.mobility)
	var reach := int(profile.value.range)
	var link := {"hex": str(unit.get("hex", "")), "range": reach, "mobility": mobility}
	if not _connects(state, side, link, data):
		return Result.failure("extender_source", "该格须能与补给源相连才能生成延补队")
	var next: Dictionary = state.duplicate(true)
	next.units[unit_id]["extender"] = {"range": reach, "kind": mobility}
	next["groundActivity"] = payment.value
	return Result.success(next)


## 12.7f：延补队翻回运输点数（花一半 MA）；STE 不能转换。
static func dismantle(state: Dictionary, side: String, unit_id: String, data: Dictionary) -> Dictionary:
	var guard := _assert_window(state, side)
	if not guard.ok:
		return guard
	var unit: Dictionary = (state.get("units", {}) as Dictionary).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("extender") == null:
		return Result.failure("extender_unit", "请选择本方延补队")
	if unit.get("ste") == true:
		return Result.failure("extender_ste", "特殊卡车延补队不能转换为运输点数")
	if not ste_may_convert_to_transport(side):
		return Result.failure("extender_forbidden", "苏军延补队不能转换为运输点数")
	var profile := _flip_profile(unit, data)
	if not profile.ok:
		return profile
	var payment := _flip_activity(state, unit_id, unit, data, float(profile.value.ma))
	if not payment.ok:
		return payment
	var next: Dictionary = state.duplicate(true)
	next.units[unit_id].erase("extender")
	next["groundActivity"] = payment.value
	return Result.success(next)


static func _flip_profile(unit: Dictionary, data: Dictionary) -> Dictionary:
	if TransportPoints.points(unit, data) != SeriesExtenders.REQUIRED_POINTS:
		return Result.failure("extender_points", "请选择可以翻面的 5 点运输算子")
	var definition: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {}).get(unit.get("definition", ""), {})
	var printed: Dictionary = definition.get("moveProfile", {})
	var extender: Dictionary = definition.get("extenderProfile", {})
	var reach := int(extender.get("range", 0))
	var ma := float(printed.get("allowance", 0))
	var mobility := str(printed.get("mobility", ""))
	if reach <= 0 or ma <= 0 or mobility.is_empty():
		return Result.failure("extender_profile", "该运输算子缺少已核对的延补队面或移动印值")
	return Result.success({"range": reach, "ma": ma, "mobility": mobility})


## §12.7d：本阶段翻面消耗一半印刷 MA，保留剩余 MP 供运输面后续使用。
static func _flip_activity(state: Dictionary, unit_id: String, unit: Dictionary, data: Dictionary,
		printed_ma: float) -> Dictionary:
	var activity := GroundActivity.activity_snapshot(state)
	var active: Variant = activity.get("transport")
	var continuing: bool = active is Dictionary and str(active.get("unitId", "")) == unit_id
	if (state.get("moved", []) as Array).has(unit_id) and not continuing:
		return Result.failure("extender_moved", "该运输算子本阶段已结束移动")
	var spent := float(activity.spent.get(unit_id, 0)) + SeriesExtenders.flip_cost(printed_ma)
	if spent > GroundActivity.allowance(unit, PhaseNames.MOVEMENT, data):
		return Result.failure("extender_mp", "翻面所需移动力不足")
	activity.spent[unit_id] = spent
	activity["transport"] = active if continuing else null
	return Result.success(activity)


## 12.7d：生成位置须“与卸车格相连或直接与补给源相连”——直接问补给网的同一判据。
## 战役层用 `opening.hexControl` 的聚落归属；`SupplyPosition.position` 只认 08 的
## `controlSites`/`frontControl`，在 01 这类包里会得到空源集，故这里走 `CampaignSupply.network`。
static func _connects(state: Dictionary, side: String, link: Dictionary, data: Dictionary) -> bool:
	var units: Dictionary = state.get("units", {})
	var control: Variant = state.get("hexControl")
	if not control is Dictionary:
		control = (data.get("opening", {}) as Dictionary).get("hexControl")
	var network := CampaignSupply.network(data, side, false, units, control)
	return network.can_connect_extender(link)
