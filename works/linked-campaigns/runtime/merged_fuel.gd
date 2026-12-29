extends RefCounted

## L3（联动层）：正式合并初设的共享动作链 —— §12.5c-C 单枚单位供油子链。
##
## 规则判定一律转交通规，本文件只做两件事：
##   1. 把「直接拖取」的距离判据装进 action context（§12.3a 轮式 5 MP 或相邻 / §12.3c
##      最后一格边不耗 MP / §12.3d 用正常天气取费、未抵消敌 ZOC 阻挡两端），
##      判由 `supply_network.gd::can_draw` 做，本层不复制；
##   2. 把 `actions/fuel_actions.gd::plan_fuel_unit` 的 patch 写回合并状态
##      （`units[].fueled/fueledPhase`、`dumps[].tokens`、一条 `fuel` 日志）。
##
## 状态视图由调用方（`merged_movement.gd`）给出，本文件只依赖 L1 + 同层数据装配，
## 避免与 `merged_movement.gd` 互相 preload。
##
## 尚未接线（按拒绝码显式挡住的相邻入口，本子链不猜规则）：
##   12.5c-A 编队油 / 12.5c-B HQ 投送（`jansen_fuel.gd`，需编队标记与 HQ throw range 台账）、
##   运输件/马车货舱付款（合并快照的运输件 `cargo` 未装配）、12.6 追溯补给（三快照无源表）。

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const SupplyBoard := preload("res://scripts/rules/series/supply_board.gd")
const SupplyNetwork := preload("res://scripts/rules/series/supply_network.gd")
const Supplies := preload("res://works/linked-campaigns/rules/merged_supply.gd")
const MergedBoard := preload("res://works/linked-campaigns/rules/merged_board.gd")
const MergedTec := preload("res://works/linked-campaigns/rules/merged_tec.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")

const ACTIONS := ["fuel-unit", "fuel"]
## 12.5c-C 的单枚油「只在本阶段有效」，所以只在能动的三个阶段买。
const FUEL_PHASES := [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]
## 12.3a：直接拖取距离**一律按轮式 MP 计**（单位自身印的徒步/履带不参与计距）。
const DRAW_MOBILITY := "wheel"
## §12.3d：取费基线是「正常」天气（`trace_step_cost` 内部先按 dry 算，泥泞/雪/运输破坏不加价），
## 但天气临时**降低**的成本仍可用，所以传入的是该格所属作品的当前地面天气，缺记录时回落到这里。
const DRAW_WEATHER := "dry"


## 12.5c-C 的单枚油戳（`fuel.gd::phase_key`）：界面与用例都按同一口径读它。
static func phase_stamp(view: Dictionary) -> String:
	return Fuel.phase_key(view)


## 该方本阶段能不能买单枚油（窗口 + 行动方），与 `fuel_actions.gd` 的 `canAct` 同一口径。
static func window_open(game: Dictionary, view: Dictionary, side: String) -> bool:
	if bool(game.get("over", false)):
		return false
	var cursor: Dictionary = view.get("cursor", {}) if view.get("cursor") is Dictionary else {}
	if not FUEL_PHASES.has(str(cursor.get("phase", ""))):
		return false
	var actor := MergedCampaign.phase_actor(game)
	return actor != "" and actor == side


## 该单位此刻可用的付款来源（只读）：按通规枚举，逐条给出 `{id, hex, tokens}`。
static func pending(game: Dictionary, view: Dictionary, side: String, unit_id: String) -> Dictionary:
	return pending_with(environment(game, view, side), game, view, side, unit_id)


## 同上，但复用一份已装好的判据环境（批量查询/名单标注时用，避免每次重建 5 万格边图）。
static func pending_with(env: Dictionary, game: Dictionary, view: Dictionary, side: String,
		unit_id: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if not units.has(unit_id):
		return Result.failure("link:action-unit", "合并盘面上没有该算子：%s" % unit_id)
	var unit: Dictionary = units[unit_id]
	if str(unit.get("hex", "")) == "":
		return Result.failure("link:action-unit", "该算子不在盘面格上")
	if str(unit.get("side", "")) != side:
		return Result.failure("link:action-unit", "只能给本方算子供油")
	if not window_open(game, view, side):
		return Result.failure("link:fuel-window", "单枚供油只在移动/反应/进击阶段、由行动方购买")
	var amount := Fuel.single_unit_tokens()
	if not Fuel.needs_fuel(unit, side, view):
		return Result.failure("link:fuel-not-needed", "该算子此刻不需要再供油（§12.5a）")
	var sources := FuelActions.payment_sources(context_with(env, view, side), unit, amount, "fuel")
	return Result.success({"unitId": unit_id, "hex": str(unit.get("hex", "")),
		"tokens": amount, "sources": sources})


## 名单/界面批量口径：一次性装好环境，返回 `unit_id → 可达来源数`。
static func source_counts(game: Dictionary, view: Dictionary, side: String,
		unit_ids: Array) -> Dictionary:
	var out := {}
	if unit_ids.is_empty():
		return out
	var env := environment(game, view, side)
	for raw_id: Variant in unit_ids:
		var found: Dictionary = pending_with(env, game, view, side, str(raw_id))
		out[str(raw_id)] = (found.value.get("sources", []) as Array).size() if found.ok else 0
	return out


## 提交一次单枚供油：先拦窗口/单位，再走 L1 `plan_fuel_unit`，成功后把 patch 写回合并状态。
static func apply(game: Dictionary, view: Dictionary, side: String, action: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var actor := MergedCampaign.phase_actor(game)
	if actor == "" or actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % (actor if actor != "" else "行动方"))
	var unit_id := str(action.get("unitId", action.get("unit_id", "")))
	if unit_id == "":
		return Result.failure("link:action-unit", "请选择要供油的算子")
	if not window_open(game, view, side):
		return Result.failure("link:fuel-window", "单枚供油只在移动/反应/进击阶段、由行动方购买")
	var units_all: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if not units_all.has(unit_id) or not units_all[unit_id] is Dictionary:
		return Result.failure("link:action-unit", "合并盘面上没有该算子：%s" % unit_id)
	if str((units_all[unit_id] as Dictionary).get("side", "")) != side:
		return Result.failure("link:action-unit", "只能给本方算子供油")
	var source := str(action.get("source", action.get("sourceId", action.get("dumpId", ""))))
	if source == "":
		# 只认显式的来源格；通用 `hex` 在移动动作里指目标格，拿来当来源会扣错站。
		var source_hex := str(action.get("sourceHex", ""))
		if source_hex != "":
			source = Supplies.dump_id(side, source_hex)
	if source == "":
		return Result.failure("link:fuel-source", "请选择要支取的补给站")
	var planned := FuelActions.plan_fuel_unit(context(game, view, side), unit_id, source)
	if not planned.ok:
		return planned
	var value: Dictionary = planned.value
	var patch: Dictionary = value.get("patch", {}) if value.get("patch") is Dictionary else {}
	_write_back(game, patch)
	var tokens := int(value.get("tokens", Fuel.single_unit_tokens()))
	_log(game, "fuel", {"side": side, "unitId": unit_id, "source": source, "tokens": tokens})
	return Result.success({"unitId": unit_id, "source": source, "tokens": tokens,
		"fueledPhase": _phase_of(game, unit_id), "state": game})


## 回灌后的油戳（读 `game.units`，不读写回前的视图快照，否则返回的是旧值）。
static func _phase_of(game: Dictionary, unit_id: String) -> String:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	if not units.has(unit_id) or not units[unit_id] is Dictionary:
		return ""
	return str((units[unit_id] as Dictionary).get("fueledPhase", ""))


## action context：距判据只给「单位格 ↔ 补给站格」这一对，付款枚举与 patch 归 L1。
static func context(game: Dictionary, view: Dictionary, side: String) -> Dictionary:
	return context_with(environment(game, view, side), view, side)


static func context_with(env: Dictionary, view: Dictionary, side: String) -> Dictionary:
	var network: Variant = env.get("network")
	return {
		"state": view,
		"actor": side,
		"canAct": func(unit: Dictionary) -> bool: return _eligible(unit),
		"canUseSourceForUnit": func(_side: String, unit_hex: String, source_hex: String,
				_unit: Dictionary) -> bool:
			return network.can_draw(unit_hex, source_hex, DRAW_MOBILITY),
	}


static func _eligible(unit: Dictionary) -> bool:
	return bool(unit.get("combat", false)) and str(unit.get("hex", "")) != "" \
		and Fuel.needs_fuel(unit, str(unit.get("side", "")))


## 一次装好的判据环境：盘面图、表、ZOC 与补给网络实例（批量查询时复用同一份）。
static func environment(game: Dictionary, view: Dictionary, side: String) -> Dictionary:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var neighbors: Dictionary = raw.get("neighbors", {}) if raw.get("neighbors") is Dictionary else {}
	var rails := _rail_sets(raw)
	var tables: Dictionary = MergedTec.charts(
		game.get("mergedTec", {}) if game.get("mergedTec") is Dictionary else {})
	# 追溯取费每步都要问「该格的天气」，逐次调 `work_of` 会把 5 MP 可达搜索放大成几百毫秒；
	# 这里一次按格预算所属作品与三组地面天气，供闭包只做字典查表。
	var work_by_hex := {}
	for raw_hex: Variant in hexes.keys():
		var cell: Variant = hexes[raw_hex]
		work_by_hex[str(raw_hex)] = MergedTec.work_of(cell) if cell is Dictionary else ""
	var ground_by_work := {}
	var groups: Variant = game.get("groups", [])
	if groups is Array:
		for raw_group: Variant in groups:
			ground_by_work[str(raw_group)] = _ground_weather(game, str(raw_group))
	var graph := MergedBoard.graph(raw)
	graph["neighbors"] = neighbors
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	var own_hexes := {}
	var enemy_combat: Array = []
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if str(unit.get("side", "")) == side:
			own_hexes[hex] = true
		elif bool(unit.get("combat", false)):
			enemy_combat.append(hex)
	var zoc := Zoc.unnegated(Zoc.enemy_zoc(units, side, neighbors), own_hexes)
	var controlled: Array = []
	var control: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
	for raw_hex: Variant in control.keys():
		if str(control[raw_hex]) == side:
			controlled.append(str(raw_hex))
	var board := SupplyBoard.board(graph, {
		"detrainable": func(hex: String) -> bool: return rails.hexes.has(hex),
		"railCanTrace": func(from: String, to: String) -> bool:
			return rails.edges.has(_pair(from, to)),
		"traceCost": func(from: String, to: String, mobility: String) -> Variant:
			var work := str(work_by_hex.get(to, ""))
			return MergedTec.trace_step_cost(raw, tables, from, to, mobility,
				str(ground_by_work.get(work, DRAW_WEATHER)), {}),
	})
	var network := SupplyNetwork.new(board, {
		"controlled": controlled,
		"enemyCombat": enemy_combat,
		"unnegatedEnemyZoc": zoc,
		"headquarters": [],
		"extenders": [],
	})
	return {"network": network, "hexes": hexes}


## 铁路事实：哪些格压在铁路上（§13.3c 的 detrainable 判据只认这个印面事实）、
## 哪些格边是铁路（§13.3h 的铁路路径）。
static func _rail_sets(raw: Dictionary) -> Dictionary:
	var hexes := {}
	var edges := {}
	var rows: Dictionary = raw.get("edges", {}) if raw.get("edges") is Dictionary else {}
	for raw_key: Variant in rows.keys():
		var row: Variant = rows[raw_key]
		if not row is Dictionary or not bool((row as Dictionary).get("rail_present", false)):
			continue
		var key := str(raw_key)
		var split := key.split("-")
		if split.size() != 2:
			continue
		hexes[split[0]] = true
		hexes[split[1]] = true
		edges[_pair(split[0], split[1])] = true
	return {"hexes": hexes, "edges": edges}


## 格边键与方向无关（合并库按印刷方向存 `from-to`，查询两边都试）。
static func _pair(from: String, to: String) -> String:
	return (from + "|" + to) if from <= to else (to + "|" + from)


## 该格印面归属的作品名（按格预算一次，见 `environment`）。
## §12.3d：取费基线是「正常」天气（`trace_step_cost` 内部先按 dry 算，泥泞/雪/运输破坏不加价），
## 但天气临时**降低**的成本仍可用；三组天气各自独立，按格所属作品取当前地面天气。
static func _ground_weather(game: Dictionary, group: String) -> String:
	var rows: Variant = game.get("weatherByGroup", {})
	if not rows is Dictionary or group == "":
		return DRAW_WEATHER
	var row: Variant = (rows as Dictionary).get(group, {})
	if not row is Dictionary:
		return DRAW_WEATHER
	var ground := str((row as Dictionary).get("ground", ""))
	return ground if ground in ["dry", "mud", "freeze", "ice"] else DRAW_WEATHER


## patch 只认本子链接手的字段：油戳与货舱余量；其余视图归一字段（`stats` 等）不回灌。
static func _write_back(game: Dictionary, patch: Dictionary) -> void:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var upserts: Dictionary = patch.get("unitUpserts", {}) if patch.get("unitUpserts") is Dictionary else {}
	for raw_id: Variant in upserts.keys():
		var row: Variant = upserts[raw_id]
		if not row is Dictionary or not units.has(str(raw_id)):
			continue
		var target: Variant = units[str(raw_id)]
		if not target is Dictionary:
			continue
		for key: String in ["fueled", "fueledPhase", "cargo"]:
			if (row as Dictionary).has(key):
				(target as Dictionary)[key] = (row as Dictionary)[key]
	var dump_upserts: Dictionary = patch.get("dumpUpserts", {}) \
		if patch.get("dumpUpserts") is Dictionary else {}
	if dump_upserts.is_empty():
		return
	var dumps: Dictionary = (game.get("dumps", {}) as Dictionary).duplicate(true) \
		if game.get("dumps") is Dictionary else {}
	if game.get("dumps") is not Dictionary:
		# 旧档/旧快照没有 dumps 键时不能只写 upsert 项，否则其余 SP 全丢账；按盘面标记重建。
		var markers: Variant = game.get("markers", [])
		dumps = Supplies.dumps(markers if markers is Array else [])
	for raw_dump: Variant in dump_upserts.keys():
		var row: Variant = dump_upserts[raw_dump]
		if row is Dictionary:
			dumps[str(raw_dump)] = (row as Dictionary).duplicate(true)
	game["dumps"] = dumps


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game["historyLog"] as Array).append({"turn": int(game.get("turn", 1)), "event": event,
		"data": data})
