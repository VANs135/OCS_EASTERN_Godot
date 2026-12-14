extends RefCounted

## 战役增援接线。日程、补给、补员及重建共用阶段窗口，由剧本定义配额差异。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Schedule := preload("res://works/third-winter/rules/reinforcement_schedule.gd")
const Arrivals := preload("res://works/third-winter/rules/campaign_arrivals.gd")
const SupplyPhase := preload("res://works/third-winter/rules/campaign_supply_phase.gd")
const ReplacementPhase := preload("res://works/third-winter/rules/campaign_replacement_phase.gd")
const RebuildPhase := preload("res://works/third-winter/rules/campaign_rebuild_phase.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const Rumania := preload("res://works/third-winter/rules/campaign_rumania.gd")
const CampaignPanzerLoss := preload("res://works/third-winter/rules/campaign_panzer_loss.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignFrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const CampaignLuftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const CampaignRvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")
const ScenarioFlags := preload("res://works/third-winter/rules/campaign_scenario_flags.gd")

## TTW 3.5c：苏军增援阶段的"在图单位进 RVGK 盒"动作。
const ENTER_RVGK := "enter-campaign-rvgk"

static var _reinforcement_rules: Dictionary = {}

const HQ_CLASS := {
	"army": "army", "pz_army": "army", "ags": "army-group",
	"corps": "corps", "pz_corps": "corps", "ss_pz_corps": "corps", "kessel": "kessel",
	"front": "front", "tank_army": "tank-army", "guard_tank_army": "tank-army",
	"guard_army": "soviet-army", "shock_army": "soviet-army",
}


static func view(data: Dictionary) -> Dictionary:
	return data.get("view", {}).get("reinforcement", {})


static func hq_class(raw: String) -> String:
	return str(HQ_CLASS.get(raw, ""))


static func schedule(data: Dictionary) -> Dictionary:
	return view(data).get("schedule", {})


static func bindings(data: Dictionary) -> Dictionary:
	return view(data).get("bindings", {})


static func rules(data: Dictionary, side: String) -> Dictionary:
	if _reinforcement_rules.is_empty():
		var loaded := JsonFile.read("res://works/third-winter/data/campaign-reinforcement-rules.json")
		if not loaded.ok:
			return {}
		_reinforcement_rules = loaded.value.document.scenarios
	var scenario: Dictionary = _reinforcement_rules.get(data.get("scenarioId", ""), {})
	var side_rules: Dictionary = scenario.get(side, {}).duplicate()
	side_rules["ordinaryAwardDivisor"] = maxi(1, int(scenario.get("ordinaryAwardDivisor", 1)))
	return side_rules


## 当窗订单：标了 `optional` 的条目只有在玩家启用对应可选规则后才进入日程。
## 数据里 `optional` 是规则号（如 "4.1"），未启用即等于这本剧本没有这批增援。
static func due(data: Dictionary, turn: int, side: String, enabled_optional: Array = []) -> Array:
	var orders := Schedule.due(schedule(data), turn, side)
	var kept := []
	for raw: Variant in orders:
		if not raw is Dictionary:
			continue
		var order: Dictionary = raw
		var tag := str(order.get("optional", ""))
		if tag == "" or enabled_optional.has(tag):
			kept.append(order)
	return kept


static func outstanding(progress_list: Array) -> Array:
	return Schedule.outstanding(progress_list)


static func _applicable_orders(state: Dictionary, data: Dictionary, side: String) -> Array:
	var orders := due(data, int(state.get("turn", 1)), side, state.get("optionalRules", []))
	if side != "axis" or not state.get("rumaniaSurrendered", false):
		return orders
	return orders.filter(func(order: Dictionary) -> bool:
		return not Rumania.is_rumanian(data, str(order.get("definition", ""))))


## 供视图和关闭前检查共用；ready 条目带 candidates，补给点条目带 supply。
static func progress(state: Dictionary, data: Dictionary, side: String) -> Array:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var orders := _applicable_orders(state, data, side)
	var base := Schedule.progress(orders, window, bindings(data), state.get("opening", {}).get("units", {}))
	var supply := _supply_index(data)
	var sites := _sites(state, data, side, _needs_airbase(orders))
	var enemy := _enemy_hexes(state, side)
	var active := _active_aircraft(state)
	var available := _available(data)
	# 补给点条目的落点表与本单内容无关，按方算一次即可：detrainable/enemy 都要扫全图，
	# 原先在循环里逐单重算，274 条日程时会拖成秒级。
	var supply_hexes: Dictionary = {}
	var supply_hexes_ready := false
	var result := []
	for entry: Variant in base:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var order := Schedule.find_order(orders, str(item.get("id", "")))
		var order_id := str(item.get("id", ""))
		if str(order.get("counterKind", "")) == "marker":
			# 标记没有战斗值，也不进地图格；但已结算的单不能翻回 ready，否则会反复结算。
			if str(item.get("status", "")) != "settled":
				item["status"] = "ready"
				item["marker"] = true
			result.append(item)
			continue
		if supply.has(order_id) and str(item.get("status", "")) != "settled":
			item["status"] = "ready"
			item["supply"] = int(supply[order_id].get("sp", 0))
			if not supply_hexes_ready:
				supply_hexes = _supply_hexes(state, data, side)
				supply_hexes_ready = true
			item["candidates"] = supply_hexes.duplicate()
			if (item.candidates as Dictionary).is_empty():
				item["status"] = "no-destination"
		elif str(item.get("status", "")) == "ready":
			if Arrivals.withdraws(order):
				item["withdraw"] = true
			elif Arrivals.supports(order):
				var off_map := Arrivals.off_map_kind(order)
				if off_map != "":
					item["offMap"] = off_map
					item["candidates"] = {}
				else:
					item["candidates"] = Arrivals.candidates(order, side, sites, enemy, active, available,
						_graph(data))
					var roll := Arrivals.variable_roll(order)
					if not roll.is_empty():
						item["variable"] = roll
					if not Arrivals.quantity_spec(order).is_empty():
						item["quantity"] = true
					# 掷骰到达先掷骰再要落点：没掷骰就不能用“没有到达格”把单压住。
					if (item.candidates as Dictionary).is_empty() and roll.is_empty() \
							and Arrivals.quantity_spec(order).is_empty():
						item["status"] = "no-destination"
			else:
				item["status"] = "unsupported"
		result.append(item)
	return result


## 增援/补员动作的统一入口；放置完成后检查苏军是否已进入航空队 HQ 10 格内。
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var result := _apply(state, actor, action, data)
	if result.get("ok", false):
		var next: Dictionary = result.value
		CampaignLuftflotte.enforce(next, data)
		result["value"] = next
	return result


static func _apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == "complete-campaign-reinforcement-opening":
		return Result.failure("campaign_reinforcement_opening_closed", "增援开局已经关闭")
	if kind != "execute-scheduled-reinforcement" and kind != "complete-scheduled-reinforcements" \
			and kind != "enable-campaign-optional-rule" \
			and kind != "roll-campaign-supply" and kind != "place-campaign-supply" \
			and kind != SupplyPhase.FORFEIT \
			and kind != "roll-campaign-replacements" and kind != "roll-campaign-special-replacement" \
			and kind != CampaignPanzerLoss.TYPE_ROLL and kind != CampaignPanzerLoss.TYPE_CHOOSE \
			and kind != Rumania.TYPE_ROLL \
			and kind != ENTER_RVGK \
			and not RebuildPhase.ACTION_TYPES.has(kind):
		return Result.failure("campaign_action_unavailable", "这项增援操作尚未迁移")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("campaign_reinforcement_not_due", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_reinforcement_wrong_side", "只有当前行动方可以执行增援日程")
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) not in ["ordinary", "closing"]:
		return Result.failure("campaign_reinforcement_not_due", "当前不是常规增援")
	if kind == CampaignPanzerLoss.TYPE_ROLL or kind == CampaignPanzerLoss.TYPE_CHOOSE:
		return CampaignPanzerLoss.apply(state, actor, action, data)
	if CampaignPanzerLoss.pending(state):
		return Result.failure("campaign_panzer_loss_pending", "先选定 2.4c 的装甲损失单位")
	var window: Dictionary = reinforcement.get("window", {})
	var segment := str(window.get("segment", ""))
	if segment in ["variable-replacements", "rebuild-consolidate"]:
		if kind == Rumania.TYPE_ROLL:
			return Rumania.roll(state, actor, data)
		if Rumania.due(state, actor):
			return Result.failure("rumania_check_required", "先掷本回合的罗马尼亚崩溃检查")
	if segment == "supply":
		return SupplyPhase.apply(state, actor, action, data)
	if segment == "variable-replacements":
		return ReplacementPhase.apply(state, actor, action, data)
	if segment == "rebuild-consolidate" or str(reinforcement.get("stage", "")) == "closing":
		return RebuildPhase.apply(state, actor, action, data)
	if segment != "scheduled":
		return Result.failure("campaign_reinforcement_wrong_segment", "当前不是增援日程段")
	if kind == "complete-scheduled-reinforcements":
		return _complete(state, actor, data)
	if kind == ENTER_RVGK:
		return _enter_rvgk(state, actor, action, data)
	if kind == "enable-campaign-optional-rule":
		return _enable_optional(state, actor, action, data)
	return _execute(state, actor, action, data, window)


## TTW 4.1 这类"可选规则"：玩家在增援段明示启用后，对应批次才进日程；
## 启用 4.1 当场给苏军记 +2 胜利点（5.0 的苏军分数方向为正）。
static func _enable_optional(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var rule := str(action.get("rule", ""))
	if rule == "":
		return Result.failure("campaign_optional_unknown", "请给出要启用的可选规则号")
	var enabled: Array = (state.get("optionalRules", []) as Array).duplicate()
	if enabled.has(rule):
		return Result.failure("campaign_optional_enabled", "可选规则 %s 已经启用" % rule)
	if not optional_rules(data).has(rule):
		return Result.failure("campaign_optional_unknown", "本剧本数据里没有可选规则 %s" % rule)
	enabled.append(rule)
	var next: Dictionary = state.duplicate(true)
	next["optionalRules"] = enabled
	if rule == "4.1":
		CampaignVictory.credit(next, "optional_4_1", 2, "Operation Margarethe", "optional-4.1")
	return Result.success(next)


## 数据里出现过的可选规则号（按日程条目上的 `optional` 字段收）。
static func optional_rules(data: Dictionary) -> Array:
	var rules := {}
	var root: Dictionary = schedule(data)
	for turn: Variant in root:
		var window: Variant = root[turn]
		if not window is Dictionary:
			continue
		for side: Variant in (window as Dictionary):
			var list: Variant = (window as Dictionary)[side]
			if not list is Array:
				continue
			for raw: Variant in list:
				if raw is Dictionary and str((raw as Dictionary).get("optional", "")) != "":
					rules[str((raw as Dictionary).optional)] = true
	var result := []
	for key: String in rules:
		result.append(key)
	# TTW 4.0：4.2 不依赖兵力表，任何剧本都可启用，所以不靠日程条目带出来。
	for rule: String in OptionalRules.NO_FORCE_RULES:
		if not result.has(rule):
			result.append(rule)
	result.sort()
	return result


## 某条可选规则最早可在哪一回合启用（原文 "on or after this turn"）；包里没有则返回 0。
static func optional_rule_turn(data: Dictionary, rule: String) -> int:
	# 21.2 / HR-7 是开局前的双方约定，只在第 1 回合的增援窗口给入口。
	if rule in OptionalRules.SERIES_RULES:
		return 1
	var earliest := 0
	var root: Dictionary = schedule(data)
	for turn: Variant in root:
		var window: Variant = root[turn]
		if not window is Dictionary:
			continue
		for side: Variant in (window as Dictionary):
			var list: Variant = (window as Dictionary)[side]
			if not list is Array:
				continue
			for raw: Variant in list:
				if raw is Dictionary and str((raw as Dictionary).get("optional", "")) == rule:
					var number := int(turn)
					if earliest == 0 or number < earliest:
						earliest = number
	return earliest


static func _execute(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		window: Dictionary) -> Dictionary:
	var order_id := str(action.get("orderId", ""))
	var order := Schedule.find_order(_applicable_orders(state, data, actor), order_id)
	if order.is_empty():
		return Result.failure("campaign_reinforcement_not_due", "这条增援令不属于本回合本方")
	var item := _status_of(state, data, order, actor)
	if str(item.get("status", "")) == "settled":
		return Result.failure("campaign_reinforcement_settled", "这条增援令已经结算")
	if str(item.get("status", "")) != "ready":
		return Result.failure("campaign_reinforcement_not_ready", "这条增援令尚不可执行：%s"
			% str(item.get("status", "")))
	var next: Dictionary = state.duplicate(true)
	if item.get("marker", false):
		_settle(next, order_id)
		return Result.success(next)
	if item.has("supply"):
		return _place_supply(next, actor, order, item, action)
	if item.get("withdraw", false):
		return _withdraw(next, actor, order)
	if item.get("offMap"):
		return _place_off_map(next, actor, order, item, action, data)
	if not Arrivals.quantity_spec(order).is_empty():
		return _place_quantity(next, actor, order, item, action, data)
	return _place_arrival(next, actor, order, item, action, data)


## 撤编令不需要到达格：把该编成已在地图上的算子撤走，再结算该单。
## 首日就撤的编成可能从未上过图，此时只结算。
static func _withdraw(state: Dictionary, actor: String, order: Dictionary) -> Dictionary:
	var definition_id := str(order.get("definition", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var removed := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != actor or str(unit.get("definition", "")) != definition_id:
			continue
		removed.append(id)
	for id: String in removed:
		units.erase(id)
	_settle(state, str(order.id))
	return Result.success(state)


static func _place_arrival(state: Dictionary, actor: String, order: Dictionary, item: Dictionary,
		action: Dictionary, data: Dictionary) -> Dictionary:
	var roll := Arrivals.variable_roll(order)
	if not roll.is_empty():
		var draw := Rng.roll_1d6(state.get("rng", {}))
		if not draw.ok:
			return draw
		state["rng"] = draw.value.rng
		var die := int(draw.value.value.total)
		if die < int(roll.get("min", 1)) or die > int(roll.get("max", 6)):
			# 轴心到达表 Variable 行：未中区间则本回合不来，该单按“已处理”收掉。
			_settle(state, str(order.id))
			return Result.success(state)
	var counter_ids: Array = item.get("counterIds", [])
	var input: Variant = action.get("placements")
	if not input is Array or (input as Array).size() != counter_ids.size():
		return Result.failure("campaign_reinforcement_bad_placement", "必须为这条增援令的每枚算子指定到达格")
	var candidates: Dictionary = item.get("candidates", {})
	var used := {}
	var placed := {}
	for raw: Variant in input:
		if not raw is Dictionary:
			return Result.failure("campaign_reinforcement_bad_placement", "到达格格式不正确")
		var placement: Dictionary = raw
		var counter_id := str(placement.get("counterId", ""))
		var hex := str(placement.get("hex", ""))
		if not counter_ids.has(counter_id) or placed.has(counter_id):
			return Result.failure("campaign_reinforcement_bad_placement", "必须恰好放置这条增援令绑定的算子")
		if not candidates.has(hex):
			return Result.failure("campaign_reinforcement_bad_placement", "非法增援到达格：%s" % hex)
		var count := int(used.get(hex, 0)) + 1
		if count > int(candidates[hex]):
			return Result.failure("campaign_reinforcement_capacity", "增援到达超过空军基地活跃容量")
		used[hex] = count
		placed[counter_id] = hex
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for counter_id: String in placed:
		var definition_id := str(order.get("definition", ""))
		var definition: Dictionary = definitions.get(definition_id, {})
		if definition.is_empty():
			return Result.failure("campaign_reinforcement_missing_definition", "增援令缺少算子定义：%s" % definition_id)
		state.opening.units[counter_id] = _counter(actor, definition_id, definition, str(placed[counter_id]))
	_settle(state, str(order.id))
	return Result.success(state)


## 离图入场：进 RVGK 盒的单位当回合不上地图（TTW 3.5c），进死人堆的只入册。
## 盒由玩家指定（3.5c“放到 RVGK-1 或 RVGK-2”），不给盒号即不接受。
static func _place_off_map(state: Dictionary, actor: String, order: Dictionary, item: Dictionary,
		action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(item.get("offMap", ""))
	var box := str(action.get("box", ""))
	if kind == "rvgk" and not (box == "1" or box == "2"):
		return Result.failure("campaign_reinforcement_bad_box", "进 RVGK 盒必须指定 1 或 2 号盒")
	var counter_ids: Array = item.get("counterIds", [])
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition_id := str(order.get("definition", ""))
	var definition: Dictionary = definitions.get(definition_id, {})
	if counter_ids.is_empty():
		return Result.failure("campaign_reinforcement_bad_placement", "这条增援令没有绑定算子")
	if definition.is_empty():
		return Result.failure("campaign_reinforcement_missing_definition", "增援令缺少算子定义：%s" % definition_id)
	for raw: Variant in counter_ids:
		var counter_id := str(raw)
		var counter := _counter(actor, definition_id, definition, "")
		if kind == "rvgk":
			counter["rvgkBox"] = box
			# 3.5d：本回合进盒的单位不得同回合放出。
			counter["rvgkTurn"] = int(state.get("turn", 1))
		else:
			counter["deadPile"] = true
		state.opening.units[counter_id] = counter
	_settle(state, str(order.id))
	return Result.success(state)


## 掷骰定额到达：掷 1d6 减固定值得到入场份数，落点取玩家指定格（须在候选内）。
## 份数为 0 时本单按“已处理”收掉，不产出算子。
static func _place_quantity(state: Dictionary, actor: String, order: Dictionary, item: Dictionary,
		action: Dictionary, data: Dictionary) -> Dictionary:
	var spec := Arrivals.quantity_spec(order)
	var draw := Rng.roll_1d6(state.get("rng", {}))
	if not draw.ok:
		return draw
	state["rng"] = draw.value.rng
	var count := maxi(int(draw.value.value.total) - int(spec.get("subtract", 0)), 0)
	if count == 0:
		_settle(state, str(order.id))
		return Result.success(state)
	var candidates: Dictionary = item.get("candidates", {})
	var hex := ""
	var input: Variant = action.get("placements")
	if input is Array and not (input as Array).is_empty() and (input as Array)[0] is Dictionary:
		hex = str(((input as Array)[0] as Dictionary).get("hex", ""))
	if hex == "" or not candidates.has(hex):
		return Result.failure("campaign_reinforcement_bad_placement", "非法增援到达格：%s" % hex)
	var definition_id := str(spec.get("counter", ""))
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(definition_id, {})
	if definition.is_empty():
		return Result.failure("campaign_reinforcement_missing_definition", "增援令缺少算子定义：%s" % definition_id)
	var order_id := str(order.id)
	for index in count:
		var counter_id := "%s#%d" % [order_id, index + 1]
		state.opening.units[counter_id] = _counter(actor, definition_id, definition, hex)
	_settle(state, order_id)
	return Result.success(state)


static func _place_supply(state: Dictionary, actor: String, order: Dictionary, item: Dictionary,
		action: Dictionary) -> Dictionary:
	var hex := str(action.get("hex", ""))
	var candidates: Dictionary = item.get("candidates", {})
	if hex == "" or not candidates.has(hex):
		return Result.failure("campaign_reinforcement_bad_placement", "非法补给点到达格：%s" % hex)
	var tokens := int(item.get("supply", 0)) * 4
	if tokens <= 0:
		return Result.failure("campaign_reinforcement_bad_placement", "补给点数量不合法")
	CampaignSupply.credit_dump(state, actor, hex, tokens)
	_settle(state, str(order.id))
	return Result.success(state)


## TTW 3.5c：苏军增援阶段，标记 20 格内且能用战略模式走到的在图单位可以整编进盒；
## 进盒不花燃料，编内卡车保持当前载量，记下入盒回合（同回合不得再放出）。
static func _enter_rvgk(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	if actor != "soviet":
		return Result.failure("campaign_rvgk_side_only", "3.5c 只有苏军能把单位放进 RVGK 盒")
	var box_id := str(action.get("box", action.get("boxId", "")))
	var raw_ids: Variant = action.get("unitIds", [])
	if box_id == "" or not raw_ids is Array or (raw_ids as Array).is_empty():
		return Result.failure("campaign_rvgk_empty", "请选择要进盒的 RVGK 盒与单位")
	return CampaignRvgk.enter(state, data, box_id, raw_ids, "soviet")


## 3.5c 的候选清单：在图的苏军单位里，距该盒标记 20 格内且战略模式可达的那些。
static func rvgk_enter_candidates(state: Dictionary, data: Dictionary, box_id: String) -> Array:
	var marker := CampaignRvgk.marker_hex(state, data, box_id)
	if marker == "":
		return []
	var result := []
	# 阻挡格与标记格追溯在同一次扫描内只用算一遍：01 有上千个单位，逐单位重建补给网会卡死界面。
	var ctx := CampaignRvgk.reach_context(state, data, "soviet", marker)
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "soviet" or CampaignRvgk.in_box(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if not CampaignRvgk._within(data, marker, hex, CampaignRvgk.ENTER_RANGE):
			continue
		if not CampaignRvgk.strat_reachable(state, data, hex, marker, "soviet", id, null, ctx):
			continue
		result.append(id)
	result.sort()
	return result


## 入盒动作的成组方案：编队只有全部在图成员都够格才整编给出；独立单位逐个给出。
static func rvgk_enter_groups(state: Dictionary, data: Dictionary, box_id: String) -> Array:
	var candidates := rvgk_enter_candidates(state, data, box_id)
	if candidates.is_empty():
		return []
	var allowed := {}
	for id: String in candidates:
		allowed[id] = true
	var by_formation := {}
	var singles := []
	for id: String in candidates:
		var unit: Dictionary = state.opening.units[id]
		var formation := str(unit.get("formation", ""))
		if formation == "":
			singles.append([id])
			continue
		var list: Array = by_formation.get(formation, [])
		list.append(id)
		by_formation[formation] = list
	var groups := []
	for formation: String in by_formation:
		var complete := true
		for other_id: String in state.get("opening", {}).get("units", {}):
			var other: Dictionary = state.opening.units[other_id]
			if str(other.get("formation", "")) != formation or str(other.get("side", "")) != "soviet":
				continue
			if CampaignRvgk.in_box(other) or str(other.get("hex", "")) == "":
				continue
			if not allowed.has(other_id):
				complete = false
				break
		if complete:
			groups.append(by_formation[formation])
	groups.append_array(singles)
	return groups


static func _complete(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	if CampaignPanzerLoss.required(state, data, actor) and not CampaignPanzerLoss.completed(state):
		return Result.failure("campaign_panzer_loss_required", "先完成本回合的 2.4c 装甲损失检定")
	if actor == "soviet":
		var front_checked := CampaignFrontBoundary.validate_minimum(state, data)
		if not front_checked.ok:
			return front_checked
		# 3.5b：低于最低保有量时，"第一个可补的机会"就是本回合能整编入盒的那一刻。
		var due := CampaignRvgk.minimum_due(state, data)
		if due != "":
			return Result.failure("campaign_rvgk_minimum_due", due)
	var outstanding := Schedule.outstanding(progress(state, data, actor))
	if not outstanding.is_empty():
		return Result.failure("campaign_reinforcement_outstanding",
			"增援日程仍有 %d 条未结算" % outstanding.size())
	var next: Dictionary = state.duplicate(true)
	var scheduled := ReplacementPhase.credit_scheduled(next, actor, data)
	if not scheduled.ok:
		return scheduled
	# 1.7：固定补给剧本的首回合补给已在初设中部署，直接进补员段，不再要求掷表。
	var segment := "supply"
	var supply_rule := rules(data, actor)
	if int(next.get("turn", 1)) == 1 and supply_rule.has("fixedSupplySp"):
		segment = ScenarioFlags.after_supply_segment(data, actor)
	# 段切换不能清掉已结算清单：已放置的算子已在册，重算会退化成 counter-unavailable。
	next.reinforcement.window = {"settledOrders": next.reinforcement.window.get("settledOrders", []),
		"segment": segment, "supplyAward": null,
		"replacementAward": null, "specialReplacements": [],
		"rolls": next.reinforcement.window.rolls}
	return Result.success(next)


static func _settle(state: Dictionary, order_id: String) -> void:
	var settled: Array = state.reinforcement.window.get("settledOrders", [])
	if not settled.has(order_id):
		settled.append(order_id)
	state.reinforcement.window.settledOrders = settled


static func _status_of(state: Dictionary, data: Dictionary, order: Dictionary, side: String) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var order_id := str(order.get("id", ""))
	var settled := Schedule.is_settled(window, order_id)
	var supply := _supply_index(data)
	if not settled and supply.has(order_id):
		var ready := {"status": "ready", "counterIds": [],
			"supply": int(supply[order_id].get("sp", 0)),
			"candidates": _supply_hexes(state, data, side)}
		if (ready.candidates as Dictionary).is_empty():
			ready["status"] = "no-destination"
		return ready
	var base := Schedule.base_status(order, window, bindings(data), state.get("opening", {}).get("units", {}))
	if str(order.get("counterKind", "")) == "marker":
		# 已结算的标记单不再回到 ready；否则视图会一直给出同一张单。
		if settled:
			return {"status": "settled", "counterIds": []}
		return {"status": "ready", "counterIds": [], "marker": true}
	if str(base.get("status", "")) != "ready":
		return base
	if Arrivals.withdraws(order):
		base["withdraw"] = true
		return base
	if not Arrivals.supports(order):
		base["status"] = "unsupported"
		return base
	var off_map := Arrivals.off_map_kind(order)
	if off_map != "":
		base["offMap"] = off_map
		base["candidates"] = {}
		return base
	base["candidates"] = Arrivals.candidates(order, side,
		_sites(state, data, side, str(order.get("counterKind", "")) == "aircraft"), _enemy_hexes(state, side),
		_active_aircraft(state), _available(data), _graph(data))
	var roll := Arrivals.variable_roll(order)
	if not roll.is_empty():
		base["variable"] = roll
	if not Arrivals.quantity_spec(order).is_empty():
		base["quantity"] = true
	if (base.candidates as Dictionary).is_empty() and roll.is_empty() \
			and Arrivals.quantity_spec(order).is_empty():
		base["status"] = "no-destination"
	return base


## 只有飞机到达才需要空军基地落点。没有飞机单时跳过 47–59 个空军基地的 trace 覆盖，
## 避免每次打开增援面板都白算一遍全图轮式覆盖。
static func _needs_airbase(orders: Array) -> bool:
	for order: Variant in orders:
		if order is Dictionary and str((order as Dictionary).get("counterKind", "")) == "aircraft":
			return true
	return false


## 落点表只服务当前行动方：`progress`/`_status_of` 都按 side 取单，
## 把对方空军基地也算进来会白建一份全图覆盖（01 每份约 0.8 秒）。
static func _sites(state: Dictionary, data: Dictionary, owner: String, need_airbase := true) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var detrainable := CampaignSupply.detrainable_hexes(data, units)
	var network: Variant = null
	var sites := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("kind", "")) != "hq":
			continue
		var side := str(unit.get("side", ""))
		var hex := str(unit.get("hex", ""))
		if hex == "" or side != owner:
			continue
		var klass := hq_class(str(unit.get("hqKind", "")))
		if side == "soviet" and klass == "front":
			sites.append({"kind": "front-hq", "side": side, "hex": hex})
		elif side == "axis" and (klass == "army" or klass == "army-group"):
			sites.append({"kind": "army-hq" if klass == "army" else "army-group-hq",
				"side": side, "hex": hex, "detrainable": detrainable.has(hex)})
	if not need_airbase:
		return sites
	for base: Variant in state.get("opening", {}).get("airBases", []):
		if not base is Dictionary:
			continue
		var airbase: Dictionary = base
		var side := str(airbase.get("side", ""))
		var hex := str(airbase.get("hex", ""))
		if hex == "" or side == "" or side != owner:
			continue
		if network == null:
			network = CampaignSupply.network_for(state, data, side)
			# 逐空军基地问 has_trace 会每格重走 HQ/源头判定；先把该方的轮式覆盖算一遍，
			# 之后全是字典查找。01 的轴心方 59 个空军基地原来要 1.8 秒。
			(network as RefCounted).prepare_trace_coverage("wheel")
		sites.append({"kind": "airbase", "side": side, "hex": hex,
			"level": int(airbase.get("level", 0)),
			"inTrace": (network as RefCounted).has_trace(hex, "wheel")})
	return sites


static func _enemy_hexes(state: Dictionary, side: String) -> Dictionary:
	var result := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			result[hex] = true
	return result


static func _active_aircraft(state: Dictionary) -> Dictionary:
	var result := {}
	for piece: Variant in state.get("opening", {}).get("pieces", []):
		if not piece is Dictionary:
			continue
		var plane: Dictionary = piece
		if str(plane.get("kind", "")) != "aircraft" or plane.get("active") != true:
			continue
		var location: Dictionary = plane.get("location", {})
		if str(location.get("kind", "")) != "hex":
			continue
		var hex := str(location.get("hex", ""))
		result[hex] = int(result.get(hex, 0)) + 1
	return result


static func _supply_index(data: Dictionary) -> Dictionary:
	var result := {}
	for entry: Variant in view(data).get("supplyOrders", []):
		if entry is Dictionary:
			result[str((entry as Dictionary).get("orderId", ""))] = entry
	return result


static func _supply_hexes(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var result := {}
	var detrainable := CampaignSupply.detrainable_hexes(data, state.get("opening", {}).get("units", {}))
	var enemy := _enemy_hexes(state, side)
	for hex: String in detrainable:
		if not enemy.has(hex):
			result[hex] = 1
	return result


static func _graph(data: Dictionary) -> Dictionary:
	return data.get("view", {}).get("mapGraph", {})


static func _available(data: Dictionary) -> Dictionary:
	var result := {}
	for hex: Variant in data.get("hexIds", []):
		result[str(hex)] = true
	return result


static func _counter(side: String, definition_id: String, definition: Dictionary, hex: String) -> Dictionary:
	var move_value: Variant = definition.get("moveProfile")
	var move: Dictionary = move_value if move_value is Dictionary else {}
	var stats_value: Variant = definition.get("combatStats")
	var combat_stats: Dictionary = stats_value if stats_value is Dictionary else {}
	var abilities_value: Variant = definition.get("abilities")
	var abilities: Array = abilities_value if abilities_value is Array else []
	var kind := str(definition.get("kind", ""))
	var hq_kind := str(definition.get("hqKind", ""))
	var kessel := hq_kind == "kessel"
	var headquarters := kind == "hq"
	var artillery := kind == "land" and typeof(combat_stats.get("barrage")) in [TYPE_INT, TYPE_FLOAT]
	var throw_range: Variant = combat_stats.get("dropRange")
	var re_value: Variant = definition.get("re")
	var attack := int(combat_stats.get("attack", 0)) if typeof(combat_stats.get("attack")) in [TYPE_INT, TYPE_FLOAT] else 0
	var strength := 0
	if headquarters:
		strength = 2 if kessel else 5
	elif artillery:
		strength = 1
	elif attack > 0:
		strength = attack
	var counter := {
		"side": side, "definition": definition_id, "hex": hex, "kind": kind,
		"printedRe": 0.0 if re_value == null else float(re_value),
		"stepsLost": 0, "combat": kind == "land" or kind == "hq",
		"mobility": str(move.get("mobility", "leg")), "allowance": int(move.get("allowance", 0)),
		"actionRating": int(combat_stats.get("artRange", 0) if combat_stats.get("artRange") != null else 0),
		"strength": strength,
		"attackCapable": kind == "land" and attack > 0 and combat_stats.get("defensiveOnly") != true and not artillery,
		"fueled": false, "abilities": abilities, "category": definition.get("category"),
		"combatClass": str(definition.get("combatClass", "other")),
		"antiTank": int(definition.get("antiTank", 0)),
	}
	if kind == "hq":
		counter["hqKind"] = hq_kind
		counter["traceDrawMobility"] = "leg" if kessel else "wheel"
		if typeof(throw_range) == TYPE_INT or typeof(throw_range) == TYPE_FLOAT:
			counter["headquarters"] = {"throwRange": int(throw_range),
				"mobility": "leg" if kessel else "wheel", "kessel": kessel}
	return counter
