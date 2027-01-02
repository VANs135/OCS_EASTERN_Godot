extends RefCounted

const Catalog := preload("res://works/smolensk/data/catalog.gd")
const Opening := preload("res://works/smolensk/runtime/opening.gd")
const AirBasing := preload("res://works/smolensk/runtime/air_basing.gd")
const Board := preload("res://works/smolensk/runtime/board.gd")
const Rules := preload("res://works/smolensk/rules/ruleset.gd")
const Options := preload("res://works/smolensk/rules/options.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Victory := preload("res://works/smolensk/rules/victory.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const TurnMachine := preload("res://scripts/rules/series/turn_machine.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const BulkFuel := preload("res://works/smolensk/runtime/bulk_fuel.gd")
const SetupPlacement := preload("res://works/smolensk/runtime/setup_placement.gd")
const StackMovement := preload("res://works/smolensk/runtime/stack_movement.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const Fog := preload("res://scripts/rules/series/fog_of_war.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const AirPlanning := preload("res://works/smolensk/runtime/air_planning.gd")
const Arrivals := preload("res://works/smolensk/runtime/arrivals.gd")
const VariableReinforcement := preload("res://works/smolensk/runtime/variable_reinforcement.gd")
const SpecialRepl := preload("res://works/smolensk/runtime/special_repl.gd")
const Rebuild := preload("res://works/smolensk/runtime/rebuild.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")
const AxisRules := preload("res://works/smolensk/rules/axis_rules.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const TransportActions := preload("res://scripts/rules/series/actions/transport_points_actions.gd")
const ExtenderActions := preload("res://scripts/rules/series/actions/extender_actions.gd")
const RailActions := preload("res://scripts/rules/series/actions/rail_actions.gd")
const AirbaseActions := preload("res://scripts/rules/series/actions/airbase_actions.gd")
const HedgehogActions := preload("res://scripts/rules/series/actions/hedgehog_actions.gd")
const DumpBlowActions := preload("res://scripts/rules/series/actions/dump_blow_actions.gd")
const AirRefitActions := preload("res://scripts/rules/series/actions/air_refit_actions.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const AirMissionActions := preload("res://scripts/rules/series/actions/air_mission_actions.gd")
const AirMissionFlow := preload("res://scripts/rules/series/actions/air_mission_flow.gd")
const AirInterception := preload("res://scripts/rules/series/air_interception.gd")
const ModeActions := preload("res://scripts/rules/series/actions/mode_actions.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const MovementActions := preload("res://scripts/rules/series/actions/movement_actions.gd")
const ConsolidationActions := preload("res://scripts/rules/series/actions/consolidation_actions.gd")
const BreakoutActions := preload("res://scripts/rules/series/actions/breakout_actions.gd")
const BreakdownActions := preload("res://scripts/rules/series/actions/breakdown_actions.gd")

var catalog: Dictionary
var scenario: Dictionary
var compiled: Dictionary
var board: RefCounted
var state: Dictionary
var _range_cache := {}
var _panzer_path: Array = []


static func start(seed: int, scenario_id := "", options := {}) -> Dictionary:
	var data := Catalog.load_catalog()
	if not data.ok:
		return data
	var intro_id := scenario_id
	if intro_id.is_empty():
		for row: Dictionary in data.value.registry:
			if data.value.manifests[row.scenarioId].data.victoryProfile == "intro":
				intro_id = row.scenarioId
				break
	var intro := Catalog.scenario_data(data.value, intro_id)
	if not intro.ok:
		return intro
	var setup: Dictionary = intro.value.get("effectiveSetup", intro.value.scenario.get("setup", {}))
	var forbidden := bool(setup.get("optionalRulesForbidden", false))
	var resolved := Options.resolve({} if forbidden else options)
	var judges := Rules.compile(Options.compile_options(resolved))
	if not judges.ok:
		return judges
	var opening := Opening.create(data.value, intro.value, seed)
	if not opening.ok:
		return opening
	var game: RefCounted = (load("res://works/smolensk/runtime/match.gd") as GDScript).new()
	game.catalog = data.value
	game.scenario = intro.value
	game.compiled = judges.value
	game.board = Board.new(data.value, intro.value, game.rule_data())
	game.state = opening.value
	game.state["moving"] = []
	game.state["stopped"] = {}
	var initial_caches := int(setup.get("supplyCache", game.rule_data().map.initialSupplyCaches))
	game.state["supplyCaches"] = {"axis": initial_caches, "soviet": initial_caches}
	var campaign: bool = not bool(intro.value.scenario.get("singlePlayerTurn", false))
	game.state["setupFinished"] = not campaign
	game.state["setupConfirmed"] = []
	game.state["setupSide"] = str(intro.value.manifest.setup.get("first", intro.value.scenario.get("setupFirst", "soviet"))) if campaign else ""
	if not campaign:
		game.state["setupEffectsApplied"] = true
	game.state["refittedBases"] = {}
	game.state["airMissions"] = {}
	game.state["airSegment"] = "movement"
	game.state["airMissionFlow"] = {}
	game.state["replHoldings"] = {
		"axis": {"ftr": 0, "tac": 0, "pax": 0, "eq": 0},
		"soviet": {"ftr": 0, "tac": 0, "pax": 0, "eq": 0},
	}
	game.state["variableRepl"] = {}
	game.state["variableExitResolved"] = false
	game.state["replSupplyPending"] = {"axis": 0, "soviet": 0}
	game.state["supplyTrainPending"] = {"axis": 0, "soviet": 0}
	game.state["supplyGroupPending"] = {"guderian": 0, "hoth": 0}
	game.state["specialReplDone"] = {}
	game.state["specialReplResult"] = {}
	game.state["specialReplChoice"] = {}
	game.state["specialReplPending"] = {"axis": [], "soviet": []}
	game.state["options"] = resolved.duplicate(true)
	game.state["panzerDgResolved"] = {}
	game.state["mobilizationUnlocked"] = {}
	game.state["breakdownPool"] = {}
	(game.state["breakdownPool"] as Dictionary).clear()
	var pools: Dictionary = game.rule_data().map.get("breakdownPools", {})
	for side: String in ["axis", "soviet"]:
		var side_pool: Dictionary = {}
		for row: Dictionary in pools.get(side, []):
			side_pool[str(int(row.get("ar", 0)))] = int(row.get("count", 0))
		game.state["breakdownPool"][side] = side_pool
	game.state["breakdownSerial"] = {}
	game.state["breakdownWindow"] = {}
	game.state["phaseStartOrigins"] = {}
	game._snapshot_phase_origins()
	## 通规 13.3c：剧本初设的端头作为交叉口钉点保留；运行时按已换轨网络持续推导当前端头。
	game.state["_railHeadPins"] = (game.state.get("railHeads", []) as Array).duplicate()
	game.state["railHeads"] = RailActions.derive_rail_heads(game._action_context(), "axis")
	return Result.success(game)


## 续档：按存档的剧本、种子与选项重建对局骨架，再替入已校验的权威状态（不重掷开局骰）。
static func restore_saved(meta: Dictionary, saved_state: Dictionary) -> Dictionary:
	var seed_value := int(meta.get("seed", 0))
	var scenario_id := str(meta.get("scenarioId", ""))
	var options: Variant = meta.get("options", {})
	if not options is Dictionary:
		return Result.failure("save_state", "存档缺少规则选项")
	var opened := start(seed_value, scenario_id, {"resolved": options})
	if not opened.ok:
		if str(opened.get("errorCode", "")) == "smolensk:unknown-scenario":
			return Result.failure("save_scenario", "存档的剧本不在本机库内")
		return Result.failure("save_state", "无法按存档剧本与选项建立对局：%s" % str(opened.get("errorMessage", "")))
	var game: RefCounted = opened.value
	game.state = saved_state.duplicate(true)
	game.board.date = str(meta.get("date", game.board.date))
	game.board.construction_bridges = {}
	for raw: Variant in game.state.get("constructionPlacements", []):
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "bridge":
			game.board.construction_bridges[str((raw as Dictionary).get("hex", ""))] = true
	game._panzer_path = []
	game.clear_caches()
	return Result.success(game)


func is_setup_open() -> bool:
	return not bool(state.get("setupFinished", true))


func rule_data() -> Dictionary:
	return compiled.provides["smolensk.ruleData"].value


func actor() -> String:
	if is_setup_open():
		return str(state.get("setupSide", ""))
	return Phase.conducted_by(state.phase, state.phasing)


## ── 4.9a–e 战雾投影（界面只消费这份投影；绘制层不决定敌情）──

## 把盘面按观察方折算成可显示投影：本方格全见；敌方格仅公开顶牌/激活飞机/设施。
## 返回 {viewer, units: [可见算子], visibleIds, hexes: {hex: {mode, stackSizeHidden, ...}},
##       stackSizeHidden: {hex: true}}；不透露隐藏枚数。
func fog_projection(viewer: Variant = null) -> Dictionary:
	var side := str(viewer) if viewer is String and str(viewer) != "" else actor()
	var groups: Dictionary = {}
	var order: Array = []
	for raw_unit: Variant in state.units.values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if not groups.has(hex):
			groups[hex] = []
			order.append(hex)
		(groups[hex] as Array).append(unit)
	var visible_units: Array = []
	var visible_ids: Array = []
	var hexes: Dictionary = {}
	var stack_size_hidden: Dictionary = {}
	for hex: String in order:
		var rows: Array = groups[hex]
		var views: Array = Fog.units_view(rows)
		var display: Dictionary = Fog.hex_display({"viewer": side, "hex": hex, "units": views,
			"facts": {"enemyGroundUnitAdjacent": false}})
		var ids: Array = Fog.visible_unit_ids({"viewer": side, "units": views})
		hexes[hex] = {
			"mode": str(display.get("mode", "full")),
			"stackSizeHidden": bool(display.get("stackSizeHidden", false)),
			"hasZoc": bool(display.get("hasZoc", false)),
			"hedgehog": bool(display.get("hedgehog", false)),
			"visibleIds": ids.duplicate(),
		}
		if bool(display.get("stackSizeHidden", false)):
			stack_size_hidden[hex] = true
		for index: int in range(rows.size()):
			var row: Dictionary = rows[index]
			var uid := str(row.get("id", ""))
			if ids.has(uid):
				visible_units.append(row)
				if not visible_ids.has(uid):
					visible_ids.append(uid)
	return {"viewer": side, "units": visible_units, "visibleIds": visible_ids,
		"hexes": hexes, "stackSizeHidden": stack_size_hidden,
		"hiddenStacks": stack_size_hidden.keys()}


## 整叠 DG 前记下该方该格的公开顶牌；叠失去 ZOC 后仍由该顶牌充当公开可见层（4.9a）。
func _public_top_id(rows: Array) -> String:
	if rows.is_empty():
		return ""
	var views: Array = Fog.units_view(rows)
	var top: Variant = Fog.top_combat_unit_of(views)
	if top is Dictionary:
		return str((top as Dictionary).get("id", ""))
	var plane: Variant = Fog.top_active_plane_of(views)
	if plane is Dictionary:
		return str((plane as Dictionary).get("id", ""))
	return ""


func _sync_dg_tops(before_units: Dictionary) -> void:
	var after: Dictionary = state.units
	var after_stacks: Dictionary = {}
	var order: Array = []
	for raw_id: Variant in after:
		var unit: Dictionary = after[raw_id] if after[raw_id] is Dictionary else {}
		if unit.is_empty():
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var key := "%s|%s" % [str(unit.get("side", "")), hex]
		if not after_stacks.has(key):
			after_stacks[key] = []
			order.append(key)
		(after_stacks[key] as Array).append(unit)
	var before_stacks: Dictionary = {}
	for raw_id: Variant in before_units:
		var unit: Dictionary = before_units[raw_id] if before_units[raw_id] is Dictionary else {}
		if unit.is_empty():
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var key := "%s|%s" % [str(unit.get("side", "")), hex]
		if not before_stacks.has(key):
			before_stacks[key] = []
		(before_stacks[key] as Array).append(unit)
	for key: String in order:
		var hex := key.get_slice("|", 1)
		var rows: Array = after_stacks[key]
		var any_dg := false
		for unit: Dictionary in rows:
			if unit.get("disorganized", false) == true:
				any_dg = true
				break
		if not any_dg:
			continue
		var before_rows: Array = before_stacks.get(key, [])
		var was_dg := false
		for unit: Dictionary in before_rows:
			if unit.get("disorganized", false) == true:
				was_dg = true
				break
		if was_dg:
			var has_top := false
			for unit: Dictionary in rows:
				if unit.get("disorganized", false) == true and str(unit.get("dgTopHex", "")) == hex:
					has_top = true
					break
			if has_top:
				continue
		var top_id := _public_top_id(before_rows if not before_rows.is_empty() else rows)
		if top_id == "":
			top_id = _public_top_id(rows)
		if top_id == "":
			continue
		for unit: Dictionary in rows:
			if unit.get("disorganized", false) == true:
				if str(unit.get("id", "")) == top_id:
					unit["dgTopHex"] = hex
				else:
					unit.erase("dgTopHex")
	for raw_id: Variant in after:
		var unit: Dictionary = after[raw_id] if after[raw_id] is Dictionary else {}
		if unit.is_empty():
			continue
		if unit.get("disorganized", false) != true and unit.has("dgTopHex"):
			unit.erase("dgTopHex")


## 手动切方（热键 T）：只翻行动方，不改状态机进度；有待决/初设/移动中拒绝。
func switch_actor() -> Dictionary:
	if is_setup_open():
		return Result.failure("smolensk:switch-setup", "初设阶段不能手动切方")
	if str(state.outcome) != "":
		return Result.failure("smolensk:switch-outcome", "对局已结束")
	if not (state.pending as Dictionary).is_empty():
		return Result.failure("smolensk:switch-pending", "先完成当前结算")
	if not StackMovement.active(self).is_empty():
		return Result.failure("smolensk:switch-moving", "先结束当前移动")
	var before := actor()
	state.phasing = "soviet" if state.phasing == "axis" else "axis"
	clear_caches()
	_log("切方：%s → %s" % ["轴心" if before == "axis" else "苏军",
		"轴心" if actor() == "axis" else "苏军"])
	return Result.success({"actor": actor(), "previous": before})


func units_at(hex: String) -> Array:
	if hex == "":
		return []
	var result: Array = []
	for unit: Dictionary in state.units.values():
		if unit.hex == hex:
			result.append(unit)
	return result


func unit_stats(unit: Dictionary) -> Dictionary:
	var definition: Dictionary = catalog.groundUnits.get(unit.get("definitionId"), {})
	var base: Dictionary = definition.get("factors", {}).get(unit.get("mode", "combat"), {})
	var stats: Dictionary = Modes.resolve_mode_stats(base, mode_state(unit), state.phase)
	stats["range"] = int(base.get("range", 0))
	return stats


func mode_state(unit: Dictionary) -> Dictionary:
	return StandardContext.mode_state(unit)


func clear_caches() -> void:
	_range_cache.clear()


func move_budget(unit: Dictionary) -> float:
	return Activity.allowance(unit, state.phase)


func move_plan(id: String) -> Dictionary:
	if not StackMovement.active(self).is_empty() and not StackMovement.active(self).has(id):
		return StackMovement.blocked()
	if _range_cache.has(id):
		return _range_cache[id]
	var planned := MovementActions.plan_move(_action_context(), id)
	if planned.ok:
		_range_cache[id] = planned
	return planned


func _can_move(unit: Dictionary) -> bool:
	return not unit.is_empty() and state.outcome == "" and state.pending.is_empty() 		and unit.side == actor() and unit.hex != "" and unit.kind != "aircraft" and Activity.can_move(unit, state.phase) \
		and not state.get("stopped", {}).has(unit.id)


## 单枚停车 / 运输点暂停：在移动组内只移除这一枚，不改组内其它单位的移动资格。
func stop_unit(id: String) -> Dictionary:
	if not StackMovement.active(self).is_empty():
		var member := StackMovement.stop_member(self, id)
		if member.ok:
			clear_caches()
		return member
	var result := _run_action_bool(MovementActions.plan_stop(_action_context(), id))
	if result.ok:
		clear_caches()
	return result


func move_unit(id: String, target: String) -> Dictionary:
	return StackMovement.move(self, [id], target)


func _enemy_facility_at(hex: String, enemy: String) -> bool:
	return ActionSupport.enemy_facility_at(state, hex, enemy)


func arrive(unit: Dictionary, hex: String) -> void:
	var planned := MovementActions.plan_arrive(_action_context(), str(unit.get("id", "")), hex)
	if planned.ok:
		_apply_action_patch(planned.value.patch)
	else:
		unit["hex"] = hex


## 同一条通规链提供燃料的直接拖取与司令部投送资格。用户指定支取来源。
func payment_sources(unit: Dictionary, amount: int, purpose := "other") -> Array:
	return FuelActions.payment_sources(_action_context(), unit, amount, purpose)


## §12.5c 燃料 UI 只读投影：右键可用方式与各方式的可付来源/覆盖对象/费用全部由运行时判定；
## 共享层只消费这份投影做选站与确认意图，不重算资格、费用或油标有效期。
func _fuel_object(unit: Dictionary) -> Dictionary:
	return {"id": str(unit.get("id", "")), "name": str(unit.get("name", unit.get("id", ""))),
		"hex": str(unit.get("hex", ""))}


## 单一方式单枚供油资格：本阶段需油、可移动且尚未行动；批量方式仍按 BulkFuel 窗口判。
func _fuel_single_ready(unit: Dictionary) -> bool:
	if unit.is_empty() or state.outcome != "" or not (state.get("pending", {}) as Dictionary).is_empty():
		return false
	if state.get("spent", {}).has(str(unit.get("id", ""))):
		return false
	if not Fuel.needs_fuel(unit, actor(), state):
		return false
	return _can_move(unit)


func _fuel_paid(unit: Dictionary, method: String) -> bool:
	if unit.is_empty():
		return false
	match method:
		"formation":
			return str(unit.get("bulkFuel", "")) == "formation"
		"hq":
			return bool(unit.get("hqFuelPaid", false)) or str(unit.get("bulkFuel", "")) == "hq"
		"single":
			return str(unit.get("bulkFuel", "")) == "" and Fuel.has_phase_fuel(state, unit)
	return false


func _fuel_method_available(unit: Dictionary, method: String) -> bool:
	if unit.is_empty() or unit.side != actor():
		return false
	match method:
		"single":
			return _fuel_single_ready(unit)
		"formation", "hq":
			return BulkFuel.method_for(self, unit) == method
	return false


## 右键菜单只列此刻真正可用的方式：需油单位才有方式；单单位法要与可移动资格一致；
## 编队/指挥部法沿用 BulkFuel 窗口与一次支付口径。
func fuel_methods(unit_id: String) -> Array:
	var unit: Dictionary = state.units.get(unit_id, {})
	if unit.is_empty() or unit.side != actor():
		return []
	if not Fuel.needs_fuel(unit, actor(), state):
		return []
	var out: Array = []
	if _fuel_method_available(unit, "single") and not _fuel_paid(unit, "single"):
		out.append("single")
	var bulk := BulkFuel.method_for(self, unit)
	if bulk != "" and not _fuel_paid(unit, bulk):
		out.append(bulk)
	return out


## 单枚/编队/指挥部投影。source 每项带 id/hex/tokens/subject/covered（覆盖对象由运行时算定）；
## paid=true 表示该方式已经完成扣费，共享层据此显示已付款并禁止重复确认。
func fuel_projection(unit_id: String, method: String) -> Dictionary:
	var unit: Dictionary = state.units.get(unit_id, {})
	if unit.is_empty() or unit.side != actor():
		return {"ok": false, "errorCode": "smolensk:fuel-unit", "message": "只能为本方单位加油"}
	if not ["single", "formation", "hq"].has(method):
		return {"ok": false, "errorCode": "smolensk:fuel-method", "message": "未知的加油方式"}
	var paid := _fuel_paid(unit, method)
	if not paid and not _fuel_method_available(unit, method):
		return {"ok": false, "errorCode": "smolensk:fuel-method", "message": "当前不能执行这项加油操作"}
	var bulk := method != "single"
	var cost := BulkFuel.COST if bulk else Fuel.single_unit_tokens()
	var unit_label := "SP" if bulk else "T"
	var subject := _fuel_object(unit)
	var sources: Array = []
	if not paid:
		for raw: Variant in payment_sources(unit, cost, "fuel"):
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var hex := str(row.get("hex", ""))
			var covered: Array = []
			if bulk:
				for id: String in BulkFuel.coverage(self, unit, method, hex):
					var member: Dictionary = state.units.get(id, {})
					if not member.is_empty():
						covered.append(_fuel_object(member))
			else:
				covered.append(subject.duplicate(true))
			var subject_name := "补给站"
			var carrier: Dictionary = state.units.get(str(row.get("id", "")), {})
			if not carrier.is_empty():
				subject_name = str(carrier.get("name", subject_name))
			sources.append({"id": str(row.get("id", "")), "hex": hex,
				"tokens": int(row.get("tokens", 0)), "subject": subject_name, "covered": covered})
	return {"ok": true, "method": method, "rule": "12.5c", "cost": cost,
		"costLabel": "%d %s" % [cost, unit_label], "unitLabel": unit_label,
		"subject": subject, "targets": [subject.duplicate(true)], "sources": sources, "paid": paid}


func fuel_batch_targets(unit_ids: Variant) -> Array:
	var out: Array = []
	if not unit_ids is Array:
		return out
	for raw: Variant in (unit_ids as Array):
		var id := str(raw)
		if id == "" or out.has(id):
			continue
		if _fuel_single_ready(state.units.get(id, {})):
			out.append(id)
	return out


## 批量供油（Ctrl+U）：仅收当前需要且可逐枚供油的单位；同一来源须对每一枚都足额可达，
## 覆盖对象为整批受供单位。逐枚扣 1T 的落盘仍由会话逐条走单枚规则链。
func fuel_batch_projection(unit_ids: Variant) -> Dictionary:
	var targets: Array = fuel_batch_targets(unit_ids)
	if targets.is_empty():
		return {"ok": false, "errorCode": "smolensk:fuel-target", "message": "所选单位当前无需或不能逐枚供油"}
	var objects: Array = []
	for id: String in targets:
		objects.append(_fuel_object(state.units[id]))
	var cost := Fuel.single_unit_tokens() * targets.size()
	var common: Dictionary = {}
	var order: Array = []
	for index: int in range(targets.size()):
		var rows: Array = payment_sources(state.units[targets[index]], cost, "fuel")
		var allowed := {}
		for raw: Variant in rows:
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var id := str(row.get("id", ""))
			allowed[id] = true
			if index == 0:
				common[id] = row
		if index == 0:
			for raw: Variant in rows:
				if raw is Dictionary:
					order.append(str((raw as Dictionary).get("id", "")))
		else:
			order = order.filter(func(id: String) -> bool: return allowed.has(id))
	var sources: Array = []
	for id: String in order:
		var row: Dictionary = common.get(id, {})
		var subject_name := "补给站"
		var carrier: Dictionary = state.units.get(id, {})
		if not carrier.is_empty():
			subject_name = str(carrier.get("name", subject_name))
		sources.append({"id": id, "hex": str(row.get("hex", "")),
			"tokens": int(row.get("tokens", 0)), "subject": subject_name,
			"covered": objects.duplicate(true)})
	return {"ok": true, "method": "batch", "rule": "12.5c", "cost": cost,
		"costLabel": "%d T" % cost, "unitLabel": "T", "subject": {},
		"targets": objects, "targetIds": targets, "sources": sources, "paid": false}


## ── §12 补给阶段只读投影（共享补给 UI 的权威输入）──
## 是否断补、可支付来源与费用、待恢复清单、可吃缓存项、损耗待办与账本都在这里由运行时判定；
## 共享层只消费本投影，不重算规则、不写权威状态。
func _supply_unit_rows(ids: Variant) -> Array:
	var out: Array = []
	if not ids is Array:
		return out
	for raw_id: Variant in ids:
		var unit: Dictionary = state.units.get(str(raw_id), {}) if state.units.get(str(raw_id), {}) is Dictionary else {}
		if unit.is_empty():
			continue
		out.append({"id": str(unit.get("id", "")), "name": str(unit.get("name", "")),
			"hex": str(unit.get("hex", "")), "steps": int(unit.get("steps", 0)),
			"stepsLost": int(unit.get("stepsLost", 0)),
			"re": maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0)))})
	return out


func _supply_payment_rows(payments: Variant, default_cost: int) -> Array:
	var raw_rows: Array = payments if payments is Array else []
	var counts: Dictionary = {}
	var staged: Array = []
	for raw_row: Variant in raw_rows:
		if not raw_row is Dictionary:
			continue
		var source: Dictionary = (raw_row as Dictionary).duplicate(true)
		var sid := str(source.get("id", ""))
		var hex := str(source.get("hex", ""))
		counts[hex] = int(counts.get(hex, 0)) + 1
		var cost := int(source.get("cost", default_cost))
		if cost < 0:
			cost = default_cost
		var tokens := int(source.get("tokens", 0))
		var subject := str(source.get("subject", ""))
		if subject == "":
			if state.dumps.has(sid):
				subject = "补给站"
			elif state.units.has(sid):
				subject = str((state.units[sid] as Dictionary).get("name", "运输载货"))
			else:
				subject = "补给来源"
		staged.append({"id": sid, "hex": hex, "tokens": tokens, "cost": cost,
			"subject": subject, "affordable": tokens >= cost})
	var slots: Dictionary = {}
	var out: Array = []
	for raw_source: Variant in staged:
		var source: Dictionary = raw_source
		var hex := str(source.get("hex", ""))
		var slot := int(slots.get(hex, 0)) + 1
		slots[hex] = slot
		var tokens := int(source.get("tokens", 0))
		var subject := str(source.get("subject", ""))
		var label := "%s · %s · %dT" % [hex, subject, tokens]
		if hex == "":
			label = "%s · %dT" % [subject, tokens]
		elif int(counts.get(hex, 0)) > 1:
			label = "%s · %s #%d · %dT" % [hex, subject, slot, tokens]
		source["slot"] = slot
		source["sameHexCount"] = int(counts.get(hex, 0))
		source["sameHex"] = int(counts.get(hex, 0)) > 1
		source["label"] = label
		out.append(source)
	return out


func _supply_ledger_snapshot() -> Dictionary:
	var caches: Dictionary = state.get("supplyCaches", {}) if state.get("supplyCaches", {}) is Dictionary else {}
	var dumps: Array = []
	for raw_id: Variant in state.dumps:
		var dump: Dictionary = state.dumps[raw_id] if state.dumps[raw_id] is Dictionary else {}
		if dump.is_empty():
			continue
		dumps.append({"id": str(raw_id), "side": str(dump.get("side", "")),
			"hex": str(dump.get("hex", "")), "tokens": int(dump.get("tokens", 0))})
	dumps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.side) != str(b.side):
			return str(a.side) < str(b.side)
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.id) < str(b.id))
	var sides: Array = [
		{"id": "axis", "label": "轴心"},
		{"id": "soviet", "label": "苏军"},
	]
	var pending: Dictionary = state.get("pending", {}) if state.get("pending", {}) is Dictionary else {}
	var can_open := str(state.get("phase", "")) == Phase.SUPPLY and str(state.get("outcome", "")) == "" \
		and StackMovement.active(self).is_empty() and pending.is_empty()
	return {"title": "补给账本", "rule": "12.6", "readOnly": true, "sides": sides,
		"caches": {"axis": int(caches.get("axis", 0)), "soviet": int(caches.get("soviet", 0))},
		"dumps": dumps,
		"recoveryDone": bool(state.get("supplyRecoveryDone", false)),
		"canOpenPhase": can_open}


func supply_phase_projection() -> Dictionary:
	var side := actor()
	var pending: Dictionary = state.get("pending", {}) if state.get("pending", {}) is Dictionary else {}
	var pending_attrition: Dictionary = {}
	if str(pending.get("kind", "")) == "attrition":
		pending_attrition = pending.duplicate(true)
		pending_attrition["unitRows"] = _supply_unit_rows(pending.get("units", []))
	var duties: Array = Supply.recovery_duties(self)
	var recovery_done := bool(state.get("supplyRecoveryDone", false)) or duties.is_empty()
	var rows: Array = []
	var pending_by_hex: Dictionary = {}
	for raw_row: Variant in Supply.groups(self):
		if not raw_row is Dictionary:
			continue
		var row: Dictionary = (raw_row as Dictionary).duplicate(true)
		if row.has("unitIds"):
			var cost := int(row.get("cost", 1))
			var payments := _supply_payment_rows(row.get("payments", []), cost)
			row["payments"] = payments
			row["pending"] = true
			row["payable"] = not payments.is_empty()
			row["needsLoss"] = payments.is_empty()
			row["canFeed"] = not payments.is_empty()
			row["canAccept"] = true
			row["modes"] = ["feed", "accept"] if not payments.is_empty() else ["accept"]
			row["kind"] = "payable" if not payments.is_empty() else "attrition"
			row["unitRows"] = _supply_unit_rows(row.get("unitIds", []))
			pending_by_hex[str(row.get("hex", ""))] = row
		else:
			row["pending"] = false
			row["payable"] = false
			row["needsLoss"] = false
			row["canFeed"] = false
			row["canAccept"] = false
			row["modes"] = []
			row["unitRows"] = []
			if str(row.get("decision", "")) == "fed":
				row["kind"] = "fed"
			elif str(row.get("decision", "")) == "cut":
				row["kind"] = "cut"
			elif not (row.get("trace", []) as Array).is_empty():
				row["kind"] = "trace"
			else:
				row["kind"] = "done"
		rows.append(row)
	var assessments: Array = []
	for raw_assess: Variant in Supply.assess(self):
		if not raw_assess is Dictionary:
			continue
		var assess: Dictionary = (raw_assess as Dictionary).duplicate(true)
		var hex := str(assess.get("hex", ""))
		var unit_id := str(assess.get("unitId", ""))
		var source_status := str(assess.get("status", ""))
		var row: Dictionary = pending_by_hex.get(hex, {}) if pending_by_hex.get(hex, {}) is Dictionary else {}
		var flow := source_status
		if source_status == "inSupply":
			flow = "inSupply"
		elif not row.is_empty() and (row.get("unitIds", []) as Array).has(unit_id):
			flow = "payable" if bool(row.get("payable", false)) else "attrition"
		elif source_status == "canEatOffTheMap":
			flow = "payable"
		elif source_status == "outOfSupply":
			flow = "attrition"
		assess["flow"] = flow
		if not row.is_empty() and flow in ["payable", "attrition"]:
			assess["groupCost"] = int(row.get("cost", 0))
			assess["payable"] = flow == "payable"
		assessments.append(assess)
	var capabilities := {"recovery": true, "attrition": true, "supplyCache": true}
	var forage_options: Array = Supply.forage_options(self) if bool(capabilities.get("supplyCache", false)) else []
	var fed_re: Dictionary = state.get("supplyFedReBySource", {}) if state.get("supplyFedReBySource", {}) is Dictionary else {}
	var ledger := _supply_ledger_snapshot()
	ledger["pendingCount"] = pending_by_hex.size()
	ledger["recoveryDuties"] = duties.size()
	return {"phase": str(state.get("phase", "")), "actor": side,
		"capabilities": capabilities,
		"recoveryDone": recovery_done,
		"recoveryDuties": duties,
		"recovery": (state.get("supplyRecovery", {}) as Dictionary).duplicate(true) if state.get("supplyRecovery", {}) is Dictionary else {},
		"groups": rows, "assessments": assessments,
		"forageOptions": forage_options,
		"pendingAttrition": pending_attrition,
		"fedReBySource": fed_re.duplicate(true),
		"ledger": ledger}


## 逐单位吃地图的运行时报价：仅用于界面在选中子集时显示数量，不写状态。
func supply_eat_quote(unit_ids: Array, source: String) -> Dictionary:
	if str(state.get("phase", "")) != Phase.SUPPLY or not (state.get("pending", {}) as Dictionary).is_empty():
		return {"ok": false, "message": "当前不能吃地图供养", "costT": 0, "tokens": 0, "affordable": false}
	var equivalents := 0.0
	var clean: Array = []
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id, {}) is Dictionary else {}
		if unit.is_empty() or str(unit.get("side", "")) != actor() or not bool(unit.get("combat", false)) \
				or str(unit.get("hex", "")) == "":
			return {"ok": false, "message": "只能选择场上本方战斗单位", "costT": 0, "tokens": 0, "affordable": false}
		equivalents += maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0)))
		if not clean.has(id):
			clean.append(id)
	if clean.is_empty():
		return {"ok": false, "message": "未选择供养单位", "costT": 0, "tokens": 0, "affordable": false}
	var fed_map: Dictionary = state.get("supplyFedReBySource", {}) if state.get("supplyFedReBySource", {}) is Dictionary else {}
	var cost := Supply.feeding_cost(float(fed_map.get(source, 0.0)), equivalents)
	var available := 0
	if state.dumps.has(source):
		available = int((state.dumps[source] as Dictionary).get("tokens", 0))
	elif state.units.has(source):
		available = int((state.units[source] as Dictionary).get("cargo", 0))
	return {"ok": true, "unitIds": clean, "costT": cost, "tokens": available,
		"affordable": cost <= available, "equivalents": equivalents, "source": source}


func spend(id: String, amount: int) -> void:
	if state.dumps.has(id):
		state.dumps[id].tokens -= amount
	else:
		state.units[id].cargo -= amount


func fuel_unit(id: String, source: String, method := "single") -> Dictionary:
	if method != "single":
		return BulkFuel.pay(self, id, source, method)
	return _run_action_bool(FuelActions.plan_fuel_unit(_action_context(), id, source))


## §15.1：在飞机整备阶段让某基地的非激活飞机转为激活。
## 每基地每整备阶段一次、费用 1T、容量为等级×2 且不得超出 14.2a 激活堆叠上限。
func refit_candidates(base_hex: String) -> Array:
	return AirRefitActions.candidates(_action_context(), base_hex)


func refit_block_reason(base_hex: String) -> String:
	return AirRefitActions.block_reason(_action_context(), base_hex)


func refit_capacity(base_hex: String) -> int:
	return AirRefitActions.capacity(_action_context(), base_hex)


func refit_payment_sources(base_hex: String) -> Array:
	return AirRefitActions.payment_sources(_action_context(), base_hex)


func refit_base(base_hex: String, aircraft_ids: Array = [], source: String = "") -> Dictionary:
	if is_setup_open():
		return Result.failure("setup:refit", "完成双方初设后才能整备")
	var planned := AirRefitActions.plan_base(_action_context(), base_hex, aircraft_ids, source)
	if not planned.ok:
		return planned
	_apply_action_patch(planned.value.patch)
	return Result.success({"baseHex": planned.value.baseHex, "refitIds": planned.value.refitIds})


## §1.4a：地图外空军盒可免费整备任意架数，不占基地整备额度。
func refit_air_box(aircraft_ids: Array = []) -> Dictionary:
	if is_setup_open():
		return Result.failure("setup:refit", "完成双方初设后才能整备")
	var planned := AirRefitActions.plan_air_box(_action_context(), aircraft_ids)
	if not planned.ok:
		return planned
	_apply_action_patch(planned.value.patch)
	return Result.success({"refitIds": planned.value.refitIds})


func flip_unit(id: String) -> Dictionary:
	return _run_action_bool(ModeActions.plan_flip(_action_context(), id))


func setup_move_unit(id: String, hex: String) -> Dictionary:
	var unit: Dictionary = state.units.get(id, {})
	if unit.get("kind") == "aircraft":
		return _run_action_bool(AirBasing.setup_move(self, unit, hex))
	return SetupPlacement.move(self, id, hex)


func setup_move_group(ids: Array, hex: String) -> Dictionary:
	if ids.is_empty():
		return Result.failure("setup:empty", "请选择初设算子")
	var before: Dictionary = state.duplicate(true)
	var seen := {}
	for id: String in ids:
		if seen.has(id):
			state = before
			return Result.failure("setup:duplicate", "初设名单中有重复算子")
		seen[id] = true
		var placed := setup_move_unit(id, hex)
		if not placed.ok:
			state = before
			return placed
	return Result.success(true)


func setup_move_units(ids: Array, hex: String) -> Dictionary:
	return setup_move_group(ids, hex)


func setup_flip_unit(id: String) -> Dictionary:
	if not state.units.get(id, {}).has("setupRule"):
		return Result.failure("setup:fixed", "剧本固定初设不可翻面")
	return _run_action_bool(ModeActions.plan_setup_flip(_action_context(), id))


func setup_toggle_reserve(id: String) -> Dictionary:
	if not state.units.get(id, {}).has("setupRule"):
		return Result.failure("setup:fixed", "剧本固定初设不可改为预备")
	return _run_action_bool(ModeActions.plan_setup_toggle_reserve(_action_context(), id))


func reserve_release_options(hex := "") -> Array:
	var context := _action_context()
	var rows: Array = []
	for id: String in state.units:
		var unit: Dictionary = state.units[id]
		if hex != "" and str(unit.get("hex", "")) != hex:
			continue
		var planned: Dictionary = ModeActions.plan_release_reserve(context, id)
		if planned.ok:
			rows.append({"unitId": id, "name": str(unit.get("name", id)), "hex": str(unit.get("hex", "")),
				"maMult": float(planned.value.get("maMult", 1.0))})
	return rows


func release_reserve(id: String) -> Dictionary:
	return _run_action(ModeActions.plan_release_reserve(_action_context(), id))


func trace_rows(side: String) -> Array:
	var network: RefCounted = board.supply_network(state, side)
	var result: Array = []
	for hex: String in board.combat_hexes(state, side):
		var trace: Array = network.trace(hex)
		result.append({"hex": hex, "trace": trace})
	return result


func confirm_setup() -> Dictionary:
	if not is_setup_open():
		return Result.failure("setup:closed", "初设已完成")
	var side := actor()
	var confirmed: Array = state.get("setupConfirmed", [])
	if side in confirmed:
		return Result.failure("setup:actor", "本方已确认初设")
	var ground := SetupPlacement.validate(self, side)
	if not ground.ok:
		return ground
	var placement := AirBasing.validate_setup(self, side)
	if not placement.ok:
		return placement
	confirmed.append(side)
	state["setupConfirmed"] = confirmed
	var other := Phase.other_side(side)
	if not other in confirmed:
		state["setupSide"] = other
		_log("%s 初设完成，等待 %s" % [side, other])
		return Result.success(true)
	state["setupFinished"] = true
	state["setupSide"] = ""
	state.control = Opening.initial_control(catalog, state.units, state.setupScheme)
	state.erase("setupSp")
	for unit: Dictionary in state.units.values():
		unit.erase("setupRule")
	_apply_setup_effects()
	var first := str(scenario.manifest.setup.first)
	state["phase"] = Phase.AIRCRAFT_REFIT
	state["phasing"] = first
	state["first"] = first
	state["spent"] = {}
	state["stopped"] = {}
	state["refittedBases"] = {}
	state["airMissions"] = {}
	_snapshot_phase_origins()
	_log("初设完成，进入 %s" % first)
	return Result.success(true)


func _apply_setup_effects() -> void:
	if bool(state.get("setupEffectsApplied", false)):
		return
	state["setupEffectsApplied"] = true
	var setup: Dictionary = scenario.get("effectiveSetup", scenario.scenario.get("setup", {}))
	for effect: Dictionary in setup.get("effects", []):
		if str(effect.get("kind", "")) != "formationDraw":
			continue
		var pool: Array = effect.get("poolFormations", []).duplicate()
		var rng: Dictionary = state.rng
		var selected: Array = []
		var reduced_count := int(effect.get("reducedCount", 2)) if _panzer_option_enabled("no_counterattack") else -1
		for group: Dictionary in effect.get("groups", []):
			var group_count := int(group.get("count", 0))
			if reduced_count >= 0 and group_count > reduced_count:
				group_count = reduced_count
			var names: Array = []
			for index in mini(group_count, pool.size()):
				var draw := Rng.pick_index(rng, pool.size())
				if not draw.ok:
					break
				rng = draw.value.rng
				var picked: String = pool[draw.value.value]
				pool.remove_at(draw.value.value)
				if not picked.is_empty():
					names.append(picked)
			selected.append({"group": group, "formations": names})
		state.rng = rng
		for item: Dictionary in selected:
			var group: Dictionary = item.group
			var group_kind := str(group.get("kind", ""))
			for formation: String in item.formations:
				if group_kind == "moveMode":
					_set_formation_move_mode(formation)
				elif group_kind == "deadPileKrd":
					_formation_subunit_to_dead_pile(formation, "Krd")
				elif group_kind == "deadPileAufk":
					_formation_subunit_to_dead_pile(formation, "Aufk")
				elif int(group.get("shiftHexes", 0)) > 0 or group_kind == "shiftWest":
					var count := int(group.get("shiftHexes", 0))
					if count < 1:
						count = 3
					_shift_formation_west(formation, count)
				if group_kind == "mtrAufkSwap":
					_swap_formation_aufk(formation)
		state["formationDraw"] = selected


func _formation_units(formation: String) -> Array:
	var result: Array = []
	for unit: Dictionary in state.units.values():
		if str(unit.get("formation", "")) == formation and unit.hex != "":
			result.append(unit)
	return result


func _shift_formation_west(formation: String, hexes: int) -> void:
	for unit: Dictionary in _formation_units(formation):
		var current: String = unit.hex
		for step in hexes:
			var best := ""
			var best_col := int(board.cells.get(current, {}).get("col", 99))
			for neighbor: String in board.neighbors_of(current):
				var edge: Dictionary = board.edge_of(current, neighbor)
				if not edge.has("road"):
					continue
				if not board.area.has(neighbor):
					continue
				var col := int(board.cells.get(neighbor, {}).get("col", 99))
				if col < best_col:
					best_col = col
					best = neighbor
			if best == "":
				break
			current = best
		unit.hex = current


func _swap_formation_aufk(formation: String) -> void:
	var host_code := ""
	for unit: Dictionary in _formation_units(formation):
		var host_definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		if str(host_definition.get("formation", "")) != "":
			host_code = str(host_definition.get("formation", ""))
			break
	var dead_index := -1
	var dead_definition: Dictionary = {}
	for index in state.deadPile.size():
		var entry: Dictionary = state.deadPile[index]
		if not str(entry.get("name", "")).to_lower().contains("aufk") \
				and not str(entry.get("unitId", "")).to_lower().contains("arm-rec"):
			continue
		var candidate: Dictionary = catalog.groundUnits.get(str(entry.get("unitId", "")), {})
		if candidate.is_empty():
			continue
		# 互换必须是该编队自己在死亡堆中的侦察营，不能拿别师/别装甲集群的算子顶替。
		if host_code != "" and str(candidate.get("formation", "")) != host_code:
			continue
		dead_index = index
		dead_definition = candidate
		break
	if dead_index < 0:
		return
	var units := _formation_units(formation)
	var victim: Dictionary = {}
	for unit: Dictionary in units:
		if not str(unit.get("definitionId", "")).ends_with("-mot-inf"):
			continue
		victim = unit
		break
	if victim.is_empty():
		return
	var dead: Dictionary = state.deadPile[dead_index]
	var definition: Dictionary = dead_definition
	var hex: String = victim.hex
	state.deadPile.remove_at(dead_index)
	state.units.erase(victim.id)
	state.deadPile.append({"name": victim.name, "unitId": victim.definitionId, "side": victim.side,
		"formation": formation})
	var id := "%s-reinstate-%d" % [dead.unitId, state.units.size()]
	var face: String = "combat" if definition.get("factors", {}).has("combat") else "move"
	var combat: bool = definition.has("attackCapable") or definition.has("attack")
	var movement: Dictionary = definition.get("factors", {}).get(face, {})
	var total_steps := int(definition.get("steps", {}).get("total", 1))
	state.units[id] = {"id": id, "definitionId": dead.unitId, "name": dead.name, "kind": "ground",
		"side": dead.get("side", victim.side), "hex": hex, "steps": total_steps,
		"stepsLost": 0, "moveMode": face == "move", "mode": face, "isOrganic": false, "formation": formation,
		"combat": combat, "attackCapable": definition.get("attackCapable", false),
		"bracketed": definition.get("attackValueBracketed", false), "reserve": false, "fueled": not combat,
		"ability": definition.get("specialized", []), "abilities": definition.get("specialAbilities", []),
		"printedRe": float(definition.get("reSize", 0)), "printedSteps": total_steps,
		"allowance": float(movement.get("ma", 0)),
		"mobility": definition.get("mobilityByFace", {}).get(face, "leg"),
		"moveOnly": false}


func _formation_code(formation: String) -> String:
	var entry: Dictionary = catalog.formations.get(formation, {})
	return str(entry.get("formationCode", formation))


func _set_formation_move_mode(formation: String) -> void:
	var code := _formation_code(formation)
	for unit: Dictionary in state.units.values():
		if unit.get("side", "") != "axis" or not unit.get("combat", false):
			continue
		if str(unit.get("hex", "")) == "":
			continue
		var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		if str(unit.get("formation", "")) == formation or str(definition.get("formation", "")) == code:
			unit["mode"] = "move"
			unit["moveMode"] = true


func _recon_subunit(def_id: String, definition: Dictionary, token: String) -> bool:
	var name := str(definition.get("vassalName", definition.get("name", ""))).to_lower()
	var id := def_id.to_lower()
	if token == "Krd":
		return name.contains("krd") or id.contains("krd") or id.ends_with("-mc") \
			or name.ends_with(" mc")
	if token == "Aufk":
		return name.contains("aufk") or id.contains("aufk") or id.contains("arm-rec") \
			or name.contains("arm rec")
	return false


func _formation_subunit_to_dead_pile(formation: String, token: String) -> void:
	var code := _formation_code(formation)
	var wanted: Array = []
	for def_id: String in catalog.groundUnits:
		var definition: Dictionary = catalog.groundUnits[def_id]
		if str(definition.get("formation", "")) != code:
			continue
		if _recon_subunit(def_id, definition, token):
			wanted.append(def_id)
	if wanted.is_empty():
		return
	for unit_id: String in state.units.keys():
		var unit: Dictionary = state.units[unit_id]
		if str(unit.get("side", "")) != "axis":
			continue
		if not wanted.has(str(unit.get("definitionId", ""))):
			continue
		var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		state.units.erase(unit_id)
		var exists := false
		for entry: Variant in state.deadPile:
			if entry is Dictionary and str((entry as Dictionary).get("unitId", "")) == str(unit.get("definitionId", "")):
				exists = true
				break
		if not exists:
			state.deadPile.append({"name": str(unit.get("name", definition.get("vassalName", ""))),
				"unitId": str(unit.get("definitionId", "")), "side": "axis", "formation": formation})
		return


func advance() -> Dictionary:
	if not StackMovement.active(self).is_empty():
		return StackMovement.blocked()
	if is_setup_open():
		return confirm_setup()
	if state.outcome != "" or not state.pending.is_empty():
		return Result.failure("smolensk:phase-pending", "先完成当前结算")
	if not _air_flow().is_empty():
		return Result.failure("smolensk:air-mission-active", "先完成当前空军任务（14.2f）")
	var single_turn := bool(scenario.scenario.get("singlePlayerTurn", false))
	var leaving_phase: String = state.phase
	var leaving_actor: String = actor()
	if state.phase == Phase.REINFORCEMENT:
		var b_side: String = actor()
		if int(state.get("replSupplyPending", {}).get(b_side, 0)) > 0:
			return Result.failure("smolensk:supply-pending", "先放置可变增援所得的 SP")
		if not SpecialRepl.pending_returns(self, b_side).is_empty():
			return Result.failure("smolensk:special-repl-place", "先放置 1.6c 返场单位")
		if not breakout_return_pending(b_side).is_empty() and not breakout_return_candidates(b_side).is_empty():
			return Result.failure("smolensk:breakout-return-place", "先放置 12.8e 突围返场单位")
		if not single_turn and not state.get("variableRepl", {}).has("%d|%s" % [int(state.turn), b_side]):
			return Result.failure("smolensk:variable-repl", "先掷可变增援表（1.6b）")
		if not single_turn:
			if not SpecialRepl.pending_choice(self, b_side).is_empty():
				return Result.failure("smolensk:special-repl-choice", "先选定特殊补员第二项（1.6c）")
			if not SpecialRepl.stopped(self, b_side) and not SpecialRepl.done(self, b_side):
				return Result.failure("smolensk:special-repl", "先掷特殊补员表（1.6c）")
	if state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]:
		var totals := {}
		for unit: Dictionary in state.units.values():
			if unit.side == actor() and unit.get("combat", false) and unit.hex != "":
				totals[unit.hex] = float(totals.get(unit.hex, 0)) + maxf(0, float(unit.printedRe) - float(unit.stepsLost))
				if totals[unit.hex] > Stacking.limit():
					return Result.failure("smolensk:stacking", "%s 超过通规堆叠上限" % unit.hex)
	if actor() == "axis" and not panzer_dg_obligations().is_empty():
		return Result.failure("smolensk:panzer-dg", "先对 3.4a 命中的装甲集群单位投 DG")
	if state.phase == Phase.SUPPLY:
		var supply := Supply.close(self)
		if not supply.ok:
			return supply
	if str(_breakdown_window().get("timing", "")) == "segmentEnd":
		if not breakdown_due().is_empty():
			return Result.failure("smolensk:breakdown-absorb", "20.0d：阶段结束前须吸收同格合规拆分单位")
		_close_breakdown_window()
	else:
		if not breakdown_due().is_empty():
			_open_breakdown_window("segmentEnd", "")
			return Result.failure("smolensk:breakdown-absorb", "20.0d：阶段结束前须吸收同格合规拆分单位")
	var single := bool(scenario.scenario.get("singlePlayerTurn", false))
	var first := str(scenario.manifest.setup.get("first", "axis"))
	var cursor := {"phase": state.phase, "phasing": state.phasing, "first": first}
	var transition := TurnMachine.advance(cursor, actor(), single, single)
	if not transition.ok:
		return transition
	# 专规 3.5：只有在全部阶段校验通过并真正离开后才清“本阶段已移动”，失败时保留原值。
	state["axisUnitMoved"] = false
	if transition.value.kind == "turn-end":
		state.turn = int(state.get("turn", 1)) + 1
		var total_turns := int(scenario.manifest.data.get("turns", scenario.turnDates.size()))
		if single or state.turn > total_turns:
			var profile := str(scenario.manifest.data.get("victoryProfile", "intro"))
			var trace: RefCounted = board.supply_network(state, "soviet")
			var outcome := Victory.assess(rule_data().victory, profile, "turn-end", board.date, true,
				state.control, func(hex: String, _side: String) -> bool: return trace.has_trace(hex))
			state.outcome = outcome.value.get("grade", outcome.value.get("outcome", outcome.value))
			_log("%s 结算完成" % scenario.manifest.data.get("title", scenario.scenario.get("title", "对局")))
			state["victoryDetail"] = outcome.value
		else:
			var dates: Array = scenario.turnDates
			if state.turn - 1 < dates.size():
				board.date = str(dates[state.turn - 1])
				state.date = board.date
			_raise_rail_cap_for_date()
			var capped: Dictionary = RailActions.plan_turn_reset(state, state.railCap)
			if capped.ok:
				_apply_action_patch(capped.value.patch)
			state["freeRailSpCities"] = {}
			var returned := BreakoutActions.collect_returns(_action_context())
			if returned.ok:
				_apply_action_patch(returned.value.patch)
				var due: Array = returned.value.get("returning", [])
				if not due.is_empty():
					var pool: Array = state.get("breakoutDue", [])
					pool.append_array(due)
					state["breakoutDue"] = pool
					_log("突围返场待落位 %d 枚（12.8e）" % due.size())
			var next_first := first
			state.phase = Phase.AIRCRAFT_REFIT
			state.phasing = next_first
			state.first = next_first
			state.spent = {}
			state["stopped"] = {}
			# 专规 1.5 / 通规 17.0：新回合掷 1 骰，1 = 受限飞行，2–6 = 正常飞行。
			var weather_constants: Dictionary = catalog.documents.rulesConstants.get("smolensk", {}).get("weather", {})
			var weather_dice := _roll_dice(1)
			var weather_die := int(weather_dice[0]) if not weather_dice.is_empty() else 6
			var limited := weather_die <= int(weather_constants.get("limitedFlightMaxDice", 1))
			state["weather"] = {"ground": "good", "air": "limited" if limited else "normal",
				"die": weather_die}
			_log("第 %d 回合开始（%s）" % [state.turn, board.date])
			_log("天气：空中 %s（1 骰 %d）" % ["受限飞行" if limited else "正常飞行", weather_die])
			# 专规 5.0b：任何回合开始（8 月 19 日或之后）若达成决胜条件立即结束。
			var early_profile := str(scenario.manifest.data.get("victoryProfile", "intro"))
			if early_profile == "standard":
				var early := Victory.assess(rule_data().victory, early_profile, "turn-start", board.date,
					false, state.control)
				if early.ok and str(early.value.get("outcome", "ongoing")) != "ongoing":
					state.outcome = str(early.value.outcome)
					state["victoryDetail"] = early.value
					_log("提前决胜：%s（5.0b）" % str(early.value.outcome))
	else:
		state.phase = transition.value.cursor.phase
		state.phasing = transition.value.cursor.phasing
		state.spent = {}
		state["stopped"] = {}
	BulkFuel.expire(state, actor() if state.phase == Phase.CLEANUP else "")
	# 通规 5.7b：已释放预备只在释放当阶段保有 released 旗标，换段/换方/换回合即失效。
	for id: String in state.units:
		var released_unit: Dictionary = state.units[id]
		if released_unit.get("released", false):
			released_unit["released"] = false
	# 通规 13.3g：换轨额度、本阶段已换轨格与接力记录按阶段清零。
	state["railConvertedThisPhase"] = {"axis": 0, "soviet": 0}
	state["railConvertedByUnitThisPhase"] = {}
	state["convertedRailHexesThisPhase"] = []
	state["railRepairLeapfrog"] = {}
	if state.phase == Phase.AIRCRAFT_REFIT:
		state["refittedBases"] = {}
		state["airMissions"] = {}
	state["panzerDgResolved"] = {}
	if leaving_phase == Phase.REINFORCEMENT:
		var holdings: Dictionary = state.get("replHoldings", {}).get(leaving_actor, {})
		if not holdings.is_empty():
			holdings["ftr"] = 0
			holdings["tac"] = 0
	# 通规 14.8c：敌方空军任务放置的运输破坏标记，在下一敌方清理阶段移除。
	if state.phase == Phase.CLEANUP:
		var kept: Array = []
		for marker: Dictionary in state.get("markers", []):
			if marker.get("kind", "") == "trainbusting" and marker.get("cause", "") == "airMission" \
					and marker.get("side", "") != actor():
				continue
			kept.append(marker)
		state["markers"] = kept
	if state.phase == Phase.SUPPLY:
		Supply.open(self)
	_close_breakdown_window()
	if state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		state["airSegment"] = "movement"
	else:
		state["airSegment"] = ""
	if state.phase == Phase.MOVEMENT:
		_open_breakdown_window("startMove", actor())
	_snapshot_phase_origins()
	_log("进入 %s" % state.phase)
	return Result.success(true)


## 专规 1.2/7.19：铁路容量在提升日上调（数值表来自数据包，不写日期字面量）。
func _raise_rail_cap_for_date() -> void:
	var constants: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	var boost: String = str(constants.get("railCapBoostDate", ""))
	if boost == "" or str(board.date) < boost:
		return
	var after: Dictionary = constants.get("railCapAfter", {})
	for side: String in ["axis", "soviet"]:
		var raised := int(after.get(side, int(state.railCap.get(side, 0))))
		if raised > int(state.railCap.get(side, 0)):
			state.railCap[side] = raised


func _log(message: String) -> void:
	_range_cache.clear()
	state.history.append(message)
## ── 空军任务与炮兵轰炸（Smolensk §§2.2/2.3d；OCS 10.0）──

func air_mission_plan(kind: String, plane_ids: Array, target: String) -> Dictionary:
	if not StackMovement.active(self).is_empty():
		return StackMovement.blocked()
	return AirPlanning.plan(self, kind, plane_ids, target)


func barrage_table(id := "barrage") -> Dictionary:
	var tables: Array = catalog.documents.chartsTables.tables
	for table: Dictionary in tables:
		if table.get("id", "") == id:
			return table
	return {}


func _roll_dice(count: int) -> Array:
	var result := Rng.roll_dice(state.rng, count)
	if not result.ok:
		return []
	state.rng = result.value.rng
	return result.value.value.faces


func _apply_barrage_code(code: String, target: String, enemy: String, kind := "artillery",
		hedgehog_level := 0, has_spotter := true) -> Dictionary:
	var applied := BarrageActions.apply_code(_action_context(), code, target, enemy, kind,
		hedgehog_level, has_spotter)
	if not applied.ok:
		return applied
	_apply_action_patch(applied.value.patch)
	return Result.success(applied.value.report)


## §14.10b：空投战斗单位须在飞机整备阶段登记，绑定具体单位、目标格与指定回合；补给空投无需计划。
func plan_airdrop(target: String, unit_id := "") -> Dictionary:
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	if target == "" or unit_id == "":
		return Result.failure("smolensk:airdrop-plan", "须先选择目标格与空投战斗单位")
	var side: String = actor()
	var turn := int(state.get("turn", 1))
	var planned := AirMissionActions.plan_airdrop(state, side, unit_id, target, turn)
	if not planned.ok:
		return planned
	_apply_action_patch({"stateSets": {"airDropPlans": planned.value.airDropPlans}})
	var unit: Dictionary = state.units.get(unit_id, {})
	_log("%s 空投计划：%s → %s（第 %d 回合可执行，14.10b）" % [
		side, str(unit.get("name", unit_id)), target, int(planned.value.readyTurn)])
	return Result.success(planned.value)


func cancel_airdrop(unit_id := "") -> Dictionary:
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	var cancelled := AirMissionActions.cancel_airdrop(state, actor(), unit_id)
	if not cancelled.ok:
		return cancelled
	_apply_action_patch({"stateSets": {"airDropPlans": cancelled.value.airDropPlans}})
	_log("%s 取消空投计划（%s，14.10c）" % [actor(), unit_id if unit_id != "" else "全部"])
	return Result.success(cancelled.value)


func delay_airdrop(unit_id := "") -> Dictionary:
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	var delayed := AirMissionActions.delay_airdrop(state, actor(), unit_id, int(state.get("turn", 1)))
	if not delayed.ok:
		return delayed
	_apply_action_patch({"stateSets": {"airDropPlans": delayed.value.airDropPlans}})
	_log("%s 推迟空投计划至下一回合（%s，14.10c）" % [actor(), unit_id if unit_id != "" else "全部"])
	return Result.success(delayed.value)


func airdrop_ready(target: String, unit_id: String = "") -> bool:
	return AirMissionActions.airdrop_ready(state, actor(), target, unit_id, int(state.get("turn", 1)))


func execute_air_mission(kind: String, plane_ids: Array, target: String, options := {}) -> Dictionary:
	if not StackMovement.active(self).is_empty():
		return StackMovement.blocked()
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var declared := AirMissionActions.plan(context, kind, plane_ids, target)
	if not declared.ok:
		return declared
	# §14.2f：先 E 防空，再 F 执行任务；防空造成的步损/消灭立即影响后续任务。
	var flak := AirMissionActions.resolve_flak(context, kind, plane_ids, target, options)
	if not flak.ok:
		return flak
	var flak_report: Dictionary = flak.value.get("report", {})
	var flak_applied := bool(flak_report.get("applies", false))
	var before_flak: Dictionary = state.duplicate(true) if flak_applied else {}
	if flak_applied:
		_apply_action_patch(flak.value.get("patch", {}))
	context = AirPlanning.context(self)
	context.merge(_action_context(), true)
	var surviving: Array = []
	for raw_id: Variant in plane_ids:
		var id := str(raw_id)
		var unit: Dictionary = state.units.get(id, {})
		if not unit.is_empty() and str(unit.get("kind", "")) == "aircraft" and int(unit.get("steps", 1)) > 0:
			surviving.append(id)
	if surviving.is_empty():
		var aborted := {"kind": kind, "target": target, "planes": [], "code": "flak",
			"outcome": {"abortedByFlak": true}}
		if flak_applied:
			aborted["flak"] = flak_report
		return Result.success(aborted)
	var adjusted := options.duplicate(true)
	if flak_applied and bool(flak_report.get("hit", false)):
		adjusted["afterFlak"] = true
	var executed := AirMissionActions.execute(context, kind, surviving, target, "", adjusted)
	if not executed.ok:
		# 防空只是任务链中的中间步骤；任务自身校验失败时，连防空步损/骰子/日志一并回滚。
		if flak_applied:
			state = before_flak
			clear_caches()
		return executed
	_apply_action_patch(executed.value.patch)
	var result: Dictionary = executed.value.result
	if flak_applied:
		result["flak"] = flak_report
	return Result.success(result)


func _air_flak_context(kind: String, plane_ids: Array, target: String) -> Dictionary:
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var side := actor()
	var enemy := Phase.other_side(side)
	var patrol: Array = AirInterception.patrol_zone_hexes(context, enemy)
	var target_hq := false
	for unit: Dictionary in units_at(target):
		if unit.get("side") == enemy:
			var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
			target_hq = target_hq or unit.get("kind") == "hq" or unit.get("symbol") == "hq" \
				or unit.get("hq") == true or definition.get("kind") == "hq" or definition.get("symbol") == "hq"
	var level := 0
	var airstrip := false
	for base: Dictionary in state.airBases:
		if base.get("hex") == target and base.get("side") != side:
			level = maxi(level, int(base.get("level", 0)))
			airstrip = airstrip or base.get("airstrip", false) or base.get("type", "") == "airstrip"
	var fighter := false
	for plane_id: Variant in plane_ids:
		var plane: Dictionary = state.units.get(str(plane_id), {})
		var definition: Dictionary = catalog.aircraft.get(str(plane.get("definitionId", "")), {})
		fighter = fighter or definition.get("aircraftType", "") == "F"
	return {
		"inEnemyPatrolZone": target in patrol,
		"targetHasHQ": target_hq,
		"airBaseLevel": level,
		"baseIsAirstrip": airstrip,
		"printedFlakValue": 0,
		"missionHasFighter": fighter,
		"trainbustingInPatrolZone": kind == "trainbusting" and target in patrol,
	}


func air_interception_options(kind: String, plane_ids: Array, target: String) -> Dictionary:
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var enemy := Phase.other_side(actor())
	var interceptors: Array = AirInterception.interceptor_options(context, enemy, kind, target)
	var defenders: Array = []
	for plane_id: Variant in plane_ids:
		var plane: Dictionary = state.units.get(str(plane_id), {})
		var definition: Dictionary = catalog.aircraft.get(str(plane.get("definitionId", "")), {})
		defenders.append({"id": str(plane_id), "name": str(plane.get("name", plane.get("definitionId", ""))),
			"rating": int(definition.get("airCombatRating", 0)),
			"reducedRating": int(definition.get("airCombatRatingBack", definition.get("airCombatRating", 0)))})
	var options: Array = []
	for plane: Dictionary in interceptors:
		var definition: Dictionary = catalog.aircraft.get(str(plane.get("definitionId", "")), {})
		var rating := int(plane.get("airCombatRating", 0))
		if rating <= 0:
			rating = int(definition.get("airCombatRatingBack", definition.get("airCombatRating", 0)) if plane.get("reduced", false) else definition.get("airCombatRating", 0))
		options.append({"id": str(plane.get("id", "")), "name": str(plane.get("name", plane.get("definitionId", ""))),
			"hex": str(plane.get("hex", "")), "rating": rating})
	return {"interceptors": options, "defenders": defenders, "missionSide": actor(), "interceptSide": enemy,
		"inPatrolZone": target in AirInterception.patrol_zone_hexes(context, enemy)}


func execute_air_interception(interceptor_id: String, defender_id: String, mission_side: String,
		kind: String, plane_ids: Array, target: String) -> Dictionary:
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	context["actor"] = Phase.other_side(mission_side)
	var planned := AirInterception.plan_interception(context, interceptor_id, defender_id, mission_side, kind, plane_ids, target)
	if not planned.ok:
		return planned
	_apply_action_patch(planned.value.patch)
	return Result.success(planned.value.report)


## ── 14.2f 空军任务分步流程（界面接入；原子 execute_air_mission 保留兼容）──

func _air_flow() -> Dictionary:
	var raw: Variant = state.get("airMissionFlow", {})
	return raw if raw is Dictionary else {}


func air_mission_flow() -> Dictionary:
	var flow := _air_flow()
	return flow.duplicate(true) if not flow.is_empty() else {}


func air_segment() -> String:
	return AirMissionFlow.segment_of(state)


func air_mission_plane_limit(kind: String) -> int:
	return AirMissionFlow.plane_limit(kind)


## 在移动/反应/进击阶段切换环节（14.2e / 10.0）：移动环节只出移动类任务，轰炸环节只出轰炸类任务。
func set_air_segment(segment: String) -> Dictionary:
	if is_setup_open():
		return Result.failure("smolensk:air-segment-setup", "先完成初设")
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	if not state.pending.is_empty():
		return Result.failure("smolensk:air-segment-pending", "先完成当前结算")
	if not _air_flow().is_empty():
		return Result.failure("smolensk:air-mission-active", "先完成当前空军任务（14.2f）")
	if not StackMovement.active(self).is_empty():
		return StackMovement.blocked()
	if not segment in ["movement", "barrage"]:
		return Result.failure("smolensk:air-segment-value", "未知环节：%s" % segment)
	if not state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		return Result.failure("smolensk:air-segment-phase", "当前阶段没有轰炸环节")
	state["airSegment"] = segment
	clear_caches()
	_log("环节切换：%s" % ("轰炸环节" if segment == "barrage" else "移动环节"))
	return Result.success({"segment": segment})


## 右键菜单候选：当前环节允许且至少一架激活飞机能对目标格执行的任务类型。
func air_menu_kinds(hex: String) -> Array:
	if hex == "" or is_setup_open() or state.outcome != "" or not state.pending.is_empty():
		return []
	if not StackMovement.active(self).is_empty():
		return []
	var segment := air_segment()
	if segment == "":
		return []
	var out: Array = []
	for kind: String in AirMissionFlow.kinds_for_segment(segment):
		var possible := false
		for raw_unit: Variant in state.units.values():
			var unit: Dictionary = raw_unit if raw_unit is Dictionary else {}
			if str(unit.get("kind", "")) != "aircraft" or str(unit.get("side", "")) != actor() \
					or not bool(unit.get("active", false)) or int(unit.get("steps", 0)) <= 0:
				continue
			var planned := AirPlanning.plan(self, kind, [str(unit.get("id", ""))], hex)
			if planned.ok:
				possible = true
				break
		if possible:
			out.append(kind)
	return out


func _alive_plane_ids(raw_ids: Variant) -> Array:
	var out: Array = []
	if not raw_ids is Array:
		return out
	for raw_id: Variant in raw_ids:
		var id := str(raw_id)
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id) is Dictionary else {}
		if unit.is_empty() or str(unit.get("kind", "")) != "aircraft" or int(unit.get("steps", 0)) <= 0:
			continue
		if not bool(unit.get("active", false)):
			continue
		if not out.has(id):
			out.append(id)
	return out


func _surviving_plane_ids(raw_ids: Variant) -> Array:
	var out: Array = []
	if not raw_ids is Array:
		return out
	for raw_id: Variant in raw_ids:
		var id := str(raw_id)
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id) is Dictionary else {}
		if unit.is_empty() or str(unit.get("kind", "")) != "aircraft" or int(unit.get("steps", 0)) <= 0:
			continue
		if not out.has(id):
			out.append(id)
	return out


func air_mission_begin(kind: String, plane_ids: Array, target: String, options := {}) -> Dictionary:
	if not _air_flow().is_empty():
		return Result.failure("smolensk:air-mission-active", "已有空军任务待完成（14.2f）")
	if is_setup_open():
		return Result.failure("smolensk:air-setup", "先完成初设")
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	if not state.pending.is_empty():
		return Result.failure("smolensk:air-pending", "先完成当前结算")
	if not StackMovement.active(self).is_empty():
		return StackMovement.blocked()
	if not kind in AirMissionFlow.main_kinds():
		return Result.failure("smolensk:air-kind", "该任务走专用入口（14.11 / 14.5）")
	if not AirMissionFlow.kind_allowed(kind, air_segment()):
		return Result.failure("smolensk:air-segment", "该任务类型不属于当前环节（14.2e）")
	var planned := AirPlanning.plan(self, kind, plane_ids, target)
	if not planned.ok:
		return planned
	var before: Dictionary = state.duplicate(true)
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var built := AirMissionFlow.new_flow(context, kind, plane_ids, target, options)
	if not built.ok:
		return built
	var flow: Dictionary = built.value
	state["airMissionFlow"] = flow
	_log("宣布空军任务：%s → %s（%d 架，14.2f）" % [kind, target, (flow.get("planes", []) as Array).size()])
	if str(flow.get("step", "")) == "airCombat":
		return Result.success({"flow": air_mission_flow(), "step": "airCombat", "kind": kind, "target": target})
	var after := _air_flow_after_combat(flow, {})
	if not after.ok:
		state = before
		clear_caches()
		return after
	return Result.success({"flow": air_mission_flow(), "step": str(_air_flow().get("step", "")),
		"kind": kind, "target": target})


func air_mission_continue(action := {}) -> Dictionary:
	var flow := _air_flow()
	if flow.is_empty():
		return Result.failure("smolensk:air-mission", "没有进行中的空军任务")
	var step := str(flow.get("step", ""))
	var before: Dictionary = state.duplicate(true)
	if step == "airCombat":
		var context := AirPlanning.context(self)
		context.merge(_action_context(), true)
		var resolved := AirMissionFlow.resolve_air_combat(context, flow)
		if not resolved.ok:
			return resolved
		_apply_action_patch(resolved.value.patch)
		var next_flow: Dictionary = (resolved.value.get("flow", {}) as Dictionary).duplicate(true)
		next_flow["step"] = "interception"
		state["airMissionFlow"] = next_flow
		var after := _air_flow_after_combat(next_flow, {})
		if not after.ok:
			state = before
			clear_caches()
			return after
		return Result.success({"flow": air_mission_flow(), "step": str(_air_flow().get("step", "")),
			"kind": str(next_flow.get("kind", "")), "target": str(next_flow.get("target", "")),
			"report": resolved.value.get("report", {})})
	if step == "interception":
		if not action.has("declared"):
			return Result.failure("smolensk:air-intercept-response", "请先给出拦截应答（14.5）")
		var after := _air_flow_after_combat(flow, action)
		if not after.ok:
			state = before
			clear_caches()
			return after
		return Result.success({"flow": air_mission_flow(), "step": str(_air_flow().get("step", "")),
			"kind": str(flow.get("kind", "")), "target": str(flow.get("target", ""))})
	return Result.failure("smolensk:air-step", "当前没有待处理的空战或拦截决策点")


func _air_flow_after_combat(flow: Dictionary, action: Dictionary) -> Dictionary:
	var current: Dictionary = flow.duplicate(true)
	var kind := str(current.get("kind", ""))
	var target := str(current.get("target", ""))
	if bool(current.get("aborted", false)) or _alive_plane_ids(current.get("flying", [])).is_empty():
		current["flying"] = []
		current["aborted"] = true
		current["step"] = "resolveMission"
		state["airMissionFlow"] = current
		return Result.success(true)
	var flying: Array = _alive_plane_ids(current.get("flying", []))
	var intercept := air_interception_options(kind, flying, target)
	var interceptors: Array = intercept.get("interceptors", []) if intercept.get("interceptors", []) is Array else []
	var candidates: Array = []
	for raw_row: Variant in interceptors:
		if raw_row is Dictionary:
			var row: Dictionary = raw_row
			candidates.append({"id": str(row.get("id", "")), "name": str(row.get("name", "")),
				"hex": str(row.get("hex", "")), "rating": int(row.get("rating", 0))})
	var defenders: Array = []
	for raw_row: Variant in (intercept.get("defenders", []) if intercept.get("defenders", []) is Array else []):
		if raw_row is Dictionary:
			var row: Dictionary = raw_row
			defenders.append({"id": str(row.get("id", "")), "name": str(row.get("name", "")),
				"rating": int(row.get("rating", 0))})
	if not candidates.is_empty():
		if not action.has("declared"):
			current["step"] = "interception"
			current["interception"] = {"eligible": true, "candidates": candidates,
				"defenders": defenders, "declared": false, "interceptorId": "", "combat": {}}
			state["airMissionFlow"] = current
			return Result.success(true)
		if bool(action.get("declared", false)):
			var interceptor_id := str(action.get("interceptorId", ""))
			var valid_ids: Array = candidates.map(func(row: Dictionary) -> String: return str(row.get("id", "")))
			if interceptor_id == "" or not valid_ids.has(interceptor_id):
				return Result.failure("smolensk:air-interceptor", "请选择具备资格的拦截机（14.5）")
			var defender_id := str(action.get("defenderId", ""))
			var defender_ids: Array = defenders.map(func(row: Dictionary) -> String: return str(row.get("id", "")))
			if defender_id == "":
				var best := ""
				var best_rating := -1
				for row: Dictionary in defenders:
					if int(row.get("rating", 0)) > best_rating:
						best_rating = int(row.get("rating", 0))
						best = str(row.get("id", ""))
				defender_id = best
			if not defender_ids.has(defender_id):
				return Result.failure("smolensk:air-defender", "请选择任务飞机中一架应战（14.3e-B）")
			var inter := execute_air_interception(interceptor_id, defender_id,
				str(current.get("side", actor())), kind, flying, target)
			if not inter.ok:
				return inter
			var inter_report: Dictionary = inter.value.get("report", {}) if inter.value.get("report") is Dictionary else {}
			current["interception"] = {"eligible": true, "candidates": candidates,
				"defenders": defenders, "declared": true, "interceptorId": interceptor_id,
				"defenderId": defender_id, "combat": inter_report}
			if bool(inter_report.get("missionAborted", false)):
				current["aborted"] = true
				current["flying"] = []
				current["step"] = "resolveMission"
				state["airMissionFlow"] = current
				return Result.success(true)
		else:
			current["interception"] = {"eligible": true, "candidates": candidates,
				"defenders": defenders, "declared": false, "interceptorId": "", "combat": {}}
		state["airMissionFlow"] = current
	elif action.has("declared") and bool(action.get("declared", false)):
		return Result.failure("smolensk:air-interceptor", "没有可用的拦截机（14.5）")
	return _air_flow_resolve_flak(current)


func _air_flow_resolve_flak(flow: Dictionary) -> Dictionary:
	var current: Dictionary = flow.duplicate(true)
	var kind := str(current.get("kind", ""))
	var target := str(current.get("target", ""))
	var flying: Array = _alive_plane_ids(current.get("flying", []))
	if flying.is_empty():
		current["aborted"] = true
		current["flying"] = []
		current["step"] = "resolveMission"
		state["airMissionFlow"] = current
		return Result.success(true)
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var options: Dictionary = current.get("options", {}) if current.get("options", {}) is Dictionary else {}
	var flak := AirMissionActions.resolve_flak(context, kind, flying, target, options)
	if not flak.ok:
		return flak
	var report: Dictionary = flak.value.get("report", {}) if flak.value.get("report") is Dictionary else {}
	var patch: Dictionary = flak.value.get("patch", {}) if flak.value.get("patch") is Dictionary else {}
	if not patch.is_empty():
		_apply_action_patch(patch)
	flying = _alive_plane_ids(flying)
	current["flak"] = report
	current["flying"] = flying
	if flying.is_empty():
		current["aborted"] = true
	current["step"] = "resolveMission"
	state["airMissionFlow"] = current
	return Result.success(true)


func air_mission_settle() -> Dictionary:
	var flow := _air_flow()
	if flow.is_empty():
		return Result.failure("smolensk:air-mission", "没有进行中的空军任务")
	if str(flow.get("step", "")) != "resolveMission":
		return Result.failure("smolensk:air-step", "当前不在任务结算决策点")
	var kind := str(flow.get("kind", ""))
	var target := str(flow.get("target", ""))
	var flying: Array = _alive_plane_ids(flow.get("flying", []))
	if bool(flow.get("aborted", false)) or flying.is_empty():
		var aborted_outcome := {"aborted": true, "detail": "任务中止：没有可执行任务或返航的飞机"}
		flow["outcome"] = aborted_outcome
		flow["returning"] = []
		state.erase("airMissionFlow")
		clear_caches()
		_log("空军任务中止：%s → %s（14.2f-E）" % [kind, target])
		return Result.success({"finished": true, "outcome": aborted_outcome, "kind": kind,
			"target": target, "flow": flow})
	flow["flying"] = flying
	var outcome: Dictionary = {}
	var returning: Array = []
	if kind == "fighter-sweep":
		var missions: Dictionary = state.get("airMissions", {}) if state.get("airMissions", {}) is Dictionary else {}
		var mission_copy: Dictionary = (missions as Dictionary).duplicate(true)
		mission_copy[str(flow.get("side", ""))] = {"kind": kind, "planes": flying.duplicate(),
			"target": target, "outcome": (flow.get("airCombat", {}) as Dictionary).duplicate(true)}
		state["airMissions"] = mission_copy
		var combat_report: Dictionary = flow.get("airCombat", {}) if flow.get("airCombat", {}) is Dictionary else {}
		outcome = {"kind": kind, "target": target, "outcome": combat_report.duplicate(true),
			"detail": str(combat_report.get("detail", "空战已结算"))}
		returning = _surviving_plane_ids(flying)
		_log("空军任务结算：%s → %s（14.2f-F）" % [kind, target])
	else:
		var context := AirPlanning.context(self)
		context.merge(_action_context(), true)
		var options: Dictionary = (flow.get("options", {}) as Dictionary).duplicate(true) if flow.get("options", {}) is Dictionary else {}
		var flak: Dictionary = flow.get("flak", {}) if flow.get("flak", {}) is Dictionary else {}
		if bool(flak.get("applies", false)) and bool(flak.get("hit", false)):
			options["afterFlak"] = true
		var executed := AirMissionActions.execute(context, kind, flying, target, "", options)
		if not executed.ok:
			return executed
		_apply_action_patch(executed.value.patch)
		outcome = executed.value.get("result", {}) if executed.value.get("result") is Dictionary else {}
		returning = _surviving_plane_ids(flying)
		_log("空军任务结算：%s → %s（14.2f-F）" % [kind, target])
	if returning.is_empty():
		flow["outcome"] = outcome
		flow["returning"] = []
		state.erase("airMissionFlow")
		clear_caches()
		_log("空军任务结束：无可返航飞机")
		return Result.success({"finished": true, "outcome": outcome, "kind": kind,
			"target": target, "flow": flow})
	flow["outcome"] = outcome
	flow["returning"] = returning
	flow["step"] = "returnToBase"
	state["airMissionFlow"] = flow
	return Result.success({"flow": air_mission_flow(), "step": "returnToBase", "outcome": outcome,
		"kind": kind, "target": target})


## 当前返航步骤的逐机候选（基地与图外机场均由规则层按航程筛好）；共享 UI 只展示与选点。
func air_return_options() -> Array:
	var flow := _air_flow()
	if flow.is_empty() or str(flow.get("step", "")) != "returnToBase":
		return []
	var side := str(flow.get("side", ""))
	var target := str(flow.get("target", ""))
	var origins: Dictionary = flow.get("origins", {}) if flow.get("origins", {}) is Dictionary else {}
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var box_cb: Variant = context.get("airBoxDistance", null)
	var rows: Array = []
	for raw_id: Variant in (flow.get("returning", []) if flow.get("returning", []) is Array else []):
		var id := str(raw_id)
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id) is Dictionary else {}
		if unit.is_empty() or int(unit.get("steps", 0)) <= 0:
			continue
		var definition: Dictionary = catalog.aircraft.get(str(unit.get("definitionId", "")), {})
		var range_max := int(definition.get("rangeHexes", 0))
		var origin := str(origins.get(id, ""))
		var bases: Array = []
		for raw_base: Variant in state.airBases:
			if not raw_base is Dictionary:
				continue
			var base: Dictionary = raw_base
			if str(base.get("side", "")) != side or str(base.get("kind", "hex")) != "hex":
				continue
			var hex := str(base.get("hex", ""))
			if hex == "" or not board.area.has(hex):
				continue
			var dist := int(board.distance(target, hex))
			if dist >= 0 and dist <= range_max:
				bases.append({"hex": hex, "label": hex, "departure": hex == origin})
		var box_available := origin == ""
		if not box_available and box_cb is Callable and (box_cb as Callable).is_valid():
			var box_dist := int((box_cb as Callable).call(unit, target))
			box_available = box_dist >= 0 and box_dist <= range_max
		rows.append({"id": id, "name": str(unit.get("name", id)), "origin": origin,
			"departure": origin, "fromBox": origin == "", "bases": bases,
			"boxAvailable": box_available})
	return rows


func air_mission_return(returns := []) -> Dictionary:
	var flow := _air_flow()
	if flow.is_empty():
		return Result.failure("smolensk:air-mission", "没有进行中的空军任务")
	if str(flow.get("step", "")) != "returnToBase":
		return Result.failure("smolensk:air-step", "当前不在返航步骤")
	var side := str(flow.get("side", ""))
	var target := str(flow.get("target", ""))
	var origins: Dictionary = flow.get("origins", {}) if flow.get("origins", {}) is Dictionary else {}
	var chosen: Dictionary = {}
	if returns is Array:
		for raw_row: Variant in (returns as Array):
			if raw_row is Dictionary:
				var row: Dictionary = raw_row
				var id := str(row.get("aircraftId", row.get("unitId", "")))
				if id != "":
					chosen[id] = row
	var context := AirPlanning.context(self)
	context.merge(_action_context(), true)
	var box_cb: Variant = context.get("airBoxDistance", null)
	var plans: Array = []
	for raw_id: Variant in (flow.get("returning", []) if flow.get("returning", []) is Array else []):
		var id := str(raw_id)
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id) is Dictionary else {}
		if unit.is_empty() or int(unit.get("steps", 0)) <= 0:
			continue
		var definition: Dictionary = catalog.aircraft.get(str(unit.get("definitionId", "")), {})
		var range_max := int(definition.get("rangeHexes", 0))
		var origin := str(origins.get(id, ""))
		var row: Dictionary = chosen.get(id, {}) if chosen.get(id, {}) is Dictionary else {}
		var off_box := bool(row.get("offMapBox", false))
		var base_hex := str(row.get("baseHex", ""))
		if row.is_empty() or (not off_box and base_hex == ""):
			if origin == "":
				off_box = true
			else:
				base_hex = origin
		var plane_name := str(unit.get("name", id))
		if off_box:
			if origin != "":
				if not (box_cb is Callable and (box_cb as Callable).is_valid()):
					return Result.failure("smolensk:air-return-range", "无法计算图外机场返航距离")
				var box_dist := int((box_cb as Callable).call(unit, target))
				if box_dist < 0 or box_dist > range_max:
					return Result.failure("smolensk:air-return-range",
						"%s 返航图外机场超出航程（%d / %d）" % [plane_name, box_dist, range_max])
			plans.append({"id": id, "offMapBox": true, "baseHex": ""})
		else:
			if base_hex == "":
				return Result.failure("smolensk:air-return-base", "%s 未选返航基地（14.1c）" % plane_name)
			var base_ok := false
			for raw_base: Variant in state.airBases:
				if raw_base is Dictionary:
					var base: Dictionary = raw_base
					if str(base.get("side", "")) == side and str(base.get("hex", "")) == base_hex \
							and str(base.get("kind", "hex")) == "hex":
						base_ok = true
						break
			if not base_ok:
				return Result.failure("smolensk:air-return-base",
					"%s 的返航点不是本方空军基地（14.1c）" % plane_name)
			var dist := int(board.distance(target, base_hex))
			if dist < 0 or dist > range_max:
				return Result.failure("smolensk:air-return-range",
					"%s 返航基地超出航程（%d / %d）" % [plane_name, dist, range_max])
			plans.append({"id": id, "offMapBox": false, "baseHex": base_hex})
	var returned: Array = []
	for row: Dictionary in plans:
		var id := str(row.get("id", ""))
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id) is Dictionary else {}
		if unit.is_empty():
			continue
		if bool(row.get("offMapBox", false)):
			unit["hex"] = ""
			unit["box"] = "air"
		else:
			unit["hex"] = str(row.get("baseHex", ""))
			unit["box"] = ""
		unit["active"] = false
		state.units[id] = unit
		returned.append({"aircraftId": id, "offMapBox": bool(row.get("offMapBox", false)),
			"baseHex": str(row.get("baseHex", ""))})
	state.erase("airMissionFlow")
	clear_caches()
	_log("空军任务返航（14.1c）：%d 架返回并转非激活" % returned.size())
	return Result.success({"finished": true, "returns": returned, "kind": str(flow.get("kind", "")),
		"target": target, "flow": flow})


func artillery_candidates() -> Array:
	var side: String = actor()
	var rows: Array = []
	for unit: Dictionary in state.units.values():
		if unit.get("side") != side or unit.get("combat", false) != true or unit.get("hex", "") == "":
			continue
		if str(unit.get("kind", "")) == "aircraft":
			continue
		var stats := unit_stats(unit)
		if float(stats.get("barrage", 0)) >= 1.0 and float(stats.get("range", 0)) >= 1.0:
			rows.append(unit)
	return rows


func _barrage_hex_key(target: String) -> String:
	return BarrageActions.hex_key(state, target)


## §10.0–10.1b：炮兵炮击宣告前的完整校验与预览；付款按移位前初始列计费。
## options 可带 targetKind（combat-units/airbase/port/trainbusting）、batteries（逐炮发射计划）。
func artillery_barrage_preview(unit_ids: Array, target: String, options: Dictionary = {}) -> Dictionary:
	return BarrageActions.preview(_action_context(), unit_ids, target, options)


## §10.0d / §10.0c：作品注入给共享炮击窗的可选整体目标类别（只列当前盘面实际可打的对象）。
func barrage_target_kinds() -> Array:
	var side := actor()
	var kinds: Array = ["combat-units"]
	for raw_base: Variant in state.get("airBases", []):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) != side \
				and int((raw_base as Dictionary).get("level", 0)) > 0:
			if not kinds.has("airbase"):
				kinds.append("airbase")
			break
	for hex: String in board.cells:
		var cell: Dictionary = board.cells[hex]
		if bool(cell.get("port", false)):
			var owner := str(cell.get("portOwner", cell.get("side", "")))
			if owner != "" and owner != side:
				if not kinds.has("port"):
					kinds.append("port")
				break
	for hex: String in board.cells:
		var has_rail := false
		for neighbor: String in board.neighbors_of(hex):
			if bool(board.edge_of(hex, neighbor).get("rail", false)):
				has_rail = true
				break
		if has_rail:
			if not kinds.has("trainbusting"):
				kinds.append("trainbusting")
			break
	return kinds


func _barrage_shift_label(key: String) -> String:
	match key:
		"density": return "密度"
		"terrain": return "地形"
		"hedgehog": return "环形工事"
		"spotter": return "缺观察员"
		"strategicTarget": return "战略目标"
		"shortRange": return "近距空袭"
	return key


func _barrage_number_text(value: float) -> String:
	return str(int(roundi(value))) if is_equal_approx(value, roundf(value)) else str(snappedf(value, 0.01))


func _barrage_independent(unit: Dictionary) -> bool:
	var stats: Dictionary = unit_stats(unit)
	return unit.get("independentRe", false) == true or stats.get("independentRe", false) == true


func _barrage_max_re(unit: Dictionary) -> int:
	var stats: Dictionary = unit_stats(unit)
	var printed := int(unit.get("printedRe", stats.get("printedRe", 1)))
	return maxi(1, mini(printed, int(unit.get("steps", 1))))


func _barrage_source_rows(unit_ids: Array, amount: int) -> Array:
	var rows: Array = []
	if amount <= 0:
		return rows
	for raw: Variant in BarrageActions.payment_sources_for(_action_context(), unit_ids, amount):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "":
			continue
		var subject := "补给站"
		if state.units.has(id) and state.units[id] is Dictionary:
			subject = str((state.units[id] as Dictionary).get("name", subject))
		rows.append({"id": id, "hex": str(row.get("hex", "")),
			"tokens": int(row.get("tokens", 0)), "subject": subject})
	return rows


## §10.0–§10.1b 炮击窗体只读投影：预览 + 可选目标列/横移/独立 RE 选项 + 21.10 弹药缓存选项
## （每档给出付后余额与共同足额来源）。查表、费用、弹药与来源判据全部留在规则/运行时。
func barrage_projection(unit_ids: Array, target: String, options: Dictionary = {}) -> Dictionary:
	var preview_res := BarrageActions.preview(_action_context(), unit_ids, target, options)
	if not preview_res.ok:
		return {"ok": false, "errorCode": str(preview_res.get("errorCode", "smolensk:barrage")),
			"message": str(preview_res.get("errorMessage", "当前不能炮击"))}
	var plan: Dictionary = preview_res.value
	var target_kind := str(plan.get("targetKind", options.get("targetKind", "combat-units")))
	var facility := bool(plan.get("facility", false))
	var table_raw: Dictionary = barrage_table("barrage-vs-facility" if facility else "barrage")
	var cols_raw: Variant = table_raw.get("columns", [])
	var columns: Array = (cols_raw as Array).duplicate(true) if cols_raw is Array else []
	var shifts: Array = []
	if not facility:
		var raw_shifts: Variant = plan.get("shifts", {})
		if raw_shifts is Dictionary:
			for key: String in ["density", "terrain", "hedgehog", "spotter", "strategicTarget", "shortRange"]:
				var amount := float((raw_shifts as Dictionary).get(key, 0))
				if not is_zero_approx(amount):
					shifts.append({"label": _barrage_shift_label(key),
						"value": "%+d" % int(roundi(amount))})
	var overrides := {}
	var raw_bats: Variant = options.get("batteries", [])
	if raw_bats is Array:
		for raw: Variant in (raw_bats as Array):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) != "":
				overrides[str((raw as Dictionary).get("id", ""))] = int((raw as Dictionary).get("firingRe", 0))
	var re_choices: Array = []
	var seen_ids := {}
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		if id == "" or seen_ids.has(id):
			continue
		seen_ids[id] = true
		var unit: Dictionary = state.units.get(id, {}) if state.units.get(id, {}) is Dictionary else {}
		if unit.is_empty() or not _barrage_independent(unit):
			continue
		var max_re := _barrage_max_re(unit)
		var chosen := max_re
		if overrides.has(id) and int(overrides[id]) >= 1:
			chosen = clampi(int(overrides[id]), 1, max_re)
		var entries: Array = []
		for value: int in range(1, max_re + 1):
			entries.append({"id": str(value), "label": str(value)})
		re_choices.append({"unitId": id, "entries": entries, "chosen": str(chosen)})
	var cost := int(plan.get("cost", 0))
	var side := actor()
	var held := 0
	var caches_raw: Variant = state.get("supplyCaches", {})
	if caches_raw is Dictionary:
		held = int((caches_raw as Dictionary).get(side, 0))
	var can_shells := cost > 0 and held > 0 and BarrageActions.has_friendly_hq(_action_context(), side)
	var max_shells := mini(held, (cost + 1) / 2) if can_shells else 0
	var shell_options: Array = []
	for count: int in range(0, max_shells + 1):
		var remaining := maxi(0, cost - mini(count * 2, cost))
		var source_rows: Array = _barrage_source_rows(unit_ids, remaining) if remaining > 0 else []
		shell_options.append({"id": str(count), "count": count, "label": "缓存×%d" % count,
			"remaining": remaining, "sources": source_rows})
	var base_text := ""
	var base_raw: Variant = plan.get("airbase", {})
	if base_raw is Dictionary and not (base_raw as Dictionary).is_empty():
		base_text = "%s 级" % str((base_raw as Dictionary).get("level", 1))
	var port_text := ""
	if target_kind == "port":
		var pd_raw: Variant = state.get("portDamage", {})
		if pd_raw is Dictionary:
			port_text = str(int((pd_raw as Dictionary).get(target, 0)))
	return {"ok": true, "preview": plan.duplicate(true), "facility": facility,
		"columns": columns, "shifts": shifts, "reChoices": re_choices,
		"shellOptions": shell_options, "baseText": base_text, "portDamageText": port_text,
		"cost": cost, "strengthText": _barrage_number_text(float(plan.get("strength", 0.0)))}


## §10.0a 目标方挂起选损只读投影：候选取目标格内目标方战斗单位，required 以可用步数封顶。
func barrage_loss_projection() -> Dictionary:
	var pending_raw: Variant = state.get("pending", {})
	var pending: Dictionary = pending_raw if pending_raw is Dictionary else {}
	if str(pending.get("kind", "")) != "barrage-losses":
		return {"ok": false, "errorCode": "smolensk:barrage-loss", "message": "没有待分配的炮击损失"}
	var side := str(pending.get("side", ""))
	var target := str(pending.get("target", ""))
	var units: Array = []
	var available := 0
	for unit: Dictionary in units_at(target):
		if str(unit.get("side", "")) != side or not bool(unit.get("combat", false)):
			continue
		var steps := maxi(0, int(unit.get("steps", 0)))
		units.append({"id": str(unit.get("id", "")), "name": str(unit.get("name", unit.get("id", ""))),
			"hex": str(unit.get("hex", "")), "steps": steps})
		available += steps
	var required := mini(maxi(0, int(pending.get("required", 0))), available)
	return {"ok": true, "pairKey": "%s:%s:%d:%s" % [target, side, required, str(pending.get("code", ""))],
		"target": target, "side": side, "enemy": side, "required": required, "available": available,
		"units": units, "code": str(pending.get("code", "")), "dg": bool(pending.get("dg", false))}




## §10.0a/§10.0c：开火；options 可带 losses/deferLosses/shells 与 preview 的选项。
func artillery_barrage(unit_ids: Array, target: String, source_id := "",
		options: Dictionary = {}) -> Dictionary:
	var fired := BarrageActions.fire(_action_context(), unit_ids, target, source_id, options)
	if not fired.ok:
		return fired
	_apply_action_patch(fired.value.patch)
	return Result.success(fired.value.report)


## §10.0a：目标方在挂起窗口里分配炮击步损。
func barrage_allocate_losses(allocations: Array, acting_side := "") -> Dictionary:
	var allocated := BarrageActions.allocate_losses(_action_context(), allocations, acting_side)
	if not allocated.ok:
		return allocated
	_apply_action_patch(allocated.value.patch)
	return Result.success(allocated.value.report)


## ── 专规 3.3b 治安需求 / 通规 14.8 运输破坏标记 ──
func trainbusting_markers() -> Array:
	var result: Array = []
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") == "trainbusting":
			result.append(marker)
	return result


## 进入敌方运输破坏区：标记格 +1 MP；相邻格对非步行单位 +1 MP（14.8b/c，重叠不叠加）。
func _trainbusting_surcharge(side: String, mobility: String, to_hex: String) -> float:
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") != "trainbusting" or marker.get("side", "") == side:
			continue
		if marker.get("hex", "") == to_hex:
			return 1.0
		if mobility != "leg" and board.neighbors_of(str(marker.get("hex", ""))).has(to_hex):
			return 1.0
	return 0.0


func security_cities() -> Array:
	var rows: Array = []
	var axis_combat: Dictionary = board.combat_hexes(state, "axis")
	for hex: String in board.cells:
		var cell: Dictionary = board.cells[hex]
		if not cell.has("city"):
			continue
		var occupied := false
		for unit: Dictionary in units_at(hex):
			if unit.get("side", "") == "axis" and unit.get("attackCapable", false):
				occupied = true
				break
		var covered := false
		for neighbor: String in board.neighbors_of(hex):
			if axis_combat.has(neighbor):
				covered = true
				break
		var has_marker := false
		for marker: Dictionary in state.get("markers", []):
			if marker.get("kind", "") == "trainbusting" and marker.get("hex", "") == hex \
					and marker.get("cause", "") == "securityNeeds":
				has_marker = true
				break
		var city: Dictionary = cell.city
		rows.append({"hex": hex, "name": str(city.get("name", "")),
			"control": str(state.control.get(hex, "")), "attackCapable": occupied,
			"axisZoc": covered, "hasSecurityMarker": has_marker})
	return rows


func security_review() -> Dictionary:
	var changes: Dictionary = AxisRules.security_changes(security_cities(), state.phase)
	changes["markers"] = trainbusting_markers()
	return changes


## 专规 3.3b：任意阶段可补放治安标记，只能放在检查结果所列的城市格。
func place_security_marker(hex: String) -> Dictionary:
	if state.outcome != "" or not board.area.has(hex):
		return Result.failure("smolensk:security-hex", "无效城市格")
	var review := security_review()
	if not review.get("placeAt", []).has(hex):
		return Result.failure("smolensk:security-not-needed", "该城当前不需要治安标记")
	state.markers.append({"id": "trainbusting:%s:security" % hex, "kind": "trainbusting",
		"hex": hex, "side": "soviet", "cause": "securityNeeds"})
	_log("治安标记 → %s（3.3b）" % hex)
	return Result.success(true)


## 专规 3.3b：仅清理阶段可移除满足条件或已转苏控城市的治安标记。
func remove_security_marker(hex: String) -> Dictionary:
	if state.outcome != "" or state.phase != Phase.CLEANUP:
		return Result.failure("smolensk:security-phase", "仅清理阶段可移除治安标记")
	var review := security_review()
	if not review.get("removeAt", []).has(hex):
		return Result.failure("smolensk:security-still-needed", "该城治安需求尚未满足")
	var kept: Array = []
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") == "trainbusting" and marker.get("hex", "") == hex \
				and marker.get("cause", "") == "securityNeeds":
			continue
		kept.append(marker)
	if kept.size() == state.markers.size():
		return Result.failure("smolensk:security-marker", "该城没有治安标记")
	state["markers"] = kept
	_log("移除治安标记 %s（3.3b）" % hex)
	return Result.success(true)


## ── 专规 3.4 / 3.4a 装甲集群分界线 ──
func _hex_cr(hex: String) -> Array:
	var parts := hex.split(".")
	if parts.size() != 2:
		return [0, 0]
	return [int(parts[0]), int(parts[1])]


func _panzer_boundary_path() -> Array:
	if not _panzer_path.is_empty():
		return _panzer_path
	var raw: Variant = catalog.documents.mapConfig.get("panzerGroupBoundary", [])
	if not (raw is Array) or raw.is_empty():
		return []
	var pair: Array = raw[0] if raw[0] is Array else raw
	if pair.size() < 2:
		return []
	var first: Dictionary = pair[0]
	var last: Dictionary = pair[pair.size() - 1]
	var start := "%02d.%02d" % [int(first.col), int(first.row)]
	var end := "%02d.%02d" % [int(last.col), int(last.row)]
	var previous := {start: null}
	var queue: Array = [start]
	while not queue.is_empty():
		var current: String = queue.pop_front()
		if current == end:
			break
		for next: String in board.neighbors_of(current):
			if previous.has(next):
				continue
			var edge: Dictionary = board.edge_of(current, next)
			if edge.get("multiTrack", false) != true:
				continue
			previous[next] = current
			queue.append(next)
	if not previous.has(end):
		return []
	var path: Array = []
	var node: Variant = end
	while node != null:
		path.append(str(node))
		node = previous.get(node, null)
	path.reverse()
	_panzer_path = path
	return _panzer_path


func _panzer_boundary_side(hex: String) -> String:
	var path := _panzer_boundary_path()
	if path.is_empty():
		return "onLine"
	var cr := _hex_cr(hex)
	var col: int = cr[0]
	var row: int = cr[1]
	var rows: Array = []
	var western: Array = []
	var eastern: Array = []
	for phex: String in path:
		var p := _hex_cr(phex)
		if int(p[0]) == col:
			rows.append(int(p[1]))
		elif int(p[0]) < col:
			western.append(p)
		elif eastern.is_empty():
			eastern.append(p)
	if not rows.is_empty():
		var low: int = rows.min()
		var high: int = rows.max()
		if row > high:
			return "north"
		if row < low:
			return "south"
		return "onLine"
	var west: Array = western.back() if not western.is_empty() else _hex_cr(str(path[0]))
	var east: Array = eastern[0] if not eastern.is_empty() else _hex_cr(str(path[path.size() - 1]))
	var span: float = float(int(east[0]) - int(west[0]))
	if is_zero_approx(span):
		if row > int(west[1]):
			return "north"
		if row < int(west[1]):
			return "south"
		return "onLine"
	var line_row: float = float(int(west[1])) + (float(col - int(west[0])) / span) * float(int(east[1]) - int(west[1]))
	var delta: float = float(row) - line_row
	if absf(delta) < 0.5:
		return "onLine"
	return "north" if delta > 0.0 else "south"


func _orsha_hex() -> String:
	for hex: String in board.cells:
		var cell: Dictionary = board.cells[hex]
		if cell.has("city") and str(cell.city.get("name", "")) == "Orsha":
			return hex
	return "18.18"


func _panzer_option_ignored() -> bool:
	var options: Dictionary = state.get("options", {})
	if options.has("panzerDividingLine"):
		return not bool(options.panzerDividingLine)
	for item: Variant in options.get("agreedOptions", []):
		var text := str(item)
		if text.contains("4.1a") and text.contains("3.4") and not text.contains("3.4b"):
			return true
	return false


func _panzer_raw_obligations() -> Array:
	var rules: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	var end_date := str(rules.get("panzerGroupConstraintEnd", ""))
	var date := str(state.get("date", board.date))
	if _panzer_option_ignored() or (end_date != "" and date >= end_date):
		return []
	var groups := {"guderian": [], "hoth": []}
	for unit: Dictionary in state.units.values():
		if unit.get("side", "") != "axis" or str(unit.get("hex", "")) == "" or unit.get("kind", "") == "aircraft":
			continue
		var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		var group := str(definition.get("panzerGroup", ""))
		if groups.has(group):
			groups[group].append(unit)
	var orsha := _orsha_hex()
	var orsha_cr := _hex_cr(orsha)
	var west_cr := _hex_cr(str(_panzer_boundary_path()[0])) if not _panzer_boundary_path().is_empty() else [19, 19]
	var obligations: Array = []
	for group: String in ["guderian", "hoth"]:
		var members: Array = groups[group]
		if members.is_empty():
			continue
		var other_group := "hoth" if group == "guderian" else "guderian"
		var others: Array = groups[other_group]
		var cross: Array = []
		for unit: Dictionary in members:
			for other: Dictionary in others:
				if unit.hex == other.hex or board.neighbors_of(str(unit.hex)).has(str(other.hex)):
					cross.append(str(unit.id))
					break
		if not cross.is_empty():
			obligations.append({"group": group, "unitIds": cross, "reason": "crossGroupStackedOrAdjacent"})
			continue
		var allowed := "south" if group == "guderian" else "north"
		var wrong: Array = []
		for unit: Dictionary in members:
			var cr := _hex_cr(str(unit.hex))
			var in_scope: bool = int(cr[0]) >= int(west_cr[0]) and int(cr[0]) > int(orsha_cr[0])
			if not in_scope:
				continue
			var side := _panzer_boundary_side(str(unit.hex))
			if side != "onLine" and side != allowed:
				wrong.append(str(unit.id))
		if not wrong.is_empty():
			obligations.append({"group": group, "unitIds": wrong, "reason": "wrongSideOfLineEastOfOrsha"})
	return obligations


func panzer_dg_obligations() -> Array:
	var resolved: Dictionary = state.get("panzerDgResolved", {})
	return _panzer_raw_obligations().filter(func(item: Dictionary): return not resolved.has(str(item.group)))


func apply_panzer_dg(unit_id: String) -> Dictionary:
	if state.outcome != "":
		return Result.failure("smolensk:outcome", "对局已结束")
	for obligation: Dictionary in panzer_dg_obligations():
		if obligation.unitIds.has(unit_id):
			if not state.units.has(unit_id):
				return Result.failure("smolensk:panzer-unit", "单位不在场")
			var before_units: Dictionary = state.units.duplicate(true)
			state.units[unit_id]["disorganized"] = true
			_sync_dg_tops(before_units)
			state.panzerDgResolved[str(obligation.group)] = unit_id
			_log("%s 投 DG：%s（3.4a %s）" % [str(obligation.group), state.units[unit_id].get("name", unit_id), obligation.reason])
			return Result.success(true)
	return Result.failure("smolensk:panzer-dg", "该单位当前不属于 3.4a 命中单位")


func _panzer_option_enabled(token: String) -> bool:
	var options: Dictionary = state.get("options", {})
	if token == "3.4b" and options.has("panzerSupply"):
		return bool(options.panzerSupply)
	for item: Variant in options.get("agreedOptions", []):
		if str(item).contains(token):
			return true
	return false


func _panzer_rules_active() -> bool:
	if _panzer_option_ignored() or not _panzer_option_enabled("3.4b"):
		return false
	var end := str(catalog.documents.rulesConstants.get("smolensk", {}).get("panzerGroupConstraintEnd", ""))
	return end == "" or str(state.get("date", "")) < end


func _panzer_dump_allowed(dump: Dictionary, unit: Dictionary, purpose: String) -> bool:
	if not _panzer_rules_active() or str(dump.get("side", "")) != "axis" or str(unit.get("side", "")) != "axis":
		return true
	if purpose not in ["fuel", "combat", "barrage"]:
		return true
	var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
	var formation_group := str(definition.get("panzerGroup", ""))
	if formation_group == "":
		return true
	var dump_group := str(dump.get("panzerGroup", ""))
	return dump_group != "" and dump_group == formation_group


## 专规 3.4b（可选）：玩家给地图上轴方 SP 补给堆指定装甲集群归属。
func assign_dump_panzer_group(dump_id: String, group: String) -> Dictionary:
	if not _panzer_rules_active():
		return Result.failure("smolensk:panzer-group-option", "未启用 3.4b 或装甲集群分界约束已到期")
	if group not in ["guderian", "hoth"]:
		return Result.failure("smolensk:panzer-group-name", "装甲集群须为 Guderian 或 Hoth")
	if not state.dumps.has(dump_id):
		return Result.failure("smolensk:panzer-dump", "补给堆不在场")
	var dump: Dictionary = state.dumps[dump_id]
	if str(dump.get("side", "")) != "axis" or int(dump.get("tokens", 0)) <= 0:
		return Result.failure("smolensk:panzer-dump", "这里没有轴方 SP 补给堆")
	dump["panzerGroup"] = group
	_log("补给堆 %s 归属 %s（3.4b）" % [str(dump.get("hex", dump_id)), group])
	return Result.success({"dumpId": dump_id, "panzerGroup": group})


func _add_repl_supply(side: String, points: int) -> void:
	if points <= 0:
		return
	state.replSupplyPending[side] = int(state.replSupplyPending.get(side, 0)) + points
	if side != "axis" or not _panzer_rules_active():
		return
	if not state.has("supplyGroupPending"):
		state["supplyGroupPending"] = {"guderian": 0, "hoth": 0}
	# Supply Table 到货均分，奇数点归 Guderian。
	var guderian := int(ceil(points / 2.0))
	state.supplyGroupPending["guderian"] = int(state.supplyGroupPending.get("guderian", 0)) + guderian
	state.supplyGroupPending["hoth"] = int(state.supplyGroupPending.get("hoth", 0)) + (points - guderian)


## 专规 2.4：慢动员。被锁师在苏军增援阶段按当回合集团军配额解锁。
func _mobilization_rows() -> Array:
	var smol: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	var slow: Variant = smol.get("slowMobilization", {})
	if slow is Dictionary and slow.has("table"):
		return slow.get("table", [])
	return smol.get("mobilization", [])


func _mobilization_key(army: String) -> String:
	return "%d|%s" % [int(state.get("turn", 0)), army]


func _mobilization_unlocked_this_turn(army: String) -> int:
	return int(state.get("mobilizationUnlocked", {}).get(_mobilization_key(army), 0))


func mobilization_quota_for(army: String) -> int:
	var date := str(state.get("date", board.date))
	var total := 0
	for row: Dictionary in _mobilization_rows():
		if str(row.get("date", "")) == date and str(row.get("army", "")) == army:
			total += int(row.get("unlockDivisions", 0))
	return total


func mobilization_status(side := "soviet") -> Dictionary:
	var date := str(state.get("date", board.date))
	var armies := {}
	for row: Dictionary in _mobilization_rows():
		if str(row.get("date", "")) != date:
			continue
		var army := str(row.get("army", ""))
		armies[army] = int(armies.get(army, 0)) + int(row.get("unlockDivisions", 0))
	var result := {}
	for army: String in armies:
		var quota := int(armies[army])
		var used := _mobilization_unlocked_this_turn(army)
		var locked_ids: Array = []
		for id: String in state.units:
			var unit: Dictionary = state.units[id]
			if unit.get("side", "") == side and unit.get("locked", false) and str(unit.get("slowMobilizationArmy", "")) == army:
				locked_ids.append(id)
		var remaining := maxi(0, quota - used)
		result[army] = {"quota": quota, "unlocked": used, "remaining": remaining,
			"required": mini(remaining, locked_ids.size()), "lockedIds": locked_ids}
	return result


func _mobilization_unlock_refusal(unit_id: String) -> String:
	if state.outcome != "":
		return "对局已结束"
	if state.phase != Phase.REINFORCEMENT:
		return "慢动员解锁只在增援阶段进行（2.4）"
	if actor() != "soviet":
		return "只有苏军可解锁慢动员师（2.4）"
	var unit: Dictionary = state.units.get(unit_id, {})
	if unit.is_empty() or unit.get("side", "") != "soviet":
		return "只能解锁苏军单位"
	if not unit.get("locked", false):
		return "该单位未被锁定"
	var army := str(unit.get("slowMobilizationArmy", ""))
	if army == "":
		return "该单位没有慢动员集团军归属"
	if mobilization_quota_for(army) <= 0:
		return "今日该集团军没有解锁配额（2.4）"
	if _mobilization_unlocked_this_turn(army) >= mobilization_quota_for(army):
		return "该集团军本回合解锁配额已用完（2.4）"
	return ""


func can_unlock_mobilization(unit_id: String) -> bool:
	return _mobilization_unlock_refusal(unit_id) == ""


func unlock_mobilization_unit(unit_id: String) -> Dictionary:
	var refusal := _mobilization_unlock_refusal(unit_id)
	if refusal != "":
		return Result.failure("smolensk:mobilization-unlock", refusal)
	var unit: Dictionary = state.units[unit_id]
	var army := str(unit.get("slowMobilizationArmy", ""))
	unit["locked"] = false
	if not state.has("mobilizationUnlocked"):
		state["mobilizationUnlocked"] = {}
	var key := _mobilization_key(army)
	state.mobilizationUnlocked[key] = _mobilization_unlocked_this_turn(army) + 1
	_log("%s 集团军 %s 解锁（2.4，剩余 %d）" % [army, unit.get("name", unit_id),
		maxi(0, mobilization_quota_for(army) - _mobilization_unlocked_this_turn(army))])
	return Result.success({"unitId": unit_id, "army": army,
		"remaining": maxi(0, mobilization_quota_for(army) - _mobilization_unlocked_this_turn(army))})


## 与 Web 版 2.4 面板一致：按集团军整批提交，选中数必须等于本回合应解锁数。
func unlock_mobilization_batch(army: String, ids: Array) -> Dictionary:
	var status: Dictionary = mobilization_status("soviet")
	if not status.has(army):
		return Result.failure("smolensk:mobilization-army", "今日该集团军没有解锁配额（2.4）")
	var group: Dictionary = status[army]
	var required := int(group.get("required", 0))
	if required <= 0:
		return Result.failure("smolensk:mobilization-none", "该集团军本回合没有待解锁的师")
	var seen := {}
	for raw: Variant in ids:
		var unit_id := str(raw)
		if seen.has(unit_id) or not group.get("lockedIds", []).has(unit_id):
			return Result.failure("smolensk:mobilization-unit", "只能选择该集团军仍锁定的不同师")
		seen[unit_id] = true
	if ids.size() != required:
		return Result.failure("smolensk:mobilization-fill", "须等额选择 %d 个师" % required)
	var unlocked: Array = []
	for raw: Variant in ids:
		var unit_id := str(raw)
		var result := unlock_mobilization_unit(unit_id)
		if not result.ok:
			return result
		unlocked.append(unit_id)
	return Result.success({"army": army, "unlockedIds": unlocked, "required": required})


## 专规 2.4：慢动员整方提交（多集团军一次提交，先全量校验再原子落盘）。
func mobilization_submit(groups: Dictionary) -> Dictionary:
	if state.outcome != "":
		return Result.failure("smolensk:mobilization-phase", "对局已结束")
	if state.phase != Phase.REINFORCEMENT:
		return Result.failure("smolensk:mobilization-phase", "慢动员解锁只在增援阶段进行（2.4）")
	if actor() != "soviet":
		return Result.failure("smolensk:mobilization-side", "只有苏军可解锁慢动员师（2.4）")
	var status: Dictionary = mobilization_status("soviet")
	var required_groups := {}
	for army: String in status:
		if int((status[army] as Dictionary).get("required", 0)) > 0:
			required_groups[army] = status[army]
	if required_groups.is_empty():
		return Result.failure("smolensk:mobilization-none", "该集团军本回合没有待解锁的师")
	var normalized := {}
	for raw_army: Variant in groups.keys():
		var army := str(raw_army)
		if not required_groups.has(army):
			return Result.failure("smolensk:mobilization-army", "今日该集团军没有解锁配额（2.4）")
		var raw_ids: Variant = groups[raw_army]
		if not raw_ids is Array:
			return Result.failure("smolensk:mobilization-unit", "只能选择该集团军仍锁定的不同师")
		var group: Dictionary = required_groups[army]
		var locked_ids: Array = group.get("lockedIds", [])
		var seen: Dictionary = {}
		var ids: Array = []
		for raw_id: Variant in raw_ids:
			var unit_id := str(raw_id)
			if seen.has(unit_id) or not locked_ids.has(unit_id):
				return Result.failure("smolensk:mobilization-unit", "只能选择该集团军仍锁定的不同师")
			seen[unit_id] = true
			ids.append(unit_id)
		var required := int(group.get("required", 0))
		if ids.size() != required:
			return Result.failure("smolensk:mobilization-fill", "须等额选择 %d 个师" % required)
		normalized[army] = ids
	if normalized.size() != required_groups.size():
		return Result.failure("smolensk:mobilization-incomplete",
			"还有 %d 个集团军未选满配额" % (required_groups.size() - normalized.size()))
	if not state.has("mobilizationUnlocked"):
		state["mobilizationUnlocked"] = {}
	var unlocked: Array = []
	var summary := {}
	for raw_army: Variant in normalized.keys():
		var army := str(raw_army)
		var ids: Array = normalized[raw_army]
		for unit_id: String in ids:
			var unit: Dictionary = state.units.get(unit_id, {})
			if unit.is_empty():
				continue
			unit["locked"] = false
			unlocked.append(unit_id)
		var key := _mobilization_key(army)
		state.mobilizationUnlocked[key] = _mobilization_unlocked_this_turn(army) + ids.size()
		var remaining := maxi(0, mobilization_quota_for(army) - _mobilization_unlocked_this_turn(army))
		summary[army] = {"unlockedIds": ids.duplicate(), "remaining": remaining}
		_log("%s 集团军整批解锁 %d 个师（2.4，剩余 %d）" % [army, ids.size(), remaining])
	return Result.success({"groups": summary, "unlockedIds": unlocked})


## 通规 10.0c / 14.8c：空军运输破坏任务成功后在目标格放本方的运输破坏标记。
func place_air_trainbusting(target: String, side: String) -> Dictionary:
	if not board.area.has(target):
		return Result.failure("smolensk:trainbusting-hex", "无效目标格")
	for marker: Dictionary in state.get("markers", []):
		if marker.get("kind", "") == "trainbusting" and marker.get("hex", "") == target:
			return Result.success(marker)
	var marker := {"id": "trainbusting:%s:air" % target, "kind": "trainbusting",
		"hex": target, "side": side, "cause": "airMission"}
	state.markers.append(marker)
	return Result.success(marker)


## ── B 阶段增援到达链（OCS 13.6 / 专规 1.6a、2.1、2.4）──

func arrival_plan(side := "", date := "") -> Dictionary:
	return Arrivals.plan(self, side, date)


func arrival_place(index: int, hex: String, record_id := "", in_air_box := false) -> Dictionary:
	var placed := Arrivals.place(self, index, hex, record_id, in_air_box)
	if placed.ok:
		_log("增援落位 %s → %s" % [hex if hex != "" else "盒", str(placed.value.get("units", []))])
	return placed


func arrival_remove(index: int) -> Dictionary:
	return Arrivals.apply_removal(self, index)


func arrival_library(side: String, filter := "") -> Array:
	return Arrivals.library_records(self, side, filter)


func arrival_aircraft_library(side: String) -> Array:
	return Arrivals.aircraft_records(self, side)

## ── 可变增援、特殊补员与重建（专规 §1.6b/1.6c、§3.3c、§3.6）──

func variable_reinforcement_record(side := "") -> Dictionary:
	var key := "%d|%s" % [int(state.get("turn", 1)), side if side != "" else actor()]
	return state.get("variableRepl", {}).get(key, {})


func roll_variable_reinforcement() -> Dictionary:
	if state.phase != Phase.REINFORCEMENT or is_setup_open() or state.outcome != "" or not state.pending.is_empty():
		return Result.failure("smolensk:variable-repl-phase", "只能在增援阶段掷可变增援表")
	var side: String = actor()
	var key := "%d|%s" % [int(state.get("turn", 1)), side]
	if state.get("variableRepl", {}).has(key):
		return Result.failure("smolensk:variable-repl-done", "本回合该方的可变增援已掷")
	var date: String = str(board.date)
	var rolls := {}
	var supply_faces := _roll_dice(2)
	var repl_faces := _roll_dice(2)
	if supply_faces.size() < 2 or repl_faces.size() < 2:
		return Result.failure("smolensk:variable-repl-dice", "掷骰失败")
	rolls["supply"] = int(supply_faces[0]) + int(supply_faces[1])
	rolls["repl"] = int(repl_faces[0]) + int(repl_faces[1])
	var constants: Dictionary = catalog.documents.rulesConstants.get("smolensk", {})
	var exit_from := str(constants.get("variableExitStart", ""))
	if side == "axis" and exit_from != "" and date >= exit_from and not bool(state.get("variableExitResolved", false)):
		var exit_faces := _roll_dice(1)
		if exit_faces.size() == 1:
			rolls["exit"] = int(exit_faces[0])
	var event_from := str(constants.get("randomEventFrom", ""))
	var event_to := str(constants.get("randomEventTo", ""))
	if side == "axis" and event_from != "" and event_to != "" and date >= event_from and date <= event_to:
		var event_faces := _roll_dice(2)
		if event_faces.size() == 2:
			rolls["random"] = int(event_faces[0]) + int(event_faces[1])
	var planned := VariableReinforcement.plan(self, side, date, rolls)
	if not planned.ok:
		return planned
	var value: Dictionary = planned.value
	value["rolls"] = rolls
	state.variableRepl[key] = value.duplicate(true)
	var repl: Dictionary = value.get("replacements", {})
	var holdings: Dictionary = state.replHoldings[side]
	for kind: String in ["ftr", "tac", "pax", "eq"]:
		holdings[kind] = int(holdings.get(kind, 0)) + int(repl.get(kind, 0))
	_add_repl_supply(side, int(value.get("sp", 0)))
	var event: Variant = value.get("randomEvent")
	if event is Dictionary and not event.is_empty():
		if str(event.get("kind", "")) == "supply_train":
			var train_sp := int(event.get("sp", 2))
			_add_repl_supply(side, train_sp)
			if not state.has("supplyTrainPending"):
				state["supplyTrainPending"] = {"axis": 0, "soviet": 0}
			state.supplyTrainPending[side] = int(state.supplyTrainPending.get(side, 0)) + train_sp
		elif str(event.get("kind", "")) == "aircraft":
			_deactivate_event_aircraft(side, str(event.get("aircraft", "")))
	var exit: Variant = value.get("variableExit")
	if exit is Dictionary and bool(exit.get("resolved", false)):
		state["variableExitResolved"] = true
		_remove_formation_everywhere(str(exit.get("formation", "")))
	_log(str(value.get("detail", "可变增援")))
	return Result.success(value)


func detrainable_supply_candidates(side := "") -> Array:
	var use_side: String = side if side != "" else actor()
	if state.phase != Phase.REINFORCEMENT or is_setup_open():
		return []
	var net: RefCounted = board.supply_network(state, use_side)
	var out: Array = []
	for hex: String in board.area:
		if net.has_connected_unload_site(hex):
			out.append(hex)
	out.sort()
	return out


func free_rail_supply_candidates(side := "") -> Array:
	var use_side: String = side if side != "" else actor()
	var out: Array = []
	for hex: String in detrainable_supply_candidates(use_side):
		if board.cells.get(hex, {}).has("city"):
			out.append(hex)
	return out


func variable_supply_candidates() -> Array:
	if state.phase != Phase.REINFORCEMENT or is_setup_open():
		return []
	var side: String = actor()
	var pending_total := int(state.get("replSupplyPending", {}).get(side, 0))
	var train_pending := int(state.get("supplyTrainPending", {}).get(side, 0))
	if pending_total <= 0:
		return []
	var regular_pending := maxi(0, pending_total - train_pending)
	var out: Array = []
	if regular_pending > 0:
		out = Arrivals.edge_source_candidates(self, side, str(board.date))
		var used: Dictionary = (state.get("freeRailSpCities", {}) as Dictionary).get(side, {})
		for hex: String in free_rail_supply_candidates(side):
			if not used.has(hex) and not out.has(hex):
				out.append(hex)
	if train_pending > 0:
		for hex: String in detrainable_supply_candidates(side):
			if not out.has(hex):
				out.append(hex)
	return out


func place_variable_supply(hex: String) -> Dictionary:
	if state.phase != Phase.REINFORCEMENT or is_setup_open():
		return Result.failure("smolensk:variable-supply-phase", "当前不在增援阶段")
	var side: String = actor()
	if int(state.get("replSupplyPending", {}).get(side, 0)) <= 0:
		return Result.failure("smolensk:variable-supply-empty", "没有待放置的 SP")
	var free_candidates := free_rail_supply_candidates(side)
	var detrainable := detrainable_supply_candidates(side)
	var edge_sources: Array = Arrivals.edge_source_candidates(self, side, str(board.date))
	var train_pending := int(state.get("supplyTrainPending", {}).get(side, 0))
	var regular_pending := maxi(0, int(state.get("replSupplyPending", {}).get(side, 0)) - train_pending)
	if not variable_supply_candidates().has(hex):
		return Result.failure("smolensk:variable-supply-hex", "SP 只能落到本国边缘补给源或可用宽轨/标准轨连通的可卸货城市格（2.1/3.1、13.3c）")
	var used_city: Dictionary = state.get("freeRailSpCities", {})
	var free_city: bool = free_candidates.has(hex) and not \
		(used_city.has(side) and (used_city[side] as Dictionary).has(hex))
	var edge_source: bool = edge_sources.has(hex)
	var supply_train := false
	if regular_pending > 0 and (free_city or edge_source):
		# 2.1/3.1：普通到货 SP 先走免费铁路城市，再走图边补给源。
		if not free_city:
			free_city = false
	else:
		free_city = false
		if train_pending > 0 and detrainable.has(hex):
			supply_train = true
		else:
			return Result.failure("smolensk:free-rail-city-used", "每个可卸货城市格每回合只能用免费铁路放 1 SP")
	# 通规 13.3c 的免费铁路与图边余量走系列规划器；3.6 补给列车是专规落点，留在作品层。
	var picked: Array = [hex] if free_city else []
	var edge_rows: Array = [{"hex": hex, "sp": 1}] if (not free_city and not supply_train) else []
	var planned: Dictionary
	if supply_train:
		planned = Result.success({"placements": [{"hex": hex, "sp": 1, "reason": "supplyTrain"}], "railCapUsed": 0})
	else:
		planned = RailActions.plan_free_rail_arrivals(1, picked, edge_rows, free_candidates, edge_sources, detrainable)
	if not planned.ok:
		return planned
	var reason := str(((planned.value.placements as Array)[0] as Dictionary).get("reason", ""))
	free_city = reason == "freeRail"
	supply_train = reason == "supplyTrain"
	var dump_id: String = "%s:hex:%s" % [side, hex]
	var existing: Dictionary = state.dumps.get(dump_id, {})
	var group := ""
	if side == "axis" and _panzer_rules_active():
		if not state.has("supplyGroupPending"):
			state["supplyGroupPending"] = {"guderian": 0, "hoth": 0}
		var quotas: Dictionary = state.supplyGroupPending
		for choice: String in ["guderian", "hoth"]:
			if int(quotas.get(choice, 0)) > 0 and (existing.is_empty() or str(existing.get("panzerGroup", "")) == choice):
				group = choice
				break
		if group == "":
			return Result.failure("smolensk:panzer-supply-group", "该格已有其他装甲集群的补给堆，或本批新 SP 的集群配额已分配完")
	if existing.is_empty():
		state.dumps[dump_id] = {"side": side, "location": "hex", "hex": hex, "tokens": 0}
		if group != "":
			state.dumps[dump_id]["panzerGroup"] = group
	elif str(existing.get("panzerGroup", "")) != "" and group != "" and str(existing.get("panzerGroup", "")) != group:
		return Result.failure("smolensk:panzer-supply-group", "该格补给堆已属另一装甲集群")
	state.dumps[dump_id].tokens = int(state.dumps[dump_id].tokens) + 4
	if free_city:
		var used: Dictionary = state.get("freeRailSpCities", {})
		if not used.has(side):
			used[side] = {}
		used[side][hex] = true
		state["freeRailSpCities"] = used
	if supply_train:
		state.supplyTrainPending[side] = maxi(0, int(state.supplyTrainPending.get(side, 0)) - 1)
	if group != "":
		state.supplyGroupPending[group] = int(state.supplyGroupPending.get(group, 0)) - 1
	state.replSupplyPending[side] = int(state.replSupplyPending[side]) - 1
	_log("可变增援 SP 落到 %s（%s）" % [hex, "补给列车" if supply_train else "免费铁路" if free_city else "图边补给源"])
	return Result.success({"hex": hex, "remaining": int(state.replSupplyPending[side]), "reason": reason})


func _deactivate_event_aircraft(side: String, model: String) -> void:
	var target := _model_key(model)
	if target.is_empty():
		return
	for unit: Dictionary in state.units.values():
		if unit.get("side") != side or unit.get("kind") != "aircraft":
			continue
		var key := _model_key(str(unit.get("name", unit.get("definitionId", ""))))
		if key == target or key.ends_with(target):
			unit["active"] = false


func _model_key(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


## ── 专规 1.6c：特殊补员；通规 13.5：重建 ──

func special_replacement_due(side := "") -> bool:
	return SpecialRepl.due(self, side if side != "" else actor())


func special_replacement_status(side := "") -> Dictionary:
	var who := side if side != "" else actor()
	return {"due": SpecialRepl.due(self, who), "stopped": SpecialRepl.stopped(self, who),
		"stopDate": SpecialRepl.stop_date(self),
		"done": SpecialRepl.done(self, who), "choice": SpecialRepl.pending_choice(self, who),
		"returns": SpecialRepl.pending_returns(self, who),
		"result": state.get("specialReplResult", {}).get(SpecialRepl.key(self, who), {})}


func roll_special_replacement(fixed_die := 0) -> Dictionary:
	return SpecialRepl.roll(self, fixed_die)


func confirm_special_replacement(unit_id: String) -> Dictionary:
	return SpecialRepl.confirm(self, unit_id)


func special_replacement_candidates(kind: String) -> Array:
	if kind == "division":
		return SpecialRepl._candidate_view(self, SpecialRepl.division_candidates(self))
	if kind == "recon":
		return SpecialRepl._candidate_view(self, SpecialRepl.recon_candidates(self))
	if kind == "alarm":
		return SpecialRepl._candidate_view(self, SpecialRepl.alarm_candidates(self))
	return []


func special_return_candidates(side := "") -> Array:
	return SpecialRepl.hand_candidates(self, side if side != "" else actor())


func place_special_return(unit_id: String, hex: String) -> Dictionary:
	return SpecialRepl.place_return(self, actor(), unit_id, hex)


## 通规 12.8e：突围成功的单位按增援返场，落点为己方图边入场格（13.6b），
## 回合未到（returnTurn）不返场，返场清除 DG 等标记、保留军力损失（steps）。
func breakout_return_pending(side := "") -> Array:
	var want := side if side != "" else actor()
	var out: Array = []
	for entry: Variant in state.get("breakoutDue", []):
		if entry is Dictionary and str((entry as Dictionary).get("side", "")) == want:
			out.append(entry)
	return out


func breakout_return_candidates(side := "") -> Array:
	var who := side if side != "" else actor()
	if state.phase != Phase.REINFORCEMENT or is_setup_open() or state.outcome != "" \
			or not state.pending.is_empty() or who != actor():
		return []
	if breakout_return_pending(who).is_empty():
		return []
	return Arrivals.edge_source_candidates(self, who, str(board.date))


func place_breakout_return(unit_id: String, hex: String) -> Dictionary:
	if state.phase != Phase.REINFORCEMENT or is_setup_open():
		return Result.failure("smolensk:breakout-return-phase", "突击返场只能在增援阶段落位（12.8e）")
	if state.outcome != "" or not state.pending.is_empty():
		return Result.failure("smolensk:breakout-return-phase", "先完成当前结算")
	var side: String = actor()
	if is_setup_open():
		return Result.failure("smolensk:breakout-return-phase", "初设未完成")
	var pool: Array = state.get("breakoutDue", [])
	var at := -1
	for index in pool.size():
		if str((pool[index] as Dictionary).get("id", "")) == unit_id \
				and str((pool[index] as Dictionary).get("side", "")) == side:
			at = index
			break
	if at < 0:
		return Result.failure("smolensk:breakout-return-unit", "待返场清单中没有该单位（12.8e）")
	if int((pool[at] as Dictionary).get("returnTurn", 0)) > int(state.get("turn", 1)):
		return Result.failure("smolensk:breakout-return-turn", "尚未到返场回合（12.8e）")
	var allowed := Arrivals.edge_source_candidates(self, side, str(board.date))
	if not allowed.has(hex) or Arrivals.is_blocked(self, side, hex):
		return Result.failure("smolensk:breakout-return-hex", "返场落点须为己方图边入场格且未被阻挡（12.8e / 13.6b）")
	var unit: Dictionary = (pool[at] as Dictionary).duplicate(true)
	pool.remove_at(at)
	state["breakoutDue"] = pool
	unit["hex"] = hex
	unit["side"] = side
	unit["disorganized"] = false
	unit["reserve"] = false
	unit["released"] = false
	unit["moveMode"] = false
	unit["mode"] = "combat"
	unit.erase("returnTurn")
	state.units[unit_id] = unit
	if state.has("stopped") and state["stopped"] is Dictionary:
		(state["stopped"] as Dictionary).erase(unit_id)
	_log("12.8e 突围返场：%s 落到 %s" % [str(unit.get("name", unit_id)), hex])
	return Result.success({"unitId": unit_id, "hex": hex, "remaining": pool.size()})


func rebuild_candidates(side := "") -> Array:
	return Rebuild.candidates(self, side if side != "" else actor())


func rebuild_hexes(key: String, side := "") -> Array:
	return Rebuild.hexes(self, side if side != "" else actor(), key)


func rebuild_table_rows(side := "") -> Array:
	return Rebuild.rows(self, side if side != "" else actor())


func rebuild_plan(key: String, hex: String, steps_to_restore := 0, rebuild_type := "", mode := "combat") -> Dictionary:
	return Rebuild.plan(self, actor(), key, hex, steps_to_restore, rebuild_type, mode)


## 13.5 重建报价（只读、不落位不扣费）：选对象/表行/模式后给费用与不足原因。
func rebuild_quote(key: String, steps_to_restore := 0, rebuild_type := "", mode := "combat") -> Dictionary:
	return Rebuild.plan(self, actor(), key, "", steps_to_restore, rebuild_type, mode, true)


func rebuild_unit(key: String, hex: String, steps_to_restore := 0, rebuild_type := "", mode := "combat") -> Dictionary:
	return Rebuild.commit(self, actor(), key, hex, steps_to_restore, rebuild_type, mode)


## ── 运输点数 / 延补队 / 铁路（通规 12.7、13.2、13.3）──

func _unit_definition(unit: Dictionary) -> Dictionary:
	return catalog.groundUnits.get(unit.get("definitionId", ""), {})


func _action_opponent_of(side: String) -> String:
	return Phase.other_side(side)


## §14.10d：斯摩棱斯克/OCS 通用空投表对苏军空投 −1；具体阵营规则由作品层注入。
func _action_airdrop_side_drm(side: String) -> int:
	return -1 if side == "soviet" else 0


func _action_context(extra: Dictionary = {}) -> Dictionary:
	var supply_cache := {}
	var ctx := {
		"state": state,
		"actor": actor(),
		"setupOpen": is_setup_open(),
		"date": str(board.date),
		"turn": int(state.get("turn", 1)),
		"errorNamespace": "smolensk",
		"compiled": compiled,
		"canAct": Callable(self, "_can_move"),
		"allowPayment": Callable(self, "_panzer_dump_allowed"),
		"needsFuel": func(unit: Dictionary, side: String) -> bool: return Fuel.needs_fuel(unit, side),
		"moveBudget": Callable(self, "move_budget"),
		"movementSurcharge": Callable(self, "_trainbusting_surcharge"),
		"unitStats": Callable(self, "unit_stats"),
		"modeState": Callable(self, "mode_state"),
		"paymentSources": Callable(self, "payment_sources"),
		"combatArRefusal": func(details: Dictionary) -> Variant: return SovietRules.nkvd_ar_refusal(details),
		"combatOptionOverride": func(defenders: Array, chosen_id: String, original_points: int) -> Variant:
			return SovietRules.nkvd_option_override(defenders, chosen_id, original_points),
		"fortLevel": Callable(self, "fort_level"),
		"fortAt": Callable(self, "fort_at"),
		"barrageTable": Callable(self, "barrage_table"),
		"barrageStackRefusal": func(details: Dictionary) -> Variant: return SovietRules.barrage_stack_refusal(details),
		"canUseSource": func(side: String, unit_hex: String, source_hex: String) -> bool:
			if not supply_cache.has(side):
				supply_cache[side] = board.supply_network(state, side)
			return supply_cache[side].can_use_dump(unit_hex, source_hex),
		"networkFor": func(side: String) -> Variant:
			if not supply_cache.has(side):
				supply_cache[side] = board.supply_network(state, side)
			return supply_cache[side],
		"definitions": catalog.groundUnits,
		"aircraftDefinitions": catalog.aircraft,
		"flakContext": Callable(self, "_air_flak_context"),
		"opponentOf": Callable(self, "_action_opponent_of"),
		"airdropSideDrm": Callable(self, "_action_airdrop_side_drm"),
		"consolidationVeto": Callable(self, "_consolidation_veto"),
		"breakdownPool": Callable(self, "_breakdown_pool_count"),
		"breakdownTemplate": Callable(self, "_breakdown_template"),
		"breakoutFacts": Callable(self, "_action_breakout_facts"),
		"breakdownVeto": func(unit_id: String, _timing: String) -> Variant:
			var unit: Dictionary = state.units.get(unit_id, {})
			return SovietRules.mobilization_refusal({"locked": bool(unit.get("locked", false)),
				"operation": "breakdown"}),
		"phaseStartOrigins": state.get("phaseStartOrigins", {}),
		"mobileOverrun": true,
		"overrunRefusal": func(unit: Dictionary, target: String) -> bool:
			return StackMovement.overrun_refused(self, unit, target),
		"offMapBox": Callable(self, "_aircraft_offmap_box_escape"),
		"facilityTargetError": Callable(self, "_facility_target_error"),
		"board": {
			"area": board.area,
			"cells": board.cells,
			"neighbors": board.neighbors,
			"features": board.features,
			"edgeOf": Callable(board, "edge_of"),
			"distance": Callable(board, "distance"),
			"cost": Callable(board, "cost"),
			"isSource": Callable(board, "is_source"),
		},
		"railGauge": Callable(self, "_action_rail_gauge"),
		"normalizeHex": Callable(self, "_action_normalize_hex"),
		"makeTransportPoint": Callable(self, "_action_make_transport_point"),
		"makeExtender": Callable(self, "_action_make_extender"),
		"resizeTransportPoint": Callable(self, "_action_resize_transport_point"),
		"nextUnitId": Callable(self, "_action_next_id"),
	}
	ctx.merge(extra, true)
	return ctx


## §12.8e 突围事实：补给求 trace，断补首回合、到补给友军的可走路径与 15 格直线距离。
func _action_breakout_facts(unit_id: String, unit: Dictionary) -> Dictionary:
	var row: Dictionary = unit if not unit.is_empty() else state.units.get(unit_id, {})
	var side := str(row.get("side", ""))
	var hex := str(row.get("hex", ""))
	var is_transport: bool = ActionSupport.is_transport_point({"definitions": catalog.groundUnits}, row)
	var is_combat := bool(row.get("combat", false))
	var mobility := str(row.get("mobility", "leg"))
	var network: RefCounted = board.supply_network(state, side)
	var has_trace: bool = hex != "" and network.has_trace(hex)
	var previous_special := false
	var decisions: Variant = state.get("supplyDecisions", {})
	if decisions is Dictionary and str((decisions as Dictionary).get(hex, "")) == "fed":
		previous_special = true
	if (state.get("forageUnits", {}) as Dictionary).has(unit_id) \
			or (state.get("supplyFedUnits", {}) as Dictionary).has(unit_id):
		previous_special = true
	var first_turn := not has_trace and not bool(row.get("outOfSupply", false)) and not previous_special
	var supplied_targets: Array = []
	var within15 := false
	if not has_trace and is_combat and hex != "":
		for raw_other: Variant in state.units.values():
			if not (raw_other is Dictionary):
				continue
			var other: Dictionary = raw_other
			if str(other.get("side", "")) != side or not bool(other.get("combat", false)):
				continue
			var other_hex := str(other.get("hex", ""))
			if other_hex == "" or not network.has_trace(other_hex):
				continue
			supplied_targets.append(other_hex)
			if board.distance(hex, other_hex) <= 15:
				within15 = true
	var has_path := false
	var path_has_ezoc := false
	if not supplied_targets.is_empty() and float(row.get("allowance", 0)) >= 1.0:
		var blocked := {}
		var friendly_combat := {}
		for raw_other: Variant in state.units.values():
			if not (raw_other is Dictionary):
				continue
			var other: Dictionary = raw_other
			if not bool(other.get("combat", false)):
				continue
			var other_hex := str(other.get("hex", ""))
			if other_hex == "":
				continue
			if str(other.get("side", "")) == side:
				friendly_combat[other_hex] = true
			else:
				blocked[other_hex] = true
		has_path = _breakout_path_reaches(hex, mobility, blocked, supplied_targets, {})
		if has_path and mobility == "wheel":
			var forbidden := {}
			for zoc_hex: Variant in Zoc.unnegated(Zoc.enemy_zoc(state.units, side, board.neighbors), friendly_combat):
				forbidden[str(zoc_hex)] = true
			path_has_ezoc = not forbidden.is_empty() \
				and not _breakout_path_reaches(hex, mobility, blocked, supplied_targets, forbidden)
	return {
		"hasTraceSupply": has_trace,
		"isFirstTurnOutOfSupply": first_turn,
		"isCombatUnit": is_combat,
		"isTransportPoint": is_transport,
		"baseMA": float(row.get("allowance", 0)),
		"hasPathToSuppliedUnit": has_path,
		"within15HexesOfSuppliedUnit": within15,
		"moveClass": mobility,
		"pathHasUnnegatedEZOC": path_has_ezoc,
	}


func _breakout_path_reaches(start: String, mobility: String, blocked: Dictionary, targets: Array, forbidden: Dictionary) -> bool:
	var target_set := {}
	for target: Variant in targets:
		target_set[str(target)] = true
	var seen := {start: true}
	var queue: Array = [start]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		for raw_next: Variant in board.neighbors.get(cur, []):
			var nxt := str(raw_next)
			if seen.has(nxt) or blocked.has(nxt) or forbidden.has(nxt):
				continue
			if not board.area.has(nxt):
				continue
			var step_cost: Variant = board.cost(cur, nxt, mobility)
			if not (step_cost is int or step_cost is float):
				continue
			seen[nxt] = true
			if target_set.has(nxt):
				return true
			queue.append(nxt)
	return false


func _aircraft_offmap_box_escape(aircraft_id: String, from_hex: String) -> Variant:
	var plane_raw: Variant = state.units.get(aircraft_id, {})
	if not (plane_raw is Dictionary) or from_hex == "" or not board.cells.has(from_hex):
		return null
	var plane: Dictionary = plane_raw
	var definition: Dictionary = catalog.aircraft.get(str(plane.get("definitionId", "")), {})
	var printed := int(definition.get("rangeHexes", 0))
	if printed <= 0:
		return null
	var policy := MapRules.air_box_policy(rule_data().map, str(plane.get("side", "")))
	var bounds: Dictionary = catalog.documents.mapConfig.bounds
	var col := int(bounds.colStart if str(policy.get("edge", "")) == "west" else bounds.colEnd)
	var row := int((board.cells[from_hex] as Dictionary).get("row", 0))
	var boundary := "%02d.%02d" % [col, row]
	var distance: int = int(policy.get("rangeCost", 0)) + int(board.distance(boundary, from_hex))
	if distance <= printed * 2:
		return "air"
	return null


func _facility_target_error(kind: String, target: String, side: String) -> Variant:
	if kind != "port":
		return null
	var cell_raw: Variant = board.cells.get(target, {})
	if not (cell_raw is Dictionary):
		return "目标格没有敌方港口"
	var cell: Dictionary = cell_raw
	if not bool(cell.get("port", false)):
		return "目标格没有敌方港口"
	var owner := str(cell.get("portOwner", cell.get("side", "")))
	if owner == "" or owner == side:
		return "目标格须为敌方港口"
	return null


func _action_rail_gauge(side: String) -> String:
	return str(MapRules.rail_policy(rule_data().map, side, str(board.date)).usableGauge)


func _action_normalize_hex(raw: String) -> String:
	return MapData.normalize_hex(raw)


func _action_make_transport_point(side: String, kind: String, points: int, hex: String,
		id: String) -> Dictionary:
	var prefix := "ax" if side == "axis" else "su"
	var definition: Dictionary = catalog.groundUnits.get(
		"%s-transport-%s-%d" % [prefix, kind, points], {})
	if definition.is_empty():
		return {}
	var face: Dictionary = definition.get("factors", {}).get("combat", {})
	return {"id": id, "definitionId": str(definition.id), "name": "%d TP" % points,
		"kind": "transport", "side": side, "hex": hex, "transportPoints": points, "cargo": 0,
		"allowance": float(face.get("ma", 45.0 if kind == "truck" else 10.0)),
		"mobility": definition.get("mobilityByFace", {}).get("combat",
			"wheel" if kind == "truck" else "leg"),
		"transportKind": kind, "combat": false, "fueled": true, "mode": "combat"}


func _action_make_extender(side: String, kind: String, hex: String, id: String,
		split_points: Array) -> Dictionary:
	var prefix := "ax" if side == "axis" else "su"
	var definition: Dictionary = catalog.groundUnits.get("%s-extender-%s" % [prefix, kind], {})
	if definition.is_empty():
		return {}
	var face: Dictionary = definition.get("factors", {}).get("combat", {})
	return {"id": id, "definitionId": str(definition.id),
		"name": definition.get("vassalName", "Extender"),
		"side": side, "hex": hex, "kind": "transport", "combat": false, "attackCapable": false,
		"mode": "combat", "moveMode": false, "fueled": true,
		"formation": definition.get("formation", ""),
		"ability": definition.get("specialized", []),
		"abilities": definition.get("specialAbilities", []),
		"printedRe": 0.0, "printedSteps": 1, "steps": 1, "stepsLost": 0,
		"allowance": float(face.get("ma", 20.0 if kind == "truck" else 10.0)),
		"mobility": definition.get("mobilityByFace", {}).get("combat",
			"wheel" if kind == "truck" else "leg"),
		"transportPoints": 0, "cargo": 0, "transportKind": kind,
		"splitPoints": split_points.duplicate()}


func _action_resize_transport_point(unit: Dictionary, points: int) -> Dictionary:
	var updated := unit.duplicate(true)
	updated["transportPoints"] = points
	var side := str(updated.get("side", ""))
	var prefix := "ax" if side == "axis" else "su"
	var kind := ActionSupport.transport_kind_of(updated)
	var definition: Dictionary = catalog.groundUnits.get(
		"%s-transport-%s-%d" % [prefix, kind, points], {})
	if not definition.is_empty():
		updated["definitionId"] = str(definition.id)
		updated["allowance"] = float(definition.factors.combat.ma)
	return updated


func _action_next_id(prefix: String, reserved: Dictionary = {}) -> String:
	var index := _next_land_index()
	var id := "%s-%d" % [prefix, index]
	while reserved.has(id) or state.units.has(id):
		index += 1
		id = "%s-%d" % [prefix, index]
	return id


func _apply_action_patch(patch: Dictionary) -> void:
	var state_sets: Variant = patch.get("stateSets", {})
	if state_sets is Dictionary:
		for key: Variant in state_sets:
			state[str(key)] = (state_sets as Dictionary)[key]
		if (state_sets as Dictionary).has("convertedRailEdges"):
			state["railHeads"] = RailActions.derive_rail_heads(_action_context(), "axis")
	var upserts: Variant = patch.get("unitUpserts", {})
	var before_units: Dictionary = {}
	if upserts is Dictionary and not (upserts as Dictionary).is_empty():
		before_units = state.units.duplicate(true)
	if upserts is Dictionary:
		for id: Variant in upserts:
			var row: Dictionary = (upserts as Dictionary)[id]
			if state.units.has(str(id)) and state.units[str(id)] is Dictionary:
				var existing: Dictionary = state.units[str(id)]
				existing.clear()
				existing.merge(row, true)
			else:
				state.units[str(id)] = row
	var removes: Variant = patch.get("unitRemoves", [])
	if removes is Array:
		for id: Variant in removes:
			state.units.erase(str(id))
	if before_units.is_empty() and removes is Array and not (removes as Array).is_empty():
		before_units = {}
	if not before_units.is_empty():
		_sync_dg_tops(before_units)
	var dump_upserts: Variant = patch.get("dumpUpserts", {})
	if dump_upserts is Dictionary:
		for id: Variant in dump_upserts:
			var dump_row: Dictionary = (dump_upserts as Dictionary)[id]
			if state.dumps.has(str(id)) and state.dumps[str(id)] is Dictionary:
				var existing_dump: Dictionary = state.dumps[str(id)]
				existing_dump.clear()
				existing_dump.merge(dump_row, true)
			else:
				state.dumps[str(id)] = dump_row
	var dump_removes: Variant = patch.get("dumpRemoves", [])
	if dump_removes is Array:
		for id: Variant in dump_removes:
			state.dumps.erase(str(id))
	var logs: Variant = patch.get("logs", [])
	if logs is Array:
		for line: Variant in logs:
			_log(str(line))


func _run_action(planned: Dictionary) -> Dictionary:
	if planned.get("ok", false):
		var value: Variant = planned.get("value", {})
		if value is Dictionary:
			var patch: Variant = (value as Dictionary).get("patch", null)
			if patch is Dictionary:
				_apply_action_patch(patch)
	return planned


func _run_action_bool(planned: Dictionary) -> Dictionary:
	if not planned.get("ok", false):
		return planned
	var value: Variant = planned.get("value", {})
	if value is Dictionary:
		var patch: Variant = (value as Dictionary).get("patch", null)
		if patch is Dictionary:
			_apply_action_patch(patch)
	return Result.success(true)


func is_transport_point(unit: Dictionary) -> bool:
	return ActionSupport.is_transport_point(_action_context(), unit)


func is_organic_truck(unit: Dictionary) -> bool:
	return ActionSupport.is_organic_truck(_action_context(), unit)


func is_cargo_carrier(unit: Dictionary) -> bool:
	return ActionSupport.is_cargo_carrier(_action_context(), unit)


func transport_kind_of(unit: Dictionary) -> String:
	return ActionSupport.transport_kind_of(unit)


func is_extender(unit: Dictionary) -> bool:
	return ActionSupport.is_extender(_action_context(), unit)


func _movement_window_for(side: String) -> bool:
	return not is_setup_open() and state.outcome == "" and state.phase == Phase.MOVEMENT \
		and state.phasing == side and state.pending.is_empty()


func _remaining_mp(unit: Dictionary) -> float:
	return ActionSupport.remaining_mp(state, unit)


func _dumps_at(hex: String, side: String) -> Array:
	return ActionSupport.dumps_at(state, hex, side)


func transport_capacity(unit: Dictionary) -> int:
	return ActionSupport.transport_capacity(unit)


## 13.2f：同格补给站装载；印值 MA 的 10% 取整。
func transport_load(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_load(_action_context(), unit_id))


## 13.2f：卸载到含友军战斗单位/空军基地/已有补给站的格。
func transport_unload(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_unload(_action_context(), unit_id))


## 13.2c：同格同型同印值运输点数合并（0 MP）。
func transport_merge(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_merge(_action_context(), unit_id))


## 13.2c：拆出 1 点（0 MP），总点数与货载守恒。
func transport_split(unit_id: String) -> Dictionary:
	return _run_action(TransportActions.plan_split(_action_context(), unit_id))


func _next_land_index() -> int:
	var index: int = int(state.units.size()) + 1
	while state.units.has("land-%d" % index) or state.units.has("transport-%d" % index) \
			or state.units.has("extender-%d" % index):
		index += 1
	return index


## 12.7d：同格同类正好 5 点、空载且各有足够 MP 的运输点数组成 1 枚延补队。
func extender_group(seed_id: String) -> Dictionary:
	return ExtenderActions.plan_group(_action_context(), seed_id)


func convert_extenders(unit_ids: Array) -> Dictionary:
	return _run_action(ExtenderActions.plan_convert(_action_context(), unit_ids))


## 12.7f：延补队翻回 5 点运输点数（本阶段已花半额 MA 的延补队付半额翻面）。
func split_extender(unit_id: String) -> Dictionary:
	return _run_action(ExtenderActions.plan_split(_action_context(), unit_id))


## 9.14d：延补队崩溃翻回运输点数；有合法落点则移去，无则原地翻面按 9.14c 掷夺取表。
func collapse_extender(unit_id: String, target := "") -> Dictionary:
	return _run_action(ExtenderActions.plan_collapse(_action_context(), unit_id, target))


## 13.3e：可用铁路线；边须为本方可用轨距。
func rail_edge_usable(a: String, b: String, side: String) -> bool:
	return RailActions.edge_usable(_action_context(), a, b, side)


func _detrainable(hex: String) -> bool:
	return ActionSupport.detrainable(_action_context(), hex)


func rail_route(unit_id: String, dest: String) -> Dictionary:
	return RailActions.plan_route(_action_context(), unit_id, dest)


func rail_route_cost(unit: Dictionary, path: Array) -> Dictionary:
	return RailActions.route_cost(_action_context(), unit, path)


func rail_targets(unit_id: String) -> Array:
	return RailActions.targets(_action_context(), unit_id)


func rail_transport(unit_id: String, dest: String) -> Dictionary:
	var done := _run_action(RailActions.plan_transport(_action_context(), unit_id, dest))
	if done.ok:
		if state.phase == Phase.MOVEMENT and actor() == "axis":
			state["axisUnitMoved"] = true
		var unit: Dictionary = state.units.get(unit_id, {})
		if not unit.is_empty():
			var path: Array = done.value.get("path", [])
			var entered: Array = path.slice(1) if path.size() > 1 else [dest]
			for hex: Variant in entered:
				destroy_construction_on_entry(unit, str(hex))
		clear_caches()
	return done


func _base_at_state(hex: String) -> Dictionary:
	return AirbaseActions.base_at(state, hex)


## 16.0b/c：印刷环形工事（永久不可降）与运行期动态工事合并后的格级事实。
func fort_at(hex: String) -> Dictionary:
	var printed: Variant = board.forts.get(hex, {})
	var row: Dictionary = (printed as Dictionary).duplicate(true) if printed is Dictionary else {}
	var level := int(row.get("level", 0))
	var owner := ""
	var hedgehogs: Variant = state.get("hedgehogs", {})
	if hedgehogs is Dictionary:
		var dynamic: Variant = (hedgehogs as Dictionary).get(hex, {})
		if dynamic is Dictionary:
			level = maxi(level, int((dynamic as Dictionary).get("level", 0)))
			owner = str((dynamic as Dictionary).get("side", ""))
	row["level"] = level
	row["permanent"] = bool(row.get("permanent", false)) or bool(row.get("cannotReduce", false))
	if owner != "":
		row["side"] = owner
	return row


func fort_level(hex: String) -> int:
	return int(fort_at(hex).get("level", 0))


## 16.0b–16.0c：环形工事修建/降低；目标格 1RE 战斗模式单位或 2 格内工程单位，修建扣 2SP（8T）。
func hedgehog_options(hex: String, side: String) -> Array:
	return HedgehogActions.options(_action_context(), hex, side)


func hedgehog_work(hex: String, operation: String) -> Dictionary:
	return _run_action(HedgehogActions.plan_work(_action_context(), hex, operation))


## 15.2–15.4：空军基地修建/降低；工兵须在 2 格内且未移动，修建扣 4T（跑道上升级 3T）。
func airbase_options(hex: String, side: String) -> Array:
	return AirbaseActions.options(_action_context(), hex, side)


func airbase_work(hex: String, operation: String) -> Dictionary:
	return _run_action(AirbaseActions.plan_work(_action_context(), hex, operation))


## 专规 3.5：建造标记（桥/简易机场）。仅轴方移动阶段、任何单位移动前、格内有轴方战斗单位。
func construction_options(hex: String) -> Array:
	var side: String = actor()
	var combat_unit := false
	for raw: Variant in state.units.values():
		var unit: Dictionary = raw
		if unit.side == "axis" and str(unit.get("hex", "")) == hex and unit.get("combat", false):
			combat_unit = true
			break
	var placement_exists := false
	for row: Variant in state.get("constructionPlacements", []):
		if row is Dictionary and str((row as Dictionary).get("hex", "")) == hex:
			placement_exists = true
			break
	var available: bool = int(state.get("constructionMarkers", 0)) > 0 and not placement_exists
	var out: Array = []
	for kind: String in ["bridge", "airstrip"]:
		var facts := {"side": side, "phase": state.phase, "beforeMovement": not bool(state.get("axisUnitMoved", false)),
			"available": available, "axisCombatUnit": combat_unit, "kind": kind,
			"airFacilityPresent": not _base_at_state(hex).is_empty()}
		if AxisRules.construction_plan(facts).ok:
			out.append(kind)
	return out


func place_construction_marker(hex: String, kind: String) -> Dictionary:
	if not construction_options(hex).has(kind):
		var facts := {"side": actor(), "phase": state.phase, "beforeMovement": not bool(state.get("axisUnitMoved", false)),
			"available": int(state.get("constructionMarkers", 0)) > 0, "kind": kind,
			"axisCombatUnit": true, "airFacilityPresent": false}
		var denial := AxisRules.construction_plan(facts)
		return Result.failure(str(denial.errorCode) if not denial.ok else "smolensk:construction-unavailable",
			str(denial.errorMessage) if not denial.ok else "该格当前不能放置建造标记")
	var placements: Array = state.get("constructionPlacements", [])
	var index := placements.size() + 1
	var row := {"id": "construction-%d" % index, "hex": hex, "kind": kind, "side": "axis"}
	placements.append(row)
	state["constructionPlacements"] = placements
	state["constructionMarkers"] = int(state.get("constructionMarkers", 0)) - 1
	_apply_construction_effects()
	_log("建造标记：%s %s" % ["桥梁" if kind == "bridge" else "简易机场", hex])
	return Result.success(row)


func _apply_construction_effects() -> void:
	if board == null:
		return
	board.construction_bridges = {}
	var bases: Array = state.get("airBases", [])
	bases = bases.filter(func(raw: Variant) -> bool:
		return not (raw is Dictionary and bool((raw as Dictionary).get("construction", false))))
	for raw: Variant in state.get("constructionPlacements", []):
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "bridge":
			board.construction_bridges[str((raw as Dictionary).get("hex", ""))] = true
		elif raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "airstrip":
			bases.append({"hex": str((raw as Dictionary).get("hex", "")), "level": 1,
				"side": "axis", "construction": true, "airstrip": true})
	state["airBases"] = bases


## 专规 3.5：苏方战斗单位进入桥/简易机场格即摧毁，标记不可再用亦不可重建。
func destroy_construction_on_entry(unit: Dictionary, hex: String) -> void:
	if not AxisRules.construction_destroyed(str(unit.get("side", "")), bool(unit.get("combat", false))):
		return
	var placements: Array = state.get("constructionPlacements", [])
	var kept: Array = []
	var destroyed: Array = []
	for raw: Variant in placements:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			destroyed.append(raw)
		else:
			kept.append(raw)
	if destroyed.is_empty():
		return
	state["constructionPlacements"] = kept
	_apply_construction_effects()
	for raw: Variant in destroyed:
		for base: Variant in state.get("airBases", []):
			if base is Dictionary and str((base as Dictionary).get("hex", "")) == hex \
					and bool((base as Dictionary).get("construction", false)):
				state.airBases.erase(base)
				break
		_log("苏军进入 %s：建造标记被摧毁" % hex)


## 12.11a：本阶段可尝试销毁的己方补给站；hex 非空时只取该格。
func dump_blow_options(hex := "") -> Array:
	var rows: Array = DumpBlowActions.options(_action_context())
	if hex != "":
		rows = rows.filter(func(row: Dictionary) -> bool: return str(row.get("hex", "")) == hex)
	return rows


## 12.11a：销毁补给站；requested_tokens < 0 表示全部 SP，fixed_die = 0 时自动掷 1d6。
func dump_blow(dump_id: String, requested_tokens := -1, fixed_die := 0) -> Dictionary:
	return _run_action(DumpBlowActions.plan_blow(_action_context(), dump_id, requested_tokens, fixed_die))


## 13.3g：铁路修理单位移动进入铁路格时自动换轨（每阶段 min(4, MA) 格）。
func rail_repair_auto_convert(unit: Dictionary, hex: String) -> Dictionary:
	return _run_action(RailActions.plan_repair_auto_convert(_action_context(), unit, hex))


## 13.9 / 14.1b：整编合并选项（四型：多军力合并 / 编队互换 / 独立并入编队 / 减损飞机合并）。
func consolidation_options(unit_id: String) -> Dictionary:
	return ConsolidationActions.options(_action_context(), unit_id)


func consolidation_candidates() -> Array:
	return ConsolidationActions.legal_options(_action_context())


func frontal_reserve_batch() -> Dictionary:
	if is_setup_open() or actor() != "soviet" or state.phase != Phase.REINFORCEMENT:
		return {}
	var batch := SovietRules.frontal_reserve(rule_data().get("soviet", {}), str(board.date))
	if batch.is_empty() or (state.get("frontalReserveDone", []) as Array).has(str(board.date)):
		return {}
	return batch


func frontal_reserve_candidates() -> Array:
	if frontal_reserve_batch().is_empty():
		return []
	var out: Array = Arrivals.direct_draw_hq_hexes(self, "soviet")
	for hex: String in Arrivals.edge_source_candidates(self, "soviet", str(board.date)):
		if not out.has(hex):
			out.append(hex)
	return out


## 专规 2.3c：一次性领取 2 SP、指定编制转化与两次免费重建（IL.2 + HQ/炮兵二选一）。
func claim_frontal_reserve(hex: String, rebuild_choice := "", rebuild_hex := "") -> Dictionary:
	var batch := frontal_reserve_batch()
	if batch.is_empty():
		return Result.failure("smolensk:frontal-reserve", "当前不在苏方增援阶段的方面军预备队批次")
	if not frontal_reserve_candidates().has(hex):
		return Result.failure("smolensk:frontal-reserve-hex", "转化单位只能放在可直接拖取补给的 HQ 或地图边缘补给源格")
	var converted_def := _definition_for_label(str(batch.get("convertTo", "")), "ground")
	if converted_def.is_empty():
		return Result.failure("smolensk:frontal-reserve-def", "找不到转化目标单位的定义：%s" % str(batch.get("convertTo", "")))
	var old_def := _definition_for_label(str(batch.get("convertFrom", "")), "ground")
	if old_def.is_empty():
		return Result.failure("smolensk:frontal-reserve-old", "找不到待转化编制的定义：%s" % str(batch.get("convertFrom", "")))
	var old_id := ""
	for id: String in state.units.keys():
		var unit: Dictionary = state.units[id]
		if str(unit.get("definitionId", "")) == str(old_def.id):
			old_id = id
			break
	if old_id == "":
		return Result.failure("smolensk:frontal-reserve-old", "盘面找不到待转化的编制：%s" % str(batch.get("convertFrom", "")))
	var il2_index := _find_frontal_dead_index("il2", batch)
	var air_target := ""
	if il2_index >= 0:
		var airbases := frontal_reserve_airbases()
		if airbases.is_empty():
			return Result.failure("smolensk:frontal-reserve-airbase", "没有处于补给的友方空军基地可重建 IL.2")
		if rebuild_hex == "":
			if airbases.size() > 1:
				return Result.failure("smolensk:frontal-reserve-airbase", "请指定 IL.2 重建的空军基地")
			air_target = str(airbases[0])
		else:
			if not airbases.has(rebuild_hex):
				return Result.failure("smolensk:frontal-reserve-airbase", "IL.2 只能重建在处于补给的友方空军基地")
			air_target = rebuild_hex
	var hq_index := _find_frontal_dead_index("hq", batch)
	var artillery_index := _find_frontal_dead_index("artillery", batch)
	var second_choice := ""
	if rebuild_choice == "":
		if hq_index >= 0 and artillery_index >= 0:
			return Result.failure("smolensk:frontal-reserve-choice", "请选择免费重建 HQ 或炮兵")
		if hq_index >= 0:
			second_choice = "hq"
		elif artillery_index >= 0:
			second_choice = "artillery"
	elif rebuild_choice in ["hq", "artillery"]:
		if rebuild_choice == "hq" and hq_index < 0:
			return Result.failure("smolensk:frontal-reserve-choice", "死亡堆没有可重建的 HQ")
		if rebuild_choice == "artillery" and artillery_index < 0:
			return Result.failure("smolensk:frontal-reserve-choice", "死亡堆没有可重建的炮兵")
		second_choice = rebuild_choice
	else:
		return Result.failure("smolensk:frontal-reserve-choice", "免费重建类型只能是 HQ 或炮兵")
	var removed: Array = []
	state.units.erase(old_id)
	removed.append(old_id)
	var placed := Arrivals._build_unit(self, "soviet", converted_def, hex, {})
	placed["id"] = "fr-%d" % (int(state.get("frontalReserveSerial", 0)) + 1)
	state["frontalReserveSerial"] = int(state.get("frontalReserveSerial", 0)) + 1
	state.units[placed.id] = placed
	_add_repl_supply("soviet", int(batch.get("sp", 0)))
	var done: Array = state.get("frontalReserveDone", [])
	done.append(str(board.date))
	state["frontalReserveDone"] = done
	var free_details: Array = []
	if il2_index >= 0:
		var il2_def_id := str((state.deadPile[il2_index] as Dictionary).get("definitionId", (state.deadPile[il2_index] as Dictionary).get("unitId", "")))
		var aircraft_def: Dictionary = catalog.aircraft.get(il2_def_id, {})
		var air_id := "fra-%d" % (int(state.get("frontalReserveSerial", 0)) + 1)
		state["frontalReserveSerial"] = int(state.get("frontalReserveSerial", 0)) + 1
		state.units[air_id] = {"id": air_id, "definitionId": il2_def_id,
			"name": str(aircraft_def.get("name", il2_def_id)), "kind": "aircraft", "side": "soviet",
			"hex": air_target, "box": "", "active": true,
			"steps": int(aircraft_def.get("steps", 1)), "printedSteps": int(aircraft_def.get("steps", 1)),
			"mode": "combat"}
		state.deadPile.remove_at(il2_index)
		free_details.append(str(aircraft_def.get("name", il2_def_id)))
	if second_choice != "":
		var second_index := _find_frontal_dead_index(second_choice, batch)
		if second_index >= 0:
			var second_def_id := str((state.deadPile[second_index] as Dictionary).get("definitionId",
				(state.deadPile[second_index] as Dictionary).get("unitId", "")))
			var gdef: Dictionary = catalog.groundUnits.get(second_def_id, {})
			if not gdef.is_empty():
				var rebuilt := Arrivals._build_unit(self, "soviet", gdef, hex, {})
				rebuilt["id"] = "fr-%d" % (int(state.get("frontalReserveSerial", 0)) + 1)
				state["frontalReserveSerial"] = int(state.get("frontalReserveSerial", 0)) + 1
				state.units[rebuilt.id] = rebuilt
				state.deadPile.remove_at(second_index)
				free_details.append(str(gdef.get("vassalName", second_def_id)))
	_log("方面军预备队：+%d SP，%s，免费重建 %s" % [int(batch.get("sp", 0)),
		str(batch.get("convertTo", "")), "、".join(free_details) if not free_details.is_empty() else "无"])
	return Result.success({"batch": batch, "removed": removed, "placed": placed.id,
		"sp": int(batch.get("sp", 0)), "rebuilds": free_details})


## 方面军预备队当前可选项：死亡堆中可免费重建的二选一与处于 trace supply 的友方空军基地。
func frontal_reserve_options() -> Dictionary:
	var batch := frontal_reserve_batch()
	if batch.is_empty():
		return {}
	var choices: Array = []
	if _find_frontal_dead_index("hq", batch) >= 0:
		choices.append("hq")
	if _find_frontal_dead_index("artillery", batch) >= 0:
		choices.append("artillery")
	return {"choices": choices, "airbases": frontal_reserve_airbases(),
		"needsIl2": _find_frontal_dead_index("il2", batch) >= 0}


func frontal_reserve_airbases() -> Array:
	if frontal_reserve_batch().is_empty():
		return []
	var network: RefCounted = board.supply_network(state, "soviet")
	var out: Array = []
	for raw_base: Variant in state.get("airBases", []):
		if not (raw_base is Dictionary):
			continue
		var base: Dictionary = raw_base
		if str(base.get("side", "")) != "soviet" or str(base.get("kind", "hex")) != "hex":
			continue
		var base_hex := str(base.get("hex", ""))
		if base_hex == "" or not board.area.has(base_hex):
			continue
		if AirBasing.check(self, "soviet", base_hex, 1).ok and network.has_trace(base_hex) and not out.has(base_hex):
			out.append(base_hex)
	out.sort()
	return out


func _definition_for_label(label: String, kind := "ground") -> Dictionary:
	var match_num := RegEx.new()
	match_num.compile("\\((\\d+)\\)")
	var hit := match_num.search(label)
	if hit == null:
		return {}
	var number := hit.get_string(1)
	var lower := label.to_lower()
	var type_hint := ""
	if lower.contains("mtr") or lower.contains("mot"):
		type_hint = "mot"
	elif lower.contains("tk") or lower.contains("tank"):
		type_hint = "tk"
	elif lower.contains("inf") or lower.contains("rifle"):
		type_hint = "rifle"
	var pool: Dictionary = catalog.aircraft if kind == "air" else catalog.groundUnits
	for id: String in pool:
		var key := id.to_lower()
		if key.contains("-ru-%s-" % number) and (type_hint == "" or key.contains(type_hint)):
			return pool[id]
	return {}


func _find_frontal_dead_index(choice: String, _batch: Dictionary) -> int:
	var pile: Array = state.get("deadPile", [])
	for index in pile.size():
		var entry: Variant = pile[index]
		if not entry is Dictionary:
			continue
		var e: Dictionary = entry
		var def_id := str(e.get("definitionId", e.get("unitId", "")))
		var air_def: Dictionary = catalog.aircraft.get(def_id, {})
		if choice == "il2":
			if not air_def.is_empty() and str(air_def.get("name", "")).to_upper().contains("IL.2"):
				return index
			if str(e.get("name", "")).to_upper().contains("IL.2"):
				return index
			continue
		var def: Dictionary = catalog.groundUnits.get(def_id, {})
		if def.is_empty():
			continue
		var branch := str(def.get("branch", ""))
		var specialized: Array = def.get("specialized", [])
		if choice == "hq" and (branch == "hq" or "hq" in specialized):
			return index
		if choice == "artillery" and (branch == "artillery" or "artillery" in specialized):
			return index
	return -1


func consolidate(keep_id: String, remove_id := "", dead_index := -1) -> Dictionary:
	return _run_action(ConsolidationActions.plan(_action_context(), keep_id, remove_id, dead_index))


## 专规 3.3d：轴心国多单位编队不得整编（独立师/独立单位与飞机不受限）。
func _breakdown_pool_count(side: String, ar: int) -> int:
	var pools: Dictionary = state.get("breakdownPool", {})
	return int((pools.get(side, {}) as Dictionary).get(str(ar), 0))


func _breakdown_template(parent: Dictionary, ar: int) -> Dictionary:
	var hex := str(parent.get("hex", ""))
	var ma := float(parent.get("allowance", 4.0))
	return {"definitionId": "Breakdown Rgt", "name": "%s 拆分单位" % str(parent.get("name", "")),
		"classKind": "other", "ar": ar, "printedRe": 1.0,
		"allowance": ma, "mobility": str(parent.get("mobility", "leg")),
		"combatFactor": 0, "hex": hex, "dg": bool(parent.get("dg", false)) or bool(parent.get("disorganized", false)),
		"internalStocks": parent.get("internalStocks", null), "mode": str(parent.get("mode", "combat")),
		"reserve": bool(parent.get("reserve", false))}


func _breakdown_window() -> Dictionary:
	var raw: Variant = state.get("breakdownWindow", {})
	return raw if raw is Dictionary else {}


func _open_breakdown_window(timing: String, side := "", eligible: Array = []) -> void:
	state["breakdownWindow"] = {"timing": timing, "side": side, "eligible": eligible.duplicate()}


func _close_breakdown_window() -> void:
	state["breakdownWindow"] = {}


func _snapshot_phase_origins() -> void:
	var snapshot := {}
	for raw_id: Variant in state.get("units", {}).keys():
		var unit: Dictionary = state.units[raw_id]
		var hex := str(unit.get("hex", ""))
		if hex != "":
			snapshot[str(raw_id)] = hex
	state["phaseStartOrigins"] = snapshot


func _sync_breakdown_window() -> void:
	var pending: Dictionary = state.get("pending", {}) if state.get("pending", {}) is Dictionary else {}
	if pending.has("advance"):
		var eligible: Array = []
		for raw_id: Variant in pending.get("advance", []):
			eligible.append(str(raw_id))
		_open_breakdown_window("advanceAfterCombat", actor(), eligible)
		return
	if str(pending.get("kind", "")) == "retreat":
		var unit_id := str(pending.get("unitId", ""))
		var unit: Dictionary = state.units.get(unit_id, {}) if state.units.get(unit_id, {}) is Dictionary else {}
		_open_breakdown_window("retreatAfterCombat", str(unit.get("side", "")), [unit_id])
		return
	var timing := str(_breakdown_window().get("timing", ""))
	if timing in ["startMove", "advanceAfterCombat", "retreatAfterCombat"]:
		_close_breakdown_window()


func breakdown_options() -> Array:
	var out: Array = []
	if is_setup_open():
		return out
	var window := _breakdown_window()
	var timing := str(window.get("timing", ""))
	if timing not in BreakdownActions.CREATE_TIMINGS:
		return out
	if timing == "startMove" and state.phase != Phase.MOVEMENT:
		return out
	var side := str(window.get("side", ""))
	if side == "":
		side = actor()
	var eligible_raw: Variant = window.get("eligible", [])
	var eligible: Array = eligible_raw if eligible_raw is Array else []
	for raw_id: Variant in state.units.keys():
		var id := str(raw_id)
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "ground" \
				or not bool(unit.get("combat", true)) or int(unit.get("steps", 0)) < 2 \
				or bool(unit.get("locked", false)):
			continue
		if timing == "startMove":
			if state.spent.has(id):
				continue
		elif not eligible.is_empty() and not eligible.has(id):
			continue
		var definition: Dictionary = catalog.groundUnits.get(str(unit.get("definitionId", "")), {})
		var classes: Dictionary = definition.get("classes", {})
		var class_kind := str(unit.get("classKind", definition.get("classKind",
			definition.get("combatClass", classes.get("combatClass", "other")))))
		if class_kind != "other":
			continue
		var stats: Dictionary = unit_stats(unit)
		var ar := int(unit.get("ar", definition.get("ar", stats.get("ar", 0))))
		var pool := _breakdown_pool_count(side, ar)
		if pool > 0:
			out.append({"id": id, "ar": ar, "pool": pool, "timing": timing})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


func breakdown_create(unit_id: String, timing := "startMove") -> Dictionary:
	var window := _breakdown_window()
	if window.is_empty() or str(window.get("timing", "")) != timing:
		return Result.failure("smolensk:breakdown-window", "20.0a：当前不在可拆分时机")
	var side := str(window.get("side", ""))
	var eligible_raw: Variant = window.get("eligible", [])
	var eligible: Array = eligible_raw if eligible_raw is Array else []
	if not eligible.is_empty() and not eligible.has(unit_id):
		return Result.failure("smolensk:breakdown-window", "20.0a：该单位不在当前拆分窗口")
	var unit: Dictionary = state.units.get(unit_id, {}) if state.units.get(unit_id, {}) is Dictionary else {}
	if side != "" and str(unit.get("side", "")) != side:
		return Result.failure("smolensk:breakdown-side", "只能拆出当前窗口本方单位")
	var context := _action_context()
	if side != "":
		context["breakdownActor"] = side
	return _run_action(BreakdownActions.plan_create(context, unit_id, timing))


func breakdown_absorb(parent_id: String, breakdown_id: String, timing := "segmentEnd") -> Dictionary:
	if timing != "segmentEnd" or str(_breakdown_window().get("timing", "")) != "segmentEnd":
		return Result.failure("smolensk:breakdown-timing", "20.0d：只有阶段结束时可以吸收拆分单位")
	return _run_action(BreakdownActions.plan_absorb(_action_context(), parent_id, breakdown_id, timing))


func breakdown_absorb_options(parent_id: String) -> Array:
	if str(_breakdown_window().get("timing", "")) != "segmentEnd":
		return []
	return BreakdownActions.absorb_options(_action_context(), parent_id)


func breakdown_due() -> Array:
	return BreakdownActions.absorb_due(_action_context(), "")


func _consolidation_veto(kind: String, keep: Dictionary, remove: Dictionary) -> String:
	if kind == ConsolidationActions.KIND_AIRCRAFT or actor() != "axis":
		return ""
	for facts: Dictionary in [keep, remove]:
		var formation: Variant = facts.get("formation_id", null)
		if formation != null and str(formation) != "":
			return "专规 3.3d：轴心国多单位编队不得整编"
	return ""


func _remove_formation_everywhere(formation: String) -> void:
	if formation.is_empty():
		return
	var needle := _model_key(formation)
	for id: String in state.units.keys().duplicate():
		var unit: Dictionary = state.units[id]
		var text := _model_key(str(unit.get("formation", "")) + " " + str(unit.get("name", "")) + " " + str(unit.get("definitionId", "")))
		if text.find(needle) >= 0:
			state.units.erase(id)
	for i in range(state.deadPile.size() - 1, -1, -1):
		var entry: Variant = state.deadPile[i]
		var dump := JSON.stringify(entry)
		if _model_key(dump).find(needle) >= 0:
			state.deadPile.remove_at(i)
