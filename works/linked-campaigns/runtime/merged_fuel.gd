extends RefCounted

## L3（联动层）：正式合并初设的共享动作链 —— §12.5c 供油子链（C 单枚 / B 司令部投送）。
##
## 规则判定一律转交通规，本文件只做三件事：
##   1. 把「直接拖取」的距离判据装进 action context（§12.3a 轮式 5 MP 或相邻 / §12.3c
##      最后一格边不耗 MP / §12.3d 用正常天气取费、未抵消敌 ZOC 阻挡两端），
##      判由 `supply_network.gd::can_draw` 做，本层不复制；
##   2. 把 `actions/fuel_actions.gd::plan_fuel_unit` 的 patch 写回合并状态
##      （`units[].fueled/fueledPhase`、`dumps[].tokens`、一条 `fuel` 日志）；
##   3. §12.5c-B：买「司令部批量油」1 SP（§12.1a：1 SP = 4T）记在 `game.headquartersFuel`，
##      投送只查独立单位、投送距离与「本阶段同一 HQ 不能从另一格再投」，不再付油；
##      清理阶段末由 `release_bulk_fuel` 收回。
##
## 状态视图由调用方（`merged_movement.gd`）给出，本文件只依赖 L1 + 同层数据装配。
## #224 起本文件不再 preload `merged_campaign.gd`（「按游标取行动方」已下移到 `rules/merged_phase.gd`），
## 因此 `merged_victory.gd` 与 `merged_campaign.gd` 可以反向使用本文件的 `environment`
## （CRM 05 ②档的追溯补给判据走的就是这张网，见 `rules/merged_victory.gd::crimea_trace`）。
##
## 尚未接线（按拒绝码显式挡住的相邻入口，本子链不猜规则）：
##   运输件/马车货舱付款（`cargo` 未装配）、12.6c 吃图上补给与 12.6e/6f/6g
##   （源表与路径已在 `rules/merged_trace.gd` + 本文件 `environment` 里，这三类仍未接）、
##   12.7 延补队的**生成/解散/崩溃**动作（运输点数翻面、TTW 3.6 STE 池子尚未接；
##   台账与在盘延补队 links 已由 `rules/merged_logistics.gd` 汇出并接进本文件 `environment`）。

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Hq := preload("res://scripts/rules/series/hq.gd")
const FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const SupplyBoard := preload("res://scripts/rules/series/supply_board.gd")
const SupplyNetwork := preload("res://scripts/rules/series/supply_network.gd")
const Supplies := preload("res://works/linked-campaigns/rules/merged_supply.gd")
const MergedBoard := preload("res://works/linked-campaigns/rules/merged_board.gd")
const MergedTec := preload("res://works/linked-campaigns/rules/merged_tec.gd")
const MergedPorts := preload("res://works/linked-campaigns/rules/merged_ports.gd")
const MergedTrace := preload("res://works/linked-campaigns/rules/merged_trace.gd")
const MergedLogistics := preload("res://works/linked-campaigns/rules/merged_logistics.gd")
const MergedPhase := preload("res://works/linked-campaigns/rules/merged_phase.gd")

const ACTIONS := ["fuel-unit", "fuel"]
## §12.5c-B 的两个入口：先买司令部批量油，再向独立单位投送。
const HQ_BUY := "fuel-headquarters"
const HQ_DELIVER := "fuel-headquarters-deliver"
const HQ_ACTIONS := [HQ_BUY, HQ_DELIVER]
## §12.5c-A 的编队油入口：付 1 SP 覆盖整个编队到本方清理阶段末。
const FORMATION_BUY := "fuel-formation"
const FORMATION_ACTIONS := [FORMATION_BUY]
## 12.5c(B) 的买油台账：每条 `{side, id, used?}`，`used` 记「本阶段从哪格投过」。
const HQ_MARKERS_KEY := "headquartersFuel"
## 12.5c(A) 的买油台账：每条 `{side, formation, recipients, source|headquartersId}`。
const FORMATION_MARKERS_KEY := "formationFuel"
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
	var actor := MergedPhase.actor(game)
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
	var actor := MergedPhase.actor(game)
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


# ---------- §12.5c-B：司令部批量油与投送 ----------

## §12.5c-B 的买油价：`fuel.hqSp`（1 SP）× §12.1a 的 4T/SP。
static func hq_tokens() -> int:
	return int(Constants.value_of("fuel.hqSp")) * Supplies.SP_TOKENS


## §12.5c(A–B)：批量油只能在移动/反应/进击段、非解冻、且无在结算战斗/轰炸时买；
## 判据转交 `fuel.gd::bulk_window_open`，本层只提供合并回合机的事实（它就是玩家回合）。
static func bulk_window(game: Dictionary, view: Dictionary, side: String) -> bool:
	if bool(game.get("over", false)):
		return false
	var cursor: Dictionary = view.get("cursor", {}) if view.get("cursor") is Dictionary else {}
	var targets: Variant = game.get("combatTargets", [])
	return Fuel.bulk_window_open("playing", "player-turn", str(cursor.get("phasing", "")),
		str(cursor.get("phase", "")), side, game.get("combat") != null, game.get("barrage") != null,
		_ground_any(game), (targets as Array).size() if targets is Array else 0)


## 三组天气各自独立：只要有一组处于解冻就算解冻（合并天气值域 dry/mud/freeze/ice，见 `_ground_weather`）。
static func _ground_any(game: Dictionary) -> String:
	var groups: Variant = game.get("groups", [])
	if not groups is Array or (groups as Array).is_empty():
		return DRAW_WEATHER
	var first := ""
	for raw_group: Variant in groups:
		var value := _ground_weather(game, str(raw_group))
		if value == "thaw":
			return value
		if first == "":
			first = value
	return first if first != "" else DRAW_WEATHER


## §12.5c-B 买油待付款（只读）：这支司令部此刻能不能买、要付多少、有哪些可达来源。
static func hq_buy_pending(game: Dictionary, view: Dictionary, side: String,
		hq_id: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	if not bulk_window(game, view, side):
		return Result.failure("link:fuel-window", "批量油只能在移动/反应/进击段、由行动方购买")
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if not units.has(hq_id) or not units[hq_id] is Dictionary:
		return Result.failure("link:action-unit", "合并盘面上没有该司令部：%s" % hq_id)
	var hq: Dictionary = units[hq_id]
	if str(hq.get("hex", "")) == "":
		return Result.failure("link:action-unit", "该司令部不在盘面格上")
	if str(hq.get("side", "")) != side or not Hq.can_throw(hq):
		return Result.failure("link:fuel-headquarters", "请选择本方在盘面、非战略模式的司令部")
	var flag: Variant = hq.get("headquarters")
	if not flag is Dictionary:
		return Result.failure("link:fuel-headquarters-range", "该司令部缺印面投送距离，不能投送")
	if not _marker_of(_hq_markers(game), side, hq_id).is_empty():
		return Result.failure("link:fuel-headquarters-active", "这支司令部本回合已买过批量油")
	var amount := hq_tokens()
	var env := environment(game, view, side)
	var sources := FuelActions.payment_sources(
		_source_context(env, view, side, str(hq.get("hex", ""))), hq, amount, "fuel")
	return Result.success({"headquartersId": hq_id, "hex": str(hq.get("hex", "")),
		"tokens": amount, "throwRange": float((flag as Dictionary).get("throwRange", 0.0)),
		"sources": sources})


## §12.5c-B 投送待选（只读）：本单位能否接受投送、哪些司令部此刻能投（已排除本阶段换格的锁）。
static func hq_pending(game: Dictionary, view: Dictionary, side: String,
		unit_id: String) -> Dictionary:
	return hq_pending_with(environment(game, view, side), game, view, side, unit_id)


static func hq_pending_with(env: Dictionary, game: Dictionary, view: Dictionary, side: String,
		unit_id: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if not units.has(unit_id) or not units[unit_id] is Dictionary:
		return Result.failure("link:action-unit", "合并盘面上没有该算子：%s" % unit_id)
	var unit: Dictionary = units[unit_id]
	if str(unit.get("hex", "")) == "":
		return Result.failure("link:action-unit", "该算子不在盘面格上")
	if str(unit.get("side", "")) != side:
		return Result.failure("link:action-unit", "只能给本方算子供油")
	if not window_open(game, view, side):
		return Result.failure("link:fuel-window", "供油只在移动/反应/进击阶段、由行动方执行")
	if not Fuel.needs_fuel(unit, side, view):
		return Result.failure("link:fuel-not-needed", "该算子此刻不需要再供油（§12.5a）")
	if not Fuel.is_independent(unit):
		return Result.failure("link:fuel-independent", "只有独立单位能接受司令部投送（§12.5c）")
	var network: Variant = env.get("network")
	var cursor: Dictionary = view.get("cursor", {}) if view.get("cursor") is Dictionary else {}
	var rows: Array = []
	for raw_marker: Variant in _hq_markers(game):
		var marker: Dictionary = raw_marker
		if str(marker.get("side", "")) != side:
			continue
		var hq_id := str(marker.get("id", ""))
		if not units.has(hq_id) or not units[hq_id] is Dictionary:
			continue
		var hq: Dictionary = units[hq_id]
		var hq_hex := str(hq.get("hex", ""))
		if hq_hex == "":
			continue
		if Fuel.delivery_used_elsewhere(marker.get("used"), cursor, hq_hex):
			continue
		if not network.in_throw_range(hq_id, str(unit.get("hex", "")), unit):
			continue
		var flag: Variant = hq.get("headquarters")
		var range_v := float((flag as Dictionary).get("throwRange", 0.0)) if flag is Dictionary else 0.0
		rows.append({"headquartersId": hq_id, "hex": hq_hex, "throwRange": range_v})
	return Result.success({"unitId": unit_id, "hex": str(unit.get("hex", "")), "tokens": 0,
		"headquarters": rows})


## 名单批量口径：`unit_id → 可投送的司令部数`（一次装好环境复用）。
static func hq_source_counts(game: Dictionary, view: Dictionary, side: String,
		unit_ids: Array) -> Dictionary:
	var out := {}
	if unit_ids.is_empty():
		return out
	var env := environment(game, view, side)
	for raw_id: Variant in unit_ids:
		var found := hq_pending_with(env, game, view, side, str(raw_id))
		out[str(raw_id)] = (found.value.get("headquarters", []) as Array).size() if found.ok else 0
	return out


## 买 §12.5c-B 的司令部批量油：扣 4T、记 `headquartersFuel` 标记；投送阶段不再付费。
static func apply_hq_buy(game: Dictionary, view: Dictionary, side: String,
		action: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var actor := MergedPhase.actor(game)
	if actor == "" or actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % (actor if actor != "" else "行动方"))
	var hq_id := str(action.get("headquartersId", action.get("hq", action.get("unitId", ""))))
	if hq_id == "":
		return Result.failure("link:action-unit", "请选择要买批量油的司令部")
	if not bulk_window(game, view, side):
		return Result.failure("link:fuel-window", "批量油只能在移动/反应/进击段、由行动方购买")
	var units_all: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if not units_all.has(hq_id) or not units_all[hq_id] is Dictionary:
		return Result.failure("link:action-unit", "合并盘面上没有该司令部：%s" % hq_id)
	var hq: Dictionary = units_all[hq_id]
	if str(hq.get("side", "")) != side or not Hq.can_throw(hq):
		return Result.failure("link:fuel-headquarters", "请选择本方在盘面、非战略模式的司令部")
	var hq_hex := str(hq.get("hex", ""))
	if hq_hex == "":
		return Result.failure("link:action-unit", "该司令部不在盘面格上")
	var flag: Variant = hq.get("headquarters")
	if not flag is Dictionary:
		return Result.failure("link:fuel-headquarters-range", "该司令部缺印面投送距离，不能投送")
	var markers := _hq_markers(game)
	if not _marker_of(markers, side, hq_id).is_empty():
		return Result.failure("link:fuel-headquarters-active", "这支司令部本回合已买过批量油")
	var source := str(action.get("source", action.get("sourceId", action.get("dumpId", ""))))
	if source == "":
		var source_hex := str(action.get("sourceHex", ""))
		if source_hex != "":
			source = Supplies.dump_id(side, source_hex)
	if source == "":
		return Result.failure("link:fuel-source", "请选择要支取的补给站")
	var dumps := _dumps_of(game)
	if not dumps.has(source) or not dumps[source] is Dictionary:
		return Result.failure("link:fuel-source", "该补给站不在台账里：%s" % source)
	var dump: Dictionary = dumps[source]
	if str(dump.get("side", "")) != side:
		return Result.failure("link:fuel-source", "只能支取本方的补给站")
	var amount := hq_tokens()
	if int(dump.get("tokens", 0)) < amount:
		return Result.failure("link:fuel-tokens", "该补给站只剩 %dT，买批量油要 %dT"
			% [int(dump.get("tokens", 0)), amount])
	var network: Variant = environment(game, view, side).get("network")
	if not network.can_draw(hq_hex, str(dump.get("hex", "")), DRAW_MOBILITY):
		return Result.failure("link:fuel-source-range", "所选油源不在司令部的抽取距离内")
	var next: Dictionary = dump.duplicate(true)
	next["tokens"] = int(dump.get("tokens", 0)) - amount
	dumps[source] = next
	game["dumps"] = dumps
	markers.append({"side": side, "id": hq_id})
	game[HQ_MARKERS_KEY] = markers
	_log(game, "fuel-headquarters", {"side": side, "headquartersId": hq_id, "source": source,
		"tokens": amount, "hex": hq_hex})
	return Result.success({"headquartersId": hq_id, "hex": hq_hex, "source": source,
		"tokens": amount, "state": game})


## 投 §12.5c-B 的司令部批量油：独立单位、投送距离内、本阶段未被同一 HQ 从另一格投过；
## 投送本身不再付油（4T 在买油时已付），只把单位标成 `fueled` 并锁 HQ 的投送格。
static func apply_hq_deliver(game: Dictionary, view: Dictionary, side: String,
		action: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var actor := MergedPhase.actor(game)
	if actor == "" or actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % (actor if actor != "" else "行动方"))
	var unit_id := str(action.get("unitId", action.get("unit_id", "")))
	if unit_id == "":
		return Result.failure("link:action-unit", "请选择要供油的算子")
	var hq_id := str(action.get("headquartersId", action.get("hq", "")))
	if hq_id == "":
		return Result.failure("link:action-unit", "请选择投送批量油的司令部")
	if not window_open(game, view, side):
		return Result.failure("link:fuel-window", "供油只在移动/反应/进击阶段、由行动方执行")
	var units_all: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if not units_all.has(unit_id) or not units_all[unit_id] is Dictionary:
		return Result.failure("link:action-unit", "合并盘面上没有该算子：%s" % unit_id)
	var unit: Dictionary = units_all[unit_id]
	if str(unit.get("hex", "")) == "":
		return Result.failure("link:action-unit", "该算子不在盘面格上")
	if str(unit.get("side", "")) != side:
		return Result.failure("link:action-unit", "只能给本方算子供油")
	if not Fuel.needs_fuel(unit, side, view):
		return Result.failure("link:fuel-not-needed", "该算子此刻不需要再供油（§12.5a）")
	if not Fuel.is_independent(unit):
		return Result.failure("link:fuel-independent", "只有独立单位能接受司令部投送（§12.5c）")
	var markers := _hq_markers(game)
	var marker := _marker_of(markers, side, hq_id)
	if marker.is_empty():
		return Result.failure("link:fuel-headquarters-unfueled", "这支司令部还没有本回合的批量油标记")
	if not units_all.has(hq_id) or not units_all[hq_id] is Dictionary:
		return Result.failure("link:fuel-headquarters", "该司令部已不在盘面")
	var hq: Dictionary = units_all[hq_id]
	var hq_hex := str(hq.get("hex", ""))
	if hq_hex == "":
		return Result.failure("link:fuel-headquarters", "该司令部不在盘面格上")
	var cursor: Dictionary = view.get("cursor", {}) if view.get("cursor") is Dictionary else {}
	if Fuel.delivery_used_elsewhere(marker.get("used"), cursor, hq_hex):
		return Result.failure("link:fuel-headquarters-phase", "这支司令部本阶段已从另一格投过油")
	var network: Variant = environment(game, view, side).get("network")
	if not network.in_throw_range(hq_id, str(unit.get("hex", "")), unit):
		return Result.failure("link:fuel-headquarters-range", "该独立单位不在司令部投送距离内")
	var used := {"turn": int(cursor.get("turn", view.get("turn", 0))),
		"phasing": str(cursor.get("phasing", "")), "phase": str(cursor.get("phase", "")),
		"hex": hq_hex}
	var kept: Array = []
	for raw_marker: Variant in markers:
		var row: Dictionary = raw_marker
		if str(row.get("side", "")) == side and str(row.get("id", "")) == hq_id:
			var next: Dictionary = row.duplicate(true)
			next["used"] = used
			kept.append(next)
		else:
			kept.append(row)
	game[HQ_MARKERS_KEY] = kept
	var units_store: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	if units_store.has(unit_id) and units_store[unit_id] is Dictionary:
		var target: Dictionary = units_store[unit_id]
		target["fueled"] = true
		target.erase("fueledPhase")
	_log(game, "fuel-headquarters-deliver", {"side": side, "unitId": unit_id,
		"headquartersId": hq_id, "hex": hq_hex, "used": used})
	return Result.success({"unitId": unit_id, "headquartersId": hq_id, "tokens": 0,
		"fueledPhase": _phase_of(game, unit_id), "state": game})


## §12.5c-A 的买油价：`fuel.formationSp`（1 SP）× §12.1a 的 4T/SP。
static func formation_tokens() -> int:
	return int(Constants.value_of("fuel.formationSp")) * Supplies.SP_TOKENS


## §12.5c-A：编队成员＝本方在盘、战斗面、印面写明同一编队（`formationLabel`）的件。
## 无编队归属的件（独立单位/缺印值）不进来：编队油覆盖不到它们，仍走 §12.5c(C) 单枚法。
static func formation_members(view: Dictionary, side: String, formation: String) -> Array:
	var out: Array = []
	var label := str(formation).strip_edges()
	if label == "":
		return out
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		if not bool(unit.get("combat", true)):
			continue
		if str(unit.get("formationLabel", "")) != label:
			continue
		out.append(str(raw_id))
	out.sort()
	return out


## §12.5c-A 买油待付款（只读）：这支编队此刻能不能买、要付多少、能走哪几条同源路径。
## 同源判定沿用 §12.5c 的既有两条：① 直接抽同一个补给站（全员都能 draw 它）；
## ② 由一支司令部中继投送（全员都在它的 throw range 内、且它自己能抽到该站）——两条都照付 1 SP。
static func formation_buy_pending(game: Dictionary, view: Dictionary, side: String,
		formation: String) -> Dictionary:
	return formation_buy_pending_with(environment(game, view, side), game, view, side, formation)


## 批量口径：一次装好环境后逐编队复用（界面按阶段列出可整队订阅的编队时用这个）。
static func formation_buy_pending_with(env: Dictionary, game: Dictionary, view: Dictionary,
		side: String, formation: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	if not bulk_window(game, view, side):
		return Result.failure("link:fuel-window", "批量油只能在移动/反应/进击段、由行动方购买")
	var label := str(formation).strip_edges()
	if label == "":
		return Result.failure("link:fuel-formation", "请选择要加油的编队")
	var members := formation_members(view, side, label)
	if members.is_empty():
		return Result.failure("link:fuel-formation-members", "该编队没有在盘面、能动的成员")
	if not _formation_marker(_formation_markers(game), side, label).is_empty():
		return Result.failure("link:fuel-formation-active", "这支编队本回合已买过编队油")
	var amount := formation_tokens()
	var network: Variant = env.get("network")
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	# ① 直抽同源：先取第一名成员的可达站集合，再与其余成员取交集（判据全走 L1）。
	var shared := {}
	var first := true
	for raw_id: Variant in members:
		var member: Dictionary = units[str(raw_id)]
		var sources := FuelActions.payment_sources(
			_source_context(env, view, side, str(member.get("hex", ""))), member, amount, "fuel")
		var ids := {}
		for raw_source: Variant in sources:
			ids[str((raw_source as Dictionary).get("id", ""))] = true
		if first:
			shared = ids
			first = false
		else:
			var kept := {}
			for raw_key: Variant in shared.keys():
				if ids.has(str(raw_key)):
					kept[str(raw_key)] = true
			shared = kept
		if shared.is_empty():
			break
	var dumps := _dumps_of(game)
	var source_rows: Array = []
	for raw_key: Variant in shared.keys():
		var dump: Variant = dumps.get(str(raw_key), {})
		if not dump is Dictionary:
			continue
		source_rows.append({"id": str(raw_key), "hex": str((dump as Dictionary).get("hex", "")),
			"tokens": int((dump as Dictionary).get("tokens", 0))})
	# ② 由一支司令部中继投送：付款不变（仍是 1 SP=4T，12.5c-A 的 `fuelCost(..., FORMATION)`
	#    无条件 `spend(1 SP)`），HQ 只决定成员能否从同一站取油。这里把「该 HQ 能抽且余量够的站」
	#    一并报出，供共享 UI 直接做「选编队 + 选司令部 + 选它的一站」三选。
	var payable: Array = []
	for raw_key: Variant in dumps.keys():
		var dump_v: Variant = dumps[str(raw_key)]
		if not dump_v is Dictionary:
			continue
		if str((dump_v as Dictionary).get("side", "")) != side:
			continue
		if int((dump_v as Dictionary).get("tokens", 0)) < amount:
			continue
		payable.append(str(raw_key))
	var hq_rows: Array = []
	for row: Dictionary in _headquarters(units, side):
		var hq_id := str(row.get("id", ""))
		var covered := true
		for raw_id: Variant in members:
			var member: Dictionary = units[str(raw_id)]
			if not network.in_throw_range(hq_id, str(member.get("hex", "")), member):
				covered = false
				break
		if not covered:
			continue
		var hq_sources: Array = []
		for raw_key: Variant in payable:
			var dump_v: Variant = dumps[str(raw_key)]
			if network.can_draw(str(row.get("hex", "")), str((dump_v as Dictionary).get("hex", "")),
					DRAW_MOBILITY):
				hq_sources.append({"id": str(raw_key), "hex": str((dump_v as Dictionary).get("hex", "")),
					"tokens": int((dump_v as Dictionary).get("tokens", 0))})
		if hq_sources.is_empty():
			continue
		hq_rows.append({"headquartersId": hq_id, "hex": str(row.get("hex", "")),
			"throwRange": float(row.get("throwRange", 0.0)), "sources": hq_sources})
	return Result.success({"formation": label, "tokens": amount, "members": members,
		"sources": source_rows, "headquarters": hq_rows})


## §12.5c-A 买编队油：任何路径都付 1 SP（`fuelCost(..., FORMATION)` 无条件 `spend(1 SP)`）。
## `headquartersId` 只是中继手段——成员经该司令部投送取同一站，**不替代付款**（作品层
## `third-winter/rules/fuel.gd::buy_formation_fuel` 同口径：`payments` 必须 4T，HQ 只进 `can_use`）。
## 买成功后成员标 `fueled`（无阶段戳 → 延续到本方清理阶段末）并记 `formationFuel`。
static func apply_formation_buy(game: Dictionary, view: Dictionary, side: String,
		action: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var actor := MergedPhase.actor(game)
	if actor == "" or actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % (actor if actor != "" else "行动方"))
	var label := str(action.get("formation", action.get("formationId", ""))).strip_edges()
	if label == "":
		return Result.failure("link:fuel-formation", "请选择要加油的编队")
	if not bulk_window(game, view, side):
		return Result.failure("link:fuel-window", "批量油只能在移动/反应/进击段、由行动方购买")
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	var members := formation_members(view, side, label)
	if members.is_empty():
		return Result.failure("link:fuel-formation-members", "该编队没有在盘面、能动的成员")
	var markers := _formation_markers(game)
	if not _formation_marker(markers, side, label).is_empty():
		return Result.failure("link:fuel-formation-active", "这支编队本回合已买过编队油")
	var amount := formation_tokens()
	var env := environment(game, view, side)
	var network: Variant = env.get("network")
	# 付款来源：两条路径都从同一个补给站付 4T（§12.5c-A 的「同源」= 同一来源，HQ 只是中继）。
	var source := str(action.get("source", action.get("sourceId", action.get("dumpId", ""))))
	if source == "":
		var source_hex := str(action.get("sourceHex", ""))
		if source_hex != "":
			source = Supplies.dump_id(side, source_hex)
	if source == "":
		return Result.failure("link:fuel-source", "请选择要支取的补给站")
	var dumps := _dumps_of(game)
	if not dumps.has(source) or not dumps[source] is Dictionary:
		return Result.failure("link:fuel-source", "该补给站不在台账里：%s" % source)
	var dump: Dictionary = dumps[source]
	if str(dump.get("side", "")) != side:
		return Result.failure("link:fuel-source", "只能支取本方的补给站")
	if int(dump.get("tokens", 0)) < amount:
		return Result.failure("link:fuel-tokens", "该补给站只剩 %dT，编队油要 %dT"
			% [int(dump.get("tokens", 0)), amount])
	var dump_hex := str(dump.get("hex", ""))
	var marker := {"side": side, "formation": label, "recipients": members, "source": source}
	var hq_id := str(action.get("headquartersId", action.get("hq", "")))
	if hq_id != "":
		# ② 司令部中继：成员经该 HQ 投送取这一站，付款照旧（不再有「已买油就免单」这条路）。
		if not units.has(hq_id) or not units[hq_id] is Dictionary:
			return Result.failure("link:action-unit", "该司令部已不在盘面")
		var hq: Dictionary = units[hq_id]
		if str(hq.get("side", "")) != side or not Hq.can_throw(hq):
			return Result.failure("link:fuel-headquarters", "请选择本方在盘面、非战略模式的司令部")
		if not hq.get("headquarters") is Dictionary:
			return Result.failure("link:fuel-headquarters-range", "该司令部缺印面投送距离，不能投送")
		if not network.can_draw(str(hq.get("hex", "")), dump_hex, DRAW_MOBILITY):
			return Result.failure("link:fuel-source-range", "所选油源不在司令部的抽取距离内")
		for raw_id: Variant in members:
			var member: Dictionary = units[str(raw_id)]
			if not network.in_throw_range(hq_id, str(member.get("hex", "")), member):
				return Result.failure("link:fuel-headquarters-range", "有成员不在该司令部的投送距离内")
		marker["headquartersId"] = hq_id
	else:
		# ① 直接抽同一站：所有成员都必须能拖到它。
		for raw_id: Variant in members:
			var member: Dictionary = units[str(raw_id)]
			if not network.can_draw(str(member.get("hex", "")), dump_hex, DRAW_MOBILITY):
				return Result.failure("link:fuel-formation-source", "该编队有成员拖不到这一站（须同源）")
	var next: Dictionary = dump.duplicate(true)
	next["tokens"] = int(dump.get("tokens", 0)) - amount
	dumps[source] = next
	game["dumps"] = dumps
	var units_store: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw_id: Variant in members:
		if not units_store.has(str(raw_id)) or not units_store[str(raw_id)] is Dictionary:
			continue
		var target: Dictionary = units_store[str(raw_id)]
		target["fueled"] = true
		target.erase("fueledPhase")
	markers.append(marker)
	game[FORMATION_MARKERS_KEY] = markers
	_log(game, "fuel-formation", {"side": side, "formation": label, "members": members,
		"tokens": amount, "source": source, "headquartersId": hq_id})
	return Result.success({"formation": label, "members": members, "tokens": amount,
		"source": source, "headquartersId": hq_id, "state": game})


static func _formation_markers(game: Dictionary) -> Array:
	var rows: Variant = game.get(FORMATION_MARKERS_KEY, [])
	if not rows is Array:
		return []
	var out: Array = []
	for raw: Variant in rows:
		if raw is Dictionary:
			out.append((raw as Dictionary).duplicate(true))
	return out


static func _formation_marker(markers: Array, side: String, formation: String) -> Dictionary:
	for raw: Variant in markers:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "")) == side and str(row.get("formation", "")) == formation:
			return row
	return {}


## §12.5c(A–B)：批量油持续到本方清理阶段末。带阶段戳的单枚油由 `fuel.gd::has_phase_fuel`
## 跨阶段自动失效，不清；这里只收回无戳的批量油与本期司令部标记。
static func release_bulk_fuel(game: Dictionary, side: String) -> void:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var released: Array = []
	for raw_id: Variant in units.keys():
		var row: Variant = units[raw_id]
		if not row is Dictionary:
			continue
		var unit: Dictionary = row
		if str(unit.get("side", "")) != side or unit.get("fueled") != true:
			continue
		if str(unit.get("fueledPhase", "")) != "":
			continue
		unit.erase("fueled")
		released.append(str(raw_id))
	var kept: Array = []
	for raw_marker: Variant in _hq_markers(game):
		var marker: Dictionary = raw_marker
		if str(marker.get("side", "")) == side:
			continue
		kept.append(marker)
	game[HQ_MARKERS_KEY] = kept
	var kept_formation: Array = []
	for raw_marker: Variant in _formation_markers(game):
		var marker: Dictionary = raw_marker
		if str(marker.get("side", "")) == side:
			continue
		kept_formation.append(marker)
	game[FORMATION_MARKERS_KEY] = kept_formation
	if not released.is_empty():
		_log(game, "bulk-fuel-release", {"side": side, "units": released})


static func _hq_markers(game: Dictionary) -> Array:
	var rows: Variant = game.get(HQ_MARKERS_KEY, [])
	if not rows is Array:
		return []
	var out: Array = []
	for raw: Variant in rows:
		if raw is Dictionary:
			out.append((raw as Dictionary).duplicate(true))
	return out


static func _marker_of(markers: Array, side: String, hq_id: String) -> Dictionary:
	for raw: Variant in markers:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("side", "")) == side and str(row.get("id", "")) == hq_id:
			return row
	return {}


## 付款枚举用的 action context：来源范围按「司令部所在格的直接拖取」判（§12.3a/§12.3c/§12.3d），
## 与单枚供油共用同一张 `can_draw`，不复制距判据。
static func _source_context(env: Dictionary, view: Dictionary, side: String,
		origin_hex: String) -> Dictionary:
	var network: Variant = env.get("network")
	return {
		"state": view,
		"actor": side,
		"canAct": func(unit: Dictionary) -> bool:
			return bool(unit.get("combat", false)) and str(unit.get("hex", "")) != "",
		"canUseSourceForUnit": func(_side: String, _unit_hex: String, source_hex: String,
				_unit: Dictionary) -> bool:
			return network.can_draw(origin_hex, source_hex, DRAW_MOBILITY),
	}


static func _dumps_of(game: Dictionary) -> Dictionary:
	if game.get("dumps") is Dictionary:
		return (game.get("dumps") as Dictionary).duplicate(true)
	# 旧档/旧快照没有 dumps 键时按盘面标记重建，避免只写 upsert 项丢其余 SP。
	var markers: Variant = game.get("markers", [])
	return Supplies.dumps(markers if markers is Array else [])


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
	# §19.0e：印面补给源符号（`supply_source`）与港口补给源是两类源，一次循环同时收齐印面那类。
	# 三库当前 `supply_source` 字段 0 命中（地图判读没录该符号），通路保留、如实为空。
	var printed_sources: Array = []
	for raw_hex: Variant in control.keys():
		if str(control[raw_hex]) != side:
			continue
		var owned := str(raw_hex)
		controlled.append(owned)
		var cell: Variant = hexes.get(owned)
		if not cell is Dictionary:
			continue
		var flag: Variant = (cell as Dictionary).get("supply_source", false)
		if flag == true or (flag is String and str(flag) == side):
			printed_sources.append(owned)
	var sources: Array = printed_sources
	for hex: String in MergedPorts.supply_source_hexes(game, side, {"zoc": zoc, "friendly": own_hexes}):
		if not sources.has(hex):
			sources.append(hex)
	## §12.6a①：地图边缘铁路格 + 专规点名格（#222 源表），按 §12.6b 剔除源格内的未抵消敌 ZOC。
	## ② 火车卸货格 = §13.3c 节点（城市格/本方在盘方面军 HQ 所在格，`MergedLogistics.detrainable_nodes`）
	##    由 L1 `connect_sources` 沿铁路派生；此前这里把「压铁路的格」都当可卸车格（`rails.hexes`），
	##    既把每个受控铁路格都变成源，又让 13.3h 的人控约束套到全部铁路格上。
	## ③ 延补队 links 由 `MergedLogistics.extender_links` 取在盘带 `extender` 事实的件（§12.7a–c）。
	## 边缘入场格是剧本给本方的入场区，按「初始归属不中立」的口径计入本方控制——
	## 否则 §13.3h 的「配置源若为可卸车格须本方控制」会把这些合法源全丢掉。
	var edge := MergedTrace.usable(
		MergedTrace.edge_sources(game, side, str(game.get("date", ""))), zoc)
	for raw_hex: Variant in (edge["kept"] as Array):
		var owned := str(raw_hex)
		if not controlled.has(owned):
			controlled.append(owned)
	sources = MergedTrace.merge_sources(sources, edge["kept"] as Array)
	var detrainable_nodes: Dictionary = MergedLogistics.detrainable_nodes(game, side)
	var board := SupplyBoard.board(graph, {
		"detrainable": func(hex: String) -> bool: return detrainable_nodes.has(hex),
		"railCanTrace": func(from: String, to: String) -> bool:
			return rails.edges.has(_pair(from, to)),
		## §12.6a/§13.3c：线网从源沿「公路或铁路」扩展，本层只回答该格边是不是路；
		## 铁路侧的「只能进出本方控制的可卸车格」（§13.3h）由 L1 另行把住。
		"roadCanTrace": func(from: String, to: String) -> bool:
			return rails.roads.has(_pair(from, to)),
		"traceCost": func(from: String, to: String, mobility: String) -> Variant:
			var work := str(work_by_hex.get(to, ""))
			return MergedTec.trace_step_cost(raw, tables, from, to, mobility,
				str(ground_by_work.get(work, DRAW_WEATHER)), {}),
	})
	var network := SupplyNetwork.new(board, {
		"controlled": controlled,
		"enemyCombat": enemy_combat,
		"unnegatedEnemyZoc": zoc,
		"headquarters": _headquarters(units, side),
		"extenders": MergedLogistics.extender_links(game, side),
		"sources": sources,
	})
	return {"network": network, "hexes": hexes, "sources": sources,
		"edgeSources": edge, "date": str(game.get("date", ""))}


## §13.1b / §12.5c-B：本方在盘面、非战略模式的司令部（形状同 `supply_network` 的 `_headquarters`）。
## 投送距离由 `merged_movement.gd::unit_view` 按面归一进 `headquarters.throwRange`；缺印值的
## 司令部不进场——宁缺不猜（合并快照里 4 个 HQ 没有 `dropRange`）。
static func _headquarters(units: Dictionary, side: String) -> Array:
	var rows: Array = []
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		if not Hq.can_throw(unit):
			continue
		var flag: Variant = unit.get("headquarters")
		if not flag is Dictionary:
			continue
		var range_v: Variant = (flag as Dictionary).get("throwRange")
		if not (range_v is float or range_v is int):
			continue
		rows.append({"id": str(raw_id), "hex": str(unit.get("hex", "")),
			"throwRange": float(range_v),
			"mobility": str((flag as Dictionary).get("mobility", "wheel"))})
	return rows


## 铁路/公路事实：哪些格压在铁路上（§13.3c 的 detrainable 判据只认这个印面事实）、
## 哪些格边是铁路（§13.3h 的铁路路径）、哪些格边印了公路（§12.6a 沿路扩网里不受 §13.3h 人控约束的那一路）。
## 合并库的边键是 `hex_a|hex_b`（不是 `a-b`），所以按行内字段取值，回退再拆键——
## 只按 `-` 拆会把整库边集读空，铁路网退化成「源格孤岛」。
static func _rail_sets(raw: Dictionary) -> Dictionary:
	var hexes := {}
	var edges := {}
	var roads := {}
	var rows: Dictionary = raw.get("edges", {}) if raw.get("edges") is Dictionary else {}
	for raw_key: Variant in rows.keys():
		var row: Variant = rows[raw_key]
		if not row is Dictionary:
			continue
		var cell: Dictionary = row
		var from := str(cell.get("hex_a", ""))
		var to := str(cell.get("hex_b", ""))
		if from == "" or to == "":
			var split := str(raw_key).split("|")
			if split.size() != 2:
				split = str(raw_key).split("-")
			if split.size() != 2:
				continue
			from = str(split[0])
			to = str(split[1])
		var rail: bool = cell.get("rail_present", false) == true
		var road_v: Variant = cell.get("road_present", false)
		var road: bool = road_v == true or (road_v is String and str(road_v) != "")
		if rail:
			hexes[from] = true
			hexes[to] = true
			edges[_pair(from, to)] = true
		## 只收**印了公路**的格边：铁路边单独由 `railCanTrace` + §13.3h 的「须本方控制的可卸车格」
		## 把住。若把纯铁路边也塞进这里，L1 `_grow_line_network` 的 `road_ok` 分支会绕开那道人控约束
		## 一路铺到敌后（封版库有 2451 条纯铁路边）。
		if road:
			roads[_pair(from, to)] = true
	return {"hexes": hexes, "edges": edges, "roads": roads}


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
	var dumps := _dumps_of(game)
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
