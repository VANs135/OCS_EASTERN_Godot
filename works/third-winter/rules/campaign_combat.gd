extends RefCounted

## 剧本 01 战斗阶段（OCS 2.2 F）：射击段的地面轰炸 + 地面战斗 + 收口进进击段。
## 对照 campaign-barrage.ts、campaign-combat.ts、campaign-combat-losses.ts 与 08 的七步状态机。
## 本版口径：
## - 轰炸只接地面火炮（定义 combatStats/moveStats.barrage），费用从单个具象堆直取；
## - 地面战斗沿用 08 的 CRT 掷骰（surprise→shift→combat），守方补给按有补给处理，
##   战斗选项（o）按 9.10a 可拆成"步损 + 撤退格"任意组合（未吃满部分折算撤退距离），
##   义务计算与进击资格一律委托通规 `combat_outcome`；撤退窗口已接（r 选项 → 9.12 撤退），
##   撤退距离、敌占格禁入、进敌方 ZOC 整堆 DG 与第二步 DG 的判定统一走通规 §9.12（SeriesRetreat）；
##   本文件只留盘面事实（哪格有原始 ZOC、谁在格内）与落位顺序；
## - 损失经 campaign_combat_losses 落账（4.6 折算、HQ VP/恢复掷骰）。

const Modes := preload("res://scripts/rules/series/modes.gd")
const Result := preload("res://scripts/core/result.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const SeriesOutcome := preload("res://scripts/rules/series/combat_outcome.gd")
const SeriesLossOrder := preload("res://scripts/rules/series/combat_loss_order.gd")
const SeriesRetreat := preload("res://scripts/rules/series/retreat.gd")
const CombatRolls := preload("res://works/third-winter/rules/combat_rolls.gd")
const CombatResult := preload("res://works/third-winter/rules/combat_result.gd")
const CombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")
const CampaignBridges := preload("res://works/third-winter/rules/campaign_bridges.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const CampaignFlak := preload("res://works/third-winter/rules/campaign_flak.gd")
const CampaignAirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const OpeningAlerts := preload("res://works/third-winter/rules/opening_alerts.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")
const CampaignLuftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const CampaignFortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignRailAuto := preload("res://works/third-winter/rules/campaign_rail_auto.gd")
const Losses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")
const AirMission := preload("res://scripts/rules/series/air_mission.gd")
const Air := preload("res://scripts/rules/series/air.gd")
const Reroll := preload("res://works/third-winter/rules/reroll.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignPayments := preload("res://works/third-winter/rules/campaign_payments.gd")
const CampaignExtenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const SeriesCombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const CampaignBridgehead := preload("res://works/third-winter/rules/campaign_bridgehead.gd")
const DefensiveBarrage := preload("res://works/third-winter/rules/campaign_defensive_barrage.gd")
const SpecialRules := preload("res://works/third-winter/rules/campaign_special_rules.gd")
const EventModifiers := preload("res://works/third-winter/rules/campaign_event_modifiers.gd")
const AxisAllies := preload("res://works/third-winter/rules/campaign_axis_allies.gd")
const CampaignAgs := preload("res://works/third-winter/rules/campaign_ags.gd")
const CampaignFrontHq := preload("res://works/third-winter/rules/campaign_front_hq.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")

const TYPE_SEGMENT := "complete-campaign-late-segment"
const TYPE_END := "complete-campaign-combat"
const TYPE_BARRAGE := "declare-campaign-barrage"
const TYPE_BARRAGE_TERRAIN := "choose-campaign-barrage-terrain"
const TYPE_BARRAGE_LOSS := "assign-campaign-barrage-loss"
const TYPE_DECLARE := "declare-campaign-combat"
const TYPE_DEFENSE_SUPPLY := "choose-campaign-defense-supply"
const TYPE_AIR_FLAK := "choose-campaign-air-flak-loss"
const TYPE_RESOLVE := "resolve-campaign-combat"
const TYPE_ADVANCE := "advance-campaign-combat"
const TYPE_EXPLOIT_END := "complete-campaign-exploitation"
const TYPE_CLEANUP_END := "complete-campaign-cleanup"
const TYPE_MOVE := "move-campaign-ground"
const TYPE_RELEASE := "release-campaign-reserve"
const TYPE_DEFENDER_OPTION := "settle-campaign-combat-defender"

const SEGMENTS := {
	"reaction": ["movement", "shooting"],
	"combat": ["shooting", "ground-combat"],
	"exploitation": ["movement", "shooting", "ground-combat"],
}
const BARRAGE_PHASES := ["reaction", "combat", "exploitation"]
# 14.7d／10.0e-C/E：低空扫射在移动环节进行；战斗阶段只有炮兵轰炸（10.0e-D）。
const HIP_SHOOT_PHASES := ["movement", "reaction", "exploitation"]
# TTW 2.2f：红色（装甲）与黄色（机械化）符号，用 combatClass 代理。
const TANK_BUSTER_SYMBOLS := ["armor", "mech"]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {},
		finish_game: Callable = Callable()) -> Dictionary:
	var kind := str(action.get("type", ""))
	match kind:
		TYPE_SEGMENT:
			return _complete_segment(state, actor, action)
		TYPE_END:
			return _complete_phase(state, actor)
		TYPE_BARRAGE:
			return _declare_barrage(state, actor, action, data)
		TYPE_BARRAGE_TERRAIN:
			return _barrage_terrain(state, actor, action, data)
		TYPE_BARRAGE_LOSS:
			return _barrage_loss(state, actor, action, data)
		TYPE_AIR_FLAK:
			return _choose_air_flak_loss(state, actor, action, data)
		TYPE_DECLARE:
			return _declare_combat(state, actor, action, data)
		TYPE_DEFENSE_SUPPLY:
			return _choose_defense_supply(state, actor, action, data)
		TYPE_RESOLVE:
			return _resolve_combat_result(state, actor, action, data)
		TYPE_ADVANCE:
			return _advance_combat(state, actor, action, data)
		TYPE_EXPLOIT_END:
			return _complete_exploitation(state, actor)
		TYPE_CLEANUP_END:
			return _complete_cleanup(state, actor, data, finish_game)
		TYPE_MOVE:
			return CampaignMovement.apply(state, actor, action, data, false)
		TYPE_RELEASE:
			return _release_exploit_reserve(state, actor, action)
		TYPE_DEFENDER_OPTION:
			return _resolve_combat_result(state, actor, action, data)
		_:
			return Result.failure("campaign_action_unavailable", "这项战斗阶段操作尚未迁移")


## OCS 5.7b：进击阶段也可释放本方预备，本阶段按全 MA 移动。
static func _release_exploit_reserve(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "exploitation" \
			or str(state.get("lateTurnSegment", "")) != "movement":
		return Result.failure("campaign_release_phase", "当前不是进击移动段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_release_wrong_side", "只有行动方可以释放本方预备")
	var unit_id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or not unit.has("reserve"):
		return Result.failure("campaign_release_reserve", "请选择本方的预备算子")
	if unit.get("disorganized", false) == true:
		return Result.failure("campaign_release_dg", "混乱算子不能释放预备")
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id].erase("reserve")
	next.opening.units[unit_id]["released"] = true
	return Result.success(next)


## 图表 p1：射击段结束进入地面战斗段；战斗阶段收口推进到进击。
static func _complete_segment(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if not SEGMENTS.has(phase):
		return Result.failure("campaign_segment_phase", "当前阶段没有战斗环节")
	if CampaignMovement.acting_side(cursor) != actor:
		return Result.failure("campaign_segment_wrong_side", "该方不能推进当前战斗环节")
	var segment := str(action.get("segment", ""))
	var sequence: Array = SEGMENTS[phase]
	var index := sequence.find(str(state.get("lateTurnSegment", ""))) + 1
	if index <= 0 or index >= sequence.size() or sequence[index] != segment:
		return Result.failure("campaign_segment_order", "战斗环节顺序不合法")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("campaign_segment_pending", "先结算待决的轰炸或战斗")
	var next: Dictionary = state.duplicate(true)
	next.lateTurnSegment = segment
	return Result.success(next)


static func _complete_phase(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "combat":
		return Result.failure("campaign_combat_closed", "当前不是战斗阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_combat_wrong_side", "只有行动方可以结束战斗阶段")
	if str(state.get("lateTurnSegment", "")) != "ground-combat":
		return Result.failure("campaign_combat_segment_open", "先结束射击段")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("campaign_combat_pending", "先结算待决的轰炸或战斗")
	var next: Dictionary = state.duplicate(true)
	# OCS 20.0d：战斗阶段末有同格可吸收的拆分单位时挂起吸收窗口。
	if CampaignBreakdown.open_window(next, actor):
		return Result.success(next)
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("barrageHistory")
	next["groundMovement"] = _origins_snapshot(next.get("opening", {}).get("units", {}))
	next.lateTurnSegment = "movement"
	next.cursor = PhaseOrder.advance_cursor(cursor, actor)
	return Result.success(next)


## 进击段收口：进击没有可移动单位时也可直接结束（exploit 标记尚未由战斗结果产生）。
static func _complete_exploitation(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "exploitation":
		return Result.failure("campaign_exploitation_closed", "当前不是进击阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_exploitation_wrong_side", "只有行动方可以结束进击阶段")
	if str(state.get("lateTurnSegment", "")) != "ground-combat":
		return Result.failure("campaign_exploitation_segment_open", "先进击射击/地面战斗段")
	if state.get("combat") != null or state.get("barrage") != null:
		return Result.failure("campaign_exploitation_pending", "先结算待决的轰炸或战斗")
	var next: Dictionary = state.duplicate(true)
	# OCS 20.0d：进击阶段末有同格可吸收的拆分单位时挂起吸收窗口。
	if CampaignBreakdown.open_window(next, actor):
		return Result.success(next)
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("barrageHistory")
	next.erase("groundMovement")
	next.erase("lateTurnSegment")
	next.cursor = PhaseOrder.advance_cursor(cursor, actor)
	return Result.success(next)


## 清整（OCS 13.8/12.5b）：解除 DG、清油料与阶段账本，然后换手或进下一回合。
static func _complete_cleanup(state: Dictionary, actor: String, data: Dictionary,
		finish_game: Callable) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "cleanup":
		return Result.failure("campaign_cleanup_closed", "当前不是清整阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_cleanup_wrong_side", "只有行动方可以结束清整阶段")
	var first := str(cursor.get("first", "soviet"))
	var phasing := str(cursor.get("phasing", first))
	var next: Dictionary = state.duplicate(true)
	# OCS 20.0d：清理阶段末有同格可吸收的拆分单位时挂起吸收窗口。
	if CampaignBreakdown.open_window(next, actor):
		return Result.success(next)
	# OCS 13.8/12.5b：只清理本方 DG、油料与进击标记；对方的标记留到其本方清理。
	for id: String in next.get("opening", {}).get("units", {}):
		var unit: Dictionary = next.opening.units[id]
		if str(unit.get("side", "")) != phasing:
			continue
		unit.erase("disorganized")
		unit.erase("fueled")
		unit.erase("fueledPhase")
		unit.erase("exploit")
		unit.erase("exploitRating")
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("barrageHistory")
	next.erase("groundMovement")
	next.erase("lateTurnSegment")
	next.erase("movementSegment")
	# TTW 1.2：苏军清理阶段自动换轨（>20 格、连苏军网、忽略 Kessel HQ 自给单位）。
	if phasing == "soviet":
		CampaignRailAuto.settle(next, data)
		CampaignExtenders.cleanup_special(next, phasing)
	if not finish_game.is_valid() and CampaignVictory.uses_campaign_points(data):
		CampaignVictory.settle_cleanup(next, actor, data)
		var sudden := CampaignVictory.sudden_death(CampaignVictory.score(next))
		if sudden != "":
			# TTW 5.0b 的 sudden death 只看当时分数；5.0a 的终局城市分只在第 63 回合正常收口结算。
			return Result.success(CampaignVictory.finish(next, sudden, "sudden-death"))
	var handoff := PhaseOrder.advance_cursor(cursor, actor)
	if not handoff.is_empty():
		# 第一玩家清理后交给第二玩家：从飞机整备开始，不跳增援与补给。
		next.cursor = handoff
	else:
		# 第二玩家清理后进回合末，下一回合重新从天气判定开始。
		# TTW 5.0：第 63 回合（1944-04-26）打完即按 VP 判定胜负。
		if int(next.get("turn", 1)) >= int(next.get("totalTurns", 63)):
			if finish_game.is_valid():
				return Result.success(finish_game.call(next, data))
			var reason := "turn-63" if int(next.get("totalTurns", 63)) == 63 else "scenario-end"
			return Result.success(CampaignVictory.finish_at_end(next, data, reason))
		next["turn"] = int(next.get("turn", 1)) + 1
		# 事件给的 KG 修正只作用于本回合。
		next.erase("kgReactionModifier")
		var when_value: Variant = next.get("when")
		if when_value is Dictionary:
			var date := str((when_value as Dictionary).get("date", ""))
			if date != "":
				next.when.date = _next_date(date, int(next.get("turn", 1)), data)
		next.erase("weather")
		next.cursor = {"first": first, "phasing": first, "phase": "pre-turn", "segment": "weather"}
	return Result.success(next)


# ── 地面轰炸（OCS 10.0） ──────────────────────────────────────────

static func movement_barrage_open(state: Dictionary, data: Dictionary) -> bool:
	# TTW 3.4 / OCS SOP：每次移动阶段末尾都有空/海军射击环节；仅数据包显式关闭时才跳过。
	return data.get("setup", {}).get("movementBarrage", true) != false \
		and state.get("cursor", {}).get("phase") == "movement" and state.get("movementSegment") == "barrage"


static func _barrage_segment_open(state: Dictionary, data: Dictionary) -> bool:
	if movement_barrage_open(state, data):
		return true
	return state.get("cursor", {}).get("phase") in BARRAGE_PHASES and state.get("lateTurnSegment") == "shooting"


## 剧本指定空援按回合上限放行；具体在哪个环节执行由调用处的环节门禁判定。
static func air_barrage_available(state: Dictionary, data: Dictionary, actor: String) -> bool:
	if str(state.get("cursor", {}).get("phase", "")) == "combat":
		return false
	var windows: Dictionary = data.get("setup", {}).get("airSupportThroughTurn", {})
	if windows.is_empty():
		return true
	return int(state.get("turn", 1)) <= int(windows.get(actor, 0))


## 14.7d-A：低空扫射不计入每格每阶段一次的轰炸限制，所以它不能等移动段关掉再去射击段，
## 而是在移动段就地打。01–07 的战役入口据此把移动段的这批命令交给轰炸模块。
static func hip_shoot_route_open(state: Dictionary, action: Dictionary) -> bool:
	var kind := str(action.get("type", ""))
	if not [TYPE_BARRAGE, TYPE_BARRAGE_TERRAIN, TYPE_BARRAGE_LOSS, TYPE_AIR_FLAK].has(kind):
		return false
	if str(state.get("cursor", {}).get("phase", "")) != "movement":
		return false
	if str(state.get("movementSegment", "")) != "movement":
		return false
	if action.get("hipShoot", false) == true:
		return true
	# 宣告之后的选地形、分损失、防空损失都不再带 hipShoot 字段，看账本上的这一笔。
	var barrage: Variant = state.get("barrage")
	if barrage is Dictionary and (barrage as Dictionary).get("hipShoot") == true:
		return true
	var flak: Variant = state.get("airFlak")
	return flak is Dictionary and (flak as Dictionary).get("hipShoot") == true


## 14.7d：低空扫射在移动环节进行；10.0e-D 仍禁止空军在战斗阶段轰炸。
static func air_hip_shoot_available(state: Dictionary, data: Dictionary, actor: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != actor:
		return false
	if not str(cursor.get("phase", "")) in HIP_SHOOT_PHASES:
		return false
	if movement_segment(state) != "movement":
		return false
	var windows: Dictionary = data.get("setup", {}).get("airSupportThroughTurn", {})
	if windows.is_empty():
		return true
	return int(state.get("turn", 1)) <= int(windows.get(actor, 0))


## 当前阶段所处的“环节”：移动阶段的环节记在 movementSegment，其它阶段记在 lateTurnSegment。
static func movement_segment(state: Dictionary) -> String:
	if str(state.get("cursor", {}).get("phase", "")) == "movement":
		return str(state.get("movementSegment", ""))
	return str(state.get("lateTurnSegment", ""))


static func off_map_air_support(data: Dictionary, location: Dictionary) -> bool:
	return location.get("kind") == "off-map-air" \
		and not (data.get("setup", {}).get("airSupportThroughTurn", {}) as Dictionary).is_empty()


static func _declare_barrage(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if action.get("aircraft") is Array and not (action.get("aircraft") as Array).is_empty():
		# 14.7a：空军不能与火炮/舰炮合并成一次轰炸。
		if action.get("batteries") is Array and not (action.get("batteries") as Array).is_empty():
			return Result.failure("barrage_mix", "空军轰炸不能与火炮合并")
		return _declare_air_barrage(state, actor, action, data)
	var cursor: Dictionary = state.get("cursor", {})
	var front_volley := FrontBarrage.window_open(state, actor)
	# OCS 10.0a / SOP：普通地面炮兵的轰击只在射击段（战斗/反应/进击）进行；
	# 移动阶段末的空/海军射击段只开放空军轰炸（14.7）和 TTW 3.4 苏军方面军标记合射。
	if not front_volley and (not (cursor.get("phase") in BARRAGE_PHASES) \
			or CampaignMovement.acting_side(cursor) != actor):
		return Result.failure("barrage_phase", "当前阶段不能轰炸")
	if not front_volley and not _barrage_segment_open(state, data):
		return Result.failure("barrage_segment", "轰炸只在射击段进行")
	if front_volley and FrontBarrage.active(state).is_empty():
		return Result.failure("front_barrage_marker", "先在目标格放置就绪的方面军炮兵标记")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("barrage_pending", "先结算当前轰炸")
	var target := str(action.get("target", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defender := _opponent(actor)
	var defenders := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == defender and unit.get("combat") == true and str(unit.get("hex", "")) == target:
			defenders.append(id)
	if target == "" or defenders.is_empty():
		return Result.failure("barrage_target", "目标格没有敌方战斗单位")
	if _phase_barraged(state, target):
		return Result.failure("barrage_target_used", "该格本阶段已经轰炸过")
	var raw_batteries: Variant = action.get("batteries")
	if not raw_batteries is Array or (raw_batteries as Array).is_empty():
		return Result.failure("barrage_battery", "至少选择一门火炮")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	# OCS 10.0b：无合格观察员不是禁止，而是轰炸表 -3 列。
	var spotter := _has_spotter(state, actor, target, neighbors)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var batteries := []
	var origins := []
	var seen := {}
	var volley := 0.0
	for raw: Variant in raw_batteries:
		if not raw is Dictionary:
			return Result.failure("barrage_battery", "火炮格式不正确")
		var battery: Dictionary = raw
		var unit_id := str(battery.get("unitId", ""))
		if unit_id == "" or seen.has(unit_id):
			return Result.failure("barrage_battery", "火炮不能重复或为空")
		seen[unit_id] = true
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor or unit.get("combat") != true:
			return Result.failure("barrage_battery", "火炮必须是本方地面单位：%s" % unit_id)
		# TTW 3.3d-B：Regrouping 方面军的单位不得发起轰炸。
		if CampaignPosture.barrage_blocked(state, data, unit):
			return Result.failure("barrage_posture", "守势方面军的单位不能轰炸：%s" % unit_id)
		# OCS 5.7：预备单位未释放前不能轰炸；7.0a：反应阶段只有已释放预备中的炮兵。
		if unit.has("reserve"):
			return Result.failure("barrage_reserve", "预备单位不能轰炸：%s" % unit_id)
		# TTW SR 1.6b：铁路炮兵只能在战斗面轰炸（普通炮兵在移动面也可轰炸）。
		var railway_error := SpecialRules.railway_gun_barrage_error(unit, definitions)
		if railway_error != "":
			return Result.failure("barrage_rail_arty_mode", "铁路炮兵只能在战斗模式下轰炸：%s" % unit_id)
		var abilities_value: Variant = unit.get("abilities", [])
		if abilities_value is Array and (abilities_value as Array).has("railway_gun") \
				and str(unit.get("mode", "combat")) != "combat":
			return Result.failure("barrage_rail_arty_mode", "铁路炮兵只能在战斗模式下轰炸：%s" % unit_id)
		if front_volley and (str(unit.get("mode", "combat")) != "combat" or unit.get("disorganized") == true \
				or unit.get("exploit") == true):
			return Result.failure("front_barrage_mode", "免费轰炸要求火炮处于战斗模式：%s" % unit_id)
		if str(cursor.get("phase", "")) == "reaction" and unit.get("released", false) != true:
			return Result.failure("barrage_reaction", "反应阶段只有已释放预备中的炮兵可以轰炸：%s" % unit_id)
		var face := _face_stats(unit, definitions)
		var raw_strength: Variant = face.get("barrage")
		if not (raw_strength is int or raw_strength is float):
			return Result.failure("barrage_battery", "该单位没有轰炸值：%s" % unit_id)
		var strength := float(raw_strength)
		var printed_range := int(face.get("range", -1))
		var hex := str(unit.get("hex", ""))
		if strength < 1 or printed_range < 0 or Modes.is_strategic(unit):
			return Result.failure("barrage_battery", "该单位当前不能轰炸：%s" % unit_id)
		if hex == "" or _distance(neighbors, hex, target, printed_range) > printed_range:
			return Result.failure("barrage_range", "目标超出射程：%s" % unit_id)
		var printed_re := maxi(1, int(unit.get("printedRe", 1)))
		var independent := str(unit.get("side", "")) == "soviet" and printed_re > 1
		var used := _used_re(state, unit_id)
		var available := (int(unit.get("printedSteps", 1)) - int(unit.get("stepsLost", 0))) if independent else 1
		available -= used
		var firing := int(battery.get("re", available))
		if firing < 1 or firing > available:
			return Result.failure("barrage_re", "可用发射 RE 不足：%s" % unit_id)
		# HR-7 可选：非独立炮兵可只打部分轰炸值，列位与补给费随实打因子下降。
		var raw_factors: Variant = battery.get("factors")
		if raw_factors != null:
			if SeriesRules.options(data).get("artilleryFactors", false) != true:
				return Result.failure("barrage_factors", "未启用 HR-7，炮兵必须打满全部轰炸值")
			if independent:
				return Result.failure("barrage_factors", "独立 RE 炮兵按 RE 选择发射量，不再另选因子")
			if not (raw_factors is int or raw_factors is float) or int(raw_factors) < 1 \
					or int(raw_factors) > roundi(strength):
				return Result.failure("barrage_factors", "选择 1 到印刷轰炸值之间的因子：%s" % unit_id)
			volley += float(int(raw_factors)) * float(firing)
			batteries.append({"unitId": unit_id, "re": firing, "factors": int(raw_factors)})
			origins.append(hex)
			continue
		volley += strength * float(firing) / float(printed_re if independent else 1)
		batteries.append({"unitId": unit_id, "re": firing})
		origins.append(hex)
	var positions: Array = []
	if front_volley:
		var area := FrontBarrage.check_volley(state, data, target, origins)
		if not area.ok:
			return area
		positions = area.value
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var column := _barrage_column(table, roundi(volley))
	if column < 0:
		return Result.failure("barrage_column", "轰炸强度越界")
	var base_cost := 0 if front_volley else int((table.get("costs", []) as Array)[column])
	var price: Dictionary = data.get("setup", {}).get("artillerySupplyCost", {}).get(actor, {})
	var cost := SeriesArtillery.supply_cost(base_cost, float(price.get("factor", 1.0)), int(price.get("minimum", 0)))
	# TTW 1.9：事件给的轰炸费用折扣，按次数消费。
	var turn_now := int(state.get("turn", 1))
	var discount := EventModifiers.barrage_cost_discount(state, actor, turn_now)
	var used_campaign: Dictionary = state.get("campaign", {})
	var discount_used := int(used_campaign.get("barrageDiscountUsed", 0)) \
		if int(used_campaign.get("barrageDiscountUsedTurn", -1)) == turn_now else 0
	var discount_applied := false
	if not front_volley and discount_used < int(discount.get("count", 0)):
		cost = maxi(0, cost + int(discount.get("delta", 0)))
		discount_applied = true
	var next: Dictionary = state.duplicate(true)
	if front_volley:
		FrontBarrage.record_volley(next, target, positions)
	else:
		var paid := _pay_barrage(next, actor, action, data, batteries, cost)
		if not paid.ok:
			return paid
	var hedgehog := 0
	for marker: Dictionary in state.get("opening", {}).get("hedgehogs", []):
		if marker.get("hex") == target:
			hedgehog = int(marker.get("level", 0))
			break
	next["barrage"] = {"target": target, "defender": defender, "batteries": batteries,
		"strength": volley, "initialColumn": column, "cost": cost, "hedgehog": hedgehog}
	if front_volley:
		next.barrage["kind"] = "front"
	if discount_applied:
		var discount_campaign: Dictionary = next.get("campaign", {})
		discount_campaign["barrageDiscountUsedTurn"] = turn_now
		discount_campaign["barrageDiscountUsed"] = discount_used + 1
		next["campaign"] = discount_campaign
	return Result.success(next)


static func _pay_barrage(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary, batteries: Array, cost: int) -> Dictionary:
	var supply: Variant = action.get("supply")
	if not supply is Dictionary:
		return Result.failure("barrage_supply", "轰炸必须支付初始列费用")
	var source: Dictionary = (supply as Dictionary).get("source", {})
	var dump_hex := str(source.get("hex", ""))
	if str(source.get("kind", "")) != "dump" or dump_hex == "":
		return Result.failure("barrage_supply", "本版只支持从具象补给站直取轰炸费用")
	var network := CampaignSupply.network_for(state, data, actor)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for battery: Dictionary in batteries:
		var unit: Dictionary = units[str(battery.unitId)]
		var mobility := str(unit.get("mobility", "leg"))
		if not network.can_use_dump(str(unit.get("hex", "")), dump_hex, mobility, str(battery.unitId)):
			return Result.failure("barrage_supply", "有火炮 trace 不到该补给站")
	if not CampaignSupply.debit_dump(state, actor, dump_hex, cost):
		return Result.failure("barrage_supply", "补给站不足以支付 %d T" % cost)
	return Result.success(state)


## TTW 天气表（1.8）Flight Condition Notes 原文：
## "Limited: Air missions are allowed only in the Player's Movement Phase. No Hip Shoots are
## possible. Air Refits allowed normally." / "No Flight: No air missions allowed in any phases."
## 通规 14.1f 同口径：天气把任务限制在某些阶段，有时根本不允飞行。
## 整备（refit）不在空军任务宣告处判：受限飞行明文允许整备，14.1f 也保留整备。
static func air_weather_error(state: Dictionary, hip_shoot: bool) -> String:
	var flight := _flight_weather(state)
	if flight == "none":
		return "天气不允许飞行"
	if flight != "limited":
		return ""
	var phase := str(state.get("cursor", {}).get("phase", ""))
	if hip_shoot or phase != "movement":
		return "受限飞行只准在本方移动阶段出任务，不能低空扫射"
	return ""


static func _flight_weather(state: Dictionary) -> String:
	var weather: Variant = state.get("weather")
	if weather is Dictionary and (weather as Dictionary).has("flight"):
		return str((weather as Dictionary).get("flight", ""))
	var turn: Variant = state.get("turn")
	if turn is Dictionary:
		var nested: Variant = (turn as Dictionary).get("weather")
		if nested is Dictionary:
			return str((nested as Dictionary).get("flight", ""))
	return ""


## OCS 10.2/14.7：空军轰炸与地面火炮同表，无补给费用，最多四架；
## 结算后飞机立即转为 Inactive（本版不做 Flak/拦截与返航移动）。
static func _declare_air_barrage(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var hip_shoot: bool = action.get("hipShoot", false) == true
	# 10.0e-D：战斗阶段只有炮兵可以轰炸（低空扫射同样不在战斗阶段进行）。
	if str(cursor.get("phase", "")) == "combat":
		return Result.failure("barrage_air_phase", "战斗阶段只有炮兵可以轰炸")
	if hip_shoot:
		# 14.7d：低空扫射在移动环节进行，不看轰炸环节，也不占每格每阶段一次。
		if not air_hip_shoot_available(state, data, actor):
			return Result.failure("barrage_hip_shoot_segment", "低空扫射只在移动环节进行")
	elif not (cursor.get("phase") in BARRAGE_PHASES or movement_barrage_open(state, data)) \
			or CampaignMovement.acting_side(cursor) != actor or not air_barrage_available(state, data, actor):
		return Result.failure("barrage_phase", "当前阶段或回合不能出动空中支援")
	elif not _barrage_segment_open(state, data):
		return Result.failure("barrage_segment", "轰炸只在射击段进行")
	var weather_error := air_weather_error(state, hip_shoot)
	if weather_error != "":
		return Result.failure("barrage_weather", weather_error)
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("barrage_pending", "先结算当前轰炸")
	var target := str(action.get("target", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defender := _opponent(actor)
	var defenders := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == defender and unit.get("combat") == true and str(unit.get("hex", "")) == target:
			defenders.append(id)
	if target == "" or defenders.is_empty():
		return Result.failure("barrage_target", "目标格没有敌方战斗单位")
	if not hip_shoot and _phase_barraged(state, target):
		return Result.failure("barrage_target_used", "该格本阶段已经轰炸过")
	var raw_air: Array = action.get("aircraft")
	if hip_shoot and raw_air.size() != 1:
		return Result.failure("barrage_hip_shoot_single", "低空扫射只能由单独一架飞机执行")
	if raw_air.size() > 4:
		return Result.failure("barrage_aircraft", "单次空军轰炸最多四架飞机")
	var pieces := _piece_index(state)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var ids := []
	var strength := 0.0
	var short_range := true
	var box_checked := false
	for raw: Variant in raw_air:
		var piece_id := _battery_id(raw)
		if piece_id == "" or ids.has(piece_id):
			return Result.failure("barrage_aircraft", "飞机名单重复或为空")
		var piece: Dictionary = pieces.get(piece_id, {})
		if piece.is_empty() or str(piece.get("kind", "")) != "aircraft" \
				or str(piece.get("side", "")) != actor or piece.get("active") != true:
			return Result.failure("barrage_aircraft", "只有本方现役飞机可以轰炸：%s" % piece_id)
		# 10.0e-B：一架飞机每阶段只能轰炸一次。
		if _used_aircraft(state, piece_id):
			return Result.failure("barrage_aircraft", "该飞机本阶段已经轰炸过：%s" % piece_id)
		# 2.2a：只有 Ju.87 与 Hs.129 能执行低空扫射。
		if hip_shoot and not SpecialRules.can_hip_shoot(piece, definitions):
			return Result.failure("barrage_hip_shoot_aircraft", "该机型不能低空扫射：%s" % piece_id)
		var location: Variant = piece.get("location")
		# 06 p.43：苏军两个离图 3 级基地。盒位与 1.3 罗马尼亚盒同为 off-map-air，
		# 用 `box:east` 区分，先判 06 再判 1.3，免得苏联飞机被当成轴心盒。
		var east_plane := CampaignOffmapAir.usable(location, actor, data)
		var box_plane := RumaniaAirBox.is_box(location) \
			and RumaniaAirBox.configured(data) and not east_plane
		if not location is Dictionary or (location.get("kind") != "hex" and not box_plane \
				and not east_plane and not off_map_air_support(data, location)):
			return Result.failure("barrage_aircraft", "该飞机不在可用基地：%s" % piece_id)
		var base_hex := str((location as Dictionary).get("hex", ""))
		var factor := _aircraft_bombing(piece, definitions)
		var range := _aircraft_range(piece, definitions)
		if factor <= 0:
			return Result.failure("barrage_aircraft", "该飞机没有轰炸值：%s" % piece_id)
		if RumaniaAirBox.is_box(location) and RumaniaAirBox.configured(data):
			# TTW 1.3：盒内不超过四架现役；任务格限罗马尼亚境内，航程按盒到西缘 10 格起算。
			if not box_checked:
				var capacity := RumaniaAirBox.capacity_error(state, actor)
				if capacity != "":
					return Result.failure(capacity, RumaniaAirBox.error_message(capacity))
				box_checked = true
			var box_error := RumaniaAirBox.mission_error(target, range, data)
			if box_error != "":
				return Result.failure(box_error, RumaniaAirBox.error_message(box_error))
			if not RumaniaAirBox.short_range(target, data):
				short_range = false
		elif east_plane:
			# 06 p.43：两处离图基地距 C 图东缘 10 格，航程从那里起算。
			var east_error := CampaignOffmapAir.range_error(target, range, data)
			if east_error != "":
				return Result.failure(east_error, "目标超出飞机航程：%s" % piece_id)
			if not CampaignOffmapAir.short_range(target, data):
				short_range = false
		elif off_map_air_support(data, location):
			short_range = false
		else:
			if base_hex == "" or _distance(neighbors, base_hex, target, range) > range:
				return Result.failure("barrage_range", "目标超出飞机航程：%s" % piece_id)
			if _distance(neighbors, base_hex, target, 10) > 10:
				short_range = false
		strength += factor
		ids.append(piece_id)
	# 14.4a：轰炸任务恒受防空；命中按 14.4f 损失表选机，减损的飞机用减值继续任务。
	# TTW 2.2f：反坦克机只能炸含黄/红符号的格，结算时 +1 DRM 且低结果按 1 计。
	var tank_buster := false
	var tank_buster_definition := ""
	for piece_id: String in ids:
		var piece: Dictionary = pieces.get(piece_id, {})
		if SpecialRules.is_tank_buster(piece, definitions):
			tank_buster = true
			tank_buster_definition = str(piece.get("definition", ""))
	if tank_buster and not SpecialRules.tank_buster_target_ok(state, target, defender):
		return Result.failure("barrage_tank_buster_target", "反坦克空袭只能轰炸含黄色/红色符号单位的目标格")
	# 2.2f-A：反坦克机“Require a spotter”；14.7d-C：低空扫射同样需要正确的观察员。
	# 与 10.0b 的普通轰炸不同，后者无观察员只是 -3 列。
	if (tank_buster or hip_shoot) and not _has_spotter(state, actor, target, neighbors):
		if hip_shoot:
			return Result.failure("barrage_hip_shoot_spotter", "低空扫射必须有合格观察员（相邻本方战斗单位）")
		return Result.failure("barrage_tank_buster_spotter", "反坦克空袭必须有合格观察员（相邻本方战斗单位）")
	# TTW 3.2a–3.2d：苏军不得贴地射击；任务格距 HQ ≤15；不同 Air Army 不得混编；
	# Regrouping 方面军的飞机不得执行 Barrage 表任务。
	var mission_error := CampaignAirMission.mission_error(state, data, actor, target, ids,
		action.get("hipShoot", false) == true)
	if mission_error != "":
		return Result.failure(mission_error, _air_mission_message(mission_error))
	if tank_buster:
		# TTW 2.2f：同任务的其他飞机不得再加轰炸值，只有反坦克机的轰炸值参与结算。
		strength = 0.0
		for piece_id: String in ids:
			var piece: Dictionary = pieces.get(piece_id, {})
			if SpecialRules.is_tank_buster(piece, definitions):
				strength += _aircraft_bombing(piece, definitions)
	var plan := {"target": target, "defender": defender, "aircraft": ids, "shortRange": short_range,
		"tankBuster": tank_buster, "tankBusterDefinition": tank_buster_definition,
		"hipShoot": hip_shoot}
	var flak := _air_barrage_flak(state, data, actor, defender, target, ids)
	if not flak.ok:
		return flak
	if flak.value.has("pending"):
		var waiting: Dictionary = (flak.value.state as Dictionary).duplicate(true)
		var pending: Dictionary = (flak.value.pending as Dictionary).duplicate(true)
		pending["shortRange"] = short_range
		pending["tankBuster"] = tank_buster
		pending["tankBusterDefinition"] = tank_buster_definition
		pending["hipShoot"] = hip_shoot
		waiting["airFlak"] = pending
		return Result.success(waiting)
	return _finish_air_barrage(flak.value.state, plan, data)


## 14.4b：飞机数 ≥3、目标格有敌方 HQ、目标格空军基地等级，加 TTW 1.6a 的高射炮印值。
static func _air_flak_site_modifier(state: Dictionary, data: Dictionary, target: String, defender: String) -> int:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var has_hq := false
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == defender and str(unit.get("hex", "")) == target \
				and str(unit.get("kind", "")) != "luftflotte-hq" and unit.get("headquarters") != null:
			has_hq = true
			break
	var level := 0
	var bases: Array = []
	var opening: Variant = state.get("opening")
	if opening is Dictionary and (opening as Dictionary).get("airBases") is Array:
		bases = (opening as Dictionary).get("airBases", [])
	elif state.get("airBases") is Array:
		bases = state.get("airBases", [])
	for base: Dictionary in bases:
		if str(base.get("hex", "")) == target:
			level = int(base.get("level", 0))
			break
	return (1 if has_hq else 0) + level + CampaignFlak.value_at(state, data, target, defender)


static func _air_barrage_flak(state: Dictionary, data: Dictionary, actor: String, defender: String,
		target: String, ids: Array) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var pieces := _piece_index(state)
	var ratings := []
	for id: String in ids:
		ratings.append(_aircraft_bombing(pieces.get(id, {}), definitions))
	var modifier := (1 if ids.size() >= 3 else 0) + _air_flak_site_modifier(state, data, target, defender)
	var probe: Variant = data.get("_reroll_probe")
	var draws := Reroll.roll(probe, state.get("rng", {}), {"kind": "flak", "hex": target}, 2)
	if not draws.ok:
		return draws
	var dice: Array = draws.value.value.faces
	var rolled: Dictionary = state.duplicate(true)
	rolled["rng"] = draws.value.rng
	var flak := {"dice": [int(dice[0]), int(dice[1])], "modifier": modifier}
	if not AirMission.flak_hits(dice, modifier):
		return Result.success({"state": rolled, "flak": flak})
	var loss := Reroll.roll(probe, rolled.get("rng", {}), {"kind": "flak-loss", "hex": target}, 1)
	if not loss.ok:
		return loss
	var die := int(loss.value.value.faces[0])
	flak["lossDie"] = die
	# TTW 2.2f(D)：任务中有反坦克机时，防空损失只能在反坦克机之间按损失表选，
	# 护航机不承担。候选必须先按反坦克机取集合，不能在全体候选上事后过滤
	# （事后过滤会被护航机的评级挑走，剩下空集合就卡死待决）。
	var tank_ids := []
	for id: String in ids:
		if SpecialRules.is_tank_buster(pieces.get(id, {}), definitions):
			tank_ids.append(id)
	var pool_ids: Array = tank_ids if not tank_ids.is_empty() else ids
	var pool_ratings: Array = ratings
	if not tank_ids.is_empty():
		pool_ratings = []
		for id: String in tank_ids:
			pool_ratings.append(_aircraft_bombing(pieces.get(id, {}), definitions))
	var candidates := []
	for index: int in Air.flak_loss_candidates(pool_ratings, die):
		candidates.append(str(pool_ids[index]))
	var with_rng: Dictionary = rolled.duplicate(true)
	with_rng["rng"] = loss.value.rng
	if candidates.size() == 1:
		return Result.success({"state": _apply_air_flak_loss(with_rng, str(candidates[0])), "flak": flak})
	return Result.success({"state": with_rng, "pending": {"target": target, "aircraft": ids,
		"candidates": candidates, "flak": flak, "side": actor}})


## 14.4f：未减损的飞机翻减损面；已减损的飞机击落进 Dead Pile。
static func _apply_air_flak_loss(state: Dictionary, id: String) -> Dictionary:
	var pieces := []
	for piece: Dictionary in (state.get("opening", {}).get("pieces", []) as Array):
		if str(piece.get("id", "")) != id:
			pieces.append(piece)
			continue
		var hit: Dictionary = piece.duplicate(true)
		if AirMission.flak_loss_is_destroyed(piece.get("reduced") == true):
			hit["location"] = {"kind": "dead-pile"}
			hit["active"] = false
		else:
			hit["reduced"] = true
		pieces.append(hit)
	state.opening["pieces"] = pieces
	return state


static func _choose_air_flak_loss(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var pending: Variant = state.get("airFlak")
	if not pending is Dictionary:
		return Result.failure("air_flak_missing", "当前没有待选的防空损失")
	var current: Dictionary = pending
	if str(current.get("side", "")) != actor:
		return Result.failure("air_flak_side", "只有任务方选择防空损失")
	var id := str(action.get("unitId", action.get("aircraft", "")))
	if not (current.get("candidates", []) as Array).has(id):
		return Result.failure("air_flak_candidate", "只能在本任务表中选一架飞机")
	var next: Dictionary = state.duplicate(true)
	next.erase("airFlak")
	var plan := {"target": str(current.get("target", "")),
		"defender": _opponent(actor),
		"aircraft": (current.get("aircraft", []) as Array).duplicate(),
		"shortRange": current.get("shortRange") == true,
		"tankBuster": current.get("tankBuster", false) == true,
		"tankBusterDefinition": str(current.get("tankBusterDefinition", ""))}
	next = _apply_air_flak_loss(next, id)
	return _finish_air_barrage(next, plan, data)


static func _finish_air_barrage(state: Dictionary, plan: Dictionary, data: Dictionary) -> Dictionary:
	var target := str(plan.get("target", ""))
	var defender := str(plan.get("defender", ""))
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var pieces := _piece_index(state)
	var ids := []
	var strength := 0.0
	var tank_buster: bool = plan.get("tankBuster", false) == true
	for raw: Variant in plan.get("aircraft", []):
		var piece_id := str(raw)
		var piece: Dictionary = pieces.get(piece_id, {})
		if piece.is_empty() or str((piece.get("location", {}) as Dictionary).get("kind", "")) == "dead-pile":
			continue
		var factor := _aircraft_bombing(piece, definitions)
		if factor <= 0:
			continue
		ids.append(piece_id)
		# TTW 2.2f：反坦克机任务中，其他飞机不得把轰炸值加入结算。
		if tank_buster and not SpecialRules.is_tank_buster(piece, definitions):
			continue
		strength += factor
	if strength < 1:
		# 全部损失或没有轰炸值：任务作废，不产生轰炸。
		return Result.success(state)
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var column := _barrage_column(table, roundi(strength))
	if column < 0:
		return Result.failure("barrage_column", "轰炸强度越界")
	var next: Dictionary = state.duplicate(true)
	next["barrage"] = {"target": target, "defender": defender, "batteries": [],
		"aircraft": ids, "strength": strength, "initialColumn": column, "cost": 0,
		"hedgehog": 0, "kind": "air", "shortRange": plan.get("shortRange") == true,
		"tankBuster": plan.get("tankBuster", false) == true,
		"tankBusterDefinition": str(plan.get("tankBusterDefinition", "")),
		"hipShoot": plan.get("hipShoot", false) == true,
		"flakDrm": CampaignFlak.value_at(state, data, target, defender)}
	return Result.success(next)


static func _battery_id(raw: Variant) -> String:
	if raw is Dictionary:
		return str((raw as Dictionary).get("unitId", (raw as Dictionary).get("id", "")))
	return str(raw)


static func _piece_index(state: Dictionary) -> Dictionary:
	var index := {}
	for raw: Variant in state.get("opening", {}).get("pieces", []):
		if raw is Dictionary:
			index[str((raw as Dictionary).get("id", ""))] = raw
	return index


## 飞机受损后翻到减损面：取 moveStats 的轰炸值。
static func _aircraft_bombing(piece: Dictionary, definitions: Dictionary) -> float:
	var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
	var key := "moveStats" if piece.get("reduced") == true else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	if not stats is Dictionary:
		return 0.0
	var value: Variant = (stats as Dictionary).get("bombing")
	return float(value) if value is int or value is float else 0.0


static func _aircraft_range(piece: Dictionary, definitions: Dictionary) -> int:
	var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
	var stats: Variant = definition.get("combatStats")
	if not stats is Dictionary:
		return 0
	var value: Variant = (stats as Dictionary).get("range")
	return int(value) if value is int or value is float else 0


static func _barrage_terrain(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var barrage: Variant = state.get("barrage")
	if not barrage is Dictionary:
		return Result.failure("barrage_missing", "当前没有待结算的轰炸")
	var current: Dictionary = barrage
	if str(current.get("defender", "")) != actor or current.has("roll"):
		return Result.failure("barrage_terrain_order", "只有被轰炸方选择地形")
	var target := str(current.get("target", ""))
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(target, [])
	var terrain := str(action.get("terrain", ""))
	if not terrains.has(terrain):
		return Result.failure("barrage_terrain", "该格没有此地形：%s" % terrain)
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defender := str(current.get("defender", ""))
	var defenders := []
	var re_total := 0.0
	var formations := {}
	var strategic_target := false
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != defender or unit.get("combat") != true or str(unit.get("hex", "")) != target:
			continue
		defenders.append(id)
		if Modes.is_strategic(unit):
			strategic_target = true
		var re := float(unit.get("currentRe", unit.get("printedRe", 1)))
		var formation := str(unit.get("formation", ""))
		if formation == "":
			## R-10：只有单个多步单位封顶 3 RE，其他独立单位按实际 RE。
			if int(unit.get("printedSteps", 0)) > 1:
				re_total += minf(re, 3.0)
			else:
				re_total += re
		else:
			formations[formation] = float(formations.get(formation, 0.0)) + re
	for formation: String in formations:
		re_total += minf(float(formations[formation]), 3.0)
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var spotter := _has_spotter(state, _opponent(defender), target, neighbors)
	var shifts := _barrage_shifts(re_total, terrain, int(current.get("hedgehog", 0)), spotter)
	# OCS v4.3 轰炸表：目标格任一单位处于战略模式即右移三列。
	if strategic_target:
		shifts += 3
	# 14.7c/10.2b：全部飞机都在起飞基地 10 格内时额外右移一列。
	if bool(current.get("shortRange", false)):
		shifts += 1
	var rolls := CombatRolls.new(state.get("rng", {}), {})
	var dice := rolls.two({"kind": "barrage"})
	if rolls.failed():
		return rolls.error
	if dice.size() != 2:
		return Result.failure("barrage_dice", "轰炸须掷两骰")
	var tank_buster := bool(current.get("tankBuster", false))
	var adjusted := clampi(int(dice[0]) + int(dice[1]) + (1 if tank_buster else 0), 2, 12)
	var column := clampi(int(current.get("initialColumn", 0)) + shifts, 0,
		(table.get("columns", []) as Array).size() - 1)
	var code := _cell(table, adjusted - 2, column)
	var half_die := 0
	if code == "1/2" or code == "[1/2]":
		half_die = rolls.one({"kind": "barrage-half"})
		if rolls.failed():
			return rolls.error
	var loss := 0
	if code == "1/2" or code == "[1/2]":
		loss = 1 if half_die >= 4 else 0
	elif code in ["1", "2", "3"]:
		loss = int(code)
	if tank_buster:
		var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
		var tank := {"definition": str(current.get("tankBusterDefinition", ""))}
		loss = SpecialRules.tank_buster_loss(tank, definitions, code, loss)
	var disorganize := code != "-"
	var next: Dictionary = state.duplicate(true)
	if disorganize:
		for id: String in defenders:
			_disorganize(next.opening.units[id])
	# 14.7b/10.2a：轰炸结算后飞机立即转为 Inactive。
	if str(current.get("kind", "")) == "air":
		var pieces := _piece_index(next)
		for raw: Variant in current.get("aircraft", []):
			var piece_id := str(raw)
			if pieces.has(piece_id):
				(pieces[piece_id] as Dictionary)["active"] = false
	var steps_total := 0
	for id: String in defenders:
		steps_total += Losses.remaining(next.opening.units[id])
	var losses_due := mini(loss, steps_total)
	var settled_barrage: Dictionary = (current as Dictionary).duplicate(true)
	settled_barrage["roll"] = {"code": code, "column": column, "dice": dice, "shift": shifts,
		"halfDie": half_die, "loss": loss, "disorganize": disorganize}
	settled_barrage["lossesDue"] = losses_due
	settled_barrage["defenders"] = defenders
	next["rng"] = rolls.rng
	var history: Array = (next.get("barrageHistory", []) as Array).duplicate(true)
	history.append({"turn": int(next.get("turn", 1)),
		"phasing": str(next.get("cursor", {}).get("phasing", "")),
		"phase": str(next.get("cursor", {}).get("phase", "")),
		"target": target, "batteries": (current.get("batteries", []) as Array).duplicate(true),
		"aircraft": (current.get("aircraft", []) as Array).duplicate(true),
		"hipShoot": current.get("hipShoot") == true,
		"roll": settled_barrage.roll})
	next["barrageHistory"] = history
	if losses_due > 0:
		next["barrage"] = settled_barrage
	else:
		next.erase("barrage")
	return Result.success(next)


## TTW 2.2f-B：反坦克轰炸后，苏军须让“Combat Mode 战斗值最高的红色/黄色符号单位”承担损失，
## 并列最高时由苏军任选其一（可多枚分步）。原文比较的是**战斗面**战斗值，与单位当下朝哪一面
## 无关：行进中（移动面/移动模式）的红黄符号单位同样带战斗面战斗值，不能因为朝向被排除。
static func tank_buster_loss_candidates(state: Dictionary, defender: String, target: String,
		data: Dictionary = {}) -> Array:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var best := -1
	var ids: Array = []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != defender or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) != target:
			continue
		if not str(unit.get("combatClass", "other")) in TANK_BUSTER_SYMBOLS:
			continue
		var strength := _combat_mode_strength(unit, definitions)
		if strength > best:
			best = strength
			ids = [id]
		elif strength == best:
			ids.append(id)
	ids.sort()
	return ids


## 2.2f-B 的“Combat Mode combat strength”：战斗面上的战斗值。行军把当前值记在 `strength`，
## 定义里的 `combatStats` 保留同一枚算子的战斗面印值，两处都可作为来源。
static func _combat_mode_strength(unit: Dictionary, definitions: Dictionary) -> int:
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var combat_value: Variant = definition.get("combatStats")
	var combat: Dictionary = combat_value if combat_value is Dictionary else {}
	var current: Variant = unit.get("strength")
	if current is int or current is float:
		return int(current)
	return int(combat.get("attack", 0))


## OCS 9.11c：轰炸损失由被轰炸方自由分配到目标格内战斗单位，必须恰好分配。
static func _barrage_loss(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary = {}) -> Dictionary:
	var barrage: Variant = state.get("barrage")
	if not barrage is Dictionary:
		return Result.failure("barrage_missing", "当前没有待分配的轰炸损失")
	var current: Dictionary = barrage
	if str(current.get("defender", "")) != actor:
		return Result.failure("barrage_loss_side", "只有被轰炸方分配损失")
	# TTW 2.2f-B：反坦克轰炸的损失只能落在战斗值最高的战斗模式红/黄符号单位上。
	var takers: Array = []
	if current.get("tankBuster", false) == true:
		takers = tank_buster_loss_candidates(state, actor, str(current.get("target", "")), data)
		if takers.is_empty():
			return Result.failure("barrage_tank_buster_loss",
				"目标格内没有可承担损失的战斗模式红/黄符号单位（2.2f-B）")
	var allocation: Variant = action.get("allocation")
	if not allocation is Array or (allocation as Array).is_empty():
		return Result.failure("barrage_loss", "必须给出损失分配")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var target := str(current.get("target", ""))
	var mapped := {}
	var total := 0
	for raw: Variant in allocation:
		if not raw is Dictionary:
			return Result.failure("barrage_loss", "损失分配格式不正确")
		var item: Dictionary = raw
		var unit_id := str(item.get("unitId", ""))
		var steps := int(item.get("steps", 0))
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("hex", "")) != target:
			return Result.failure("barrage_loss", "只能分配目标格内本方单位：%s" % unit_id)
		if mapped.has(unit_id) or steps < 1 or steps > Losses.remaining(unit):
			return Result.failure("barrage_loss", "损失分配不合法：%s" % unit_id)
		if current.get("tankBuster", false) == true and not takers.has(unit_id):
			return Result.failure("barrage_tank_buster_loss",
				"反坦克轰炸的损失必须由战斗值最高的战斗模式红/黄符号单位承担（2.2f-B）")
		mapped[unit_id] = steps
		total += steps
	if total != int(current.get("lossesDue", 0)):
		return Result.failure("barrage_loss", "必须恰好分配 %d 步损失" % int(current.get("lossesDue", 0)))
	var settled := Losses.apply(state, mapped, data)
	if not settled.ok:
		return settled
	var next: Dictionary = settled.value
	next.erase("barrage")
	return Result.success(next)


# ── 地面战斗（OCS 9.5–9.13；复用 08 的 CRT 掷骰） ─────────────────

static func _declare_combat(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		defense := {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var overrun := bool(action.get("overrun", false))
	if overrun:
		# OCS 8.0：突袭在各类移动段宣告，按 9.2 序列结算。
		var phase_ok := false
		if phase == "movement":
			phase_ok = str(cursor.get("phasing", "")) == actor \
				and str(state.get("movementSegment", "")) == "movement"
		elif phase == "reaction":
			phase_ok = CampaignMovement.acting_side(cursor) == actor \
				and str(state.get("lateTurnSegment", "")) == "movement"
		elif phase == "exploitation":
			phase_ok = str(cursor.get("phasing", "")) == actor \
				and str(state.get("lateTurnSegment", "")) == "movement"
		if not phase_ok:
			return Result.failure("combat_phase", "当前移动段不能宣告突袭")
	else:
		if not (phase in ["combat", "exploitation"]) or CampaignMovement.acting_side(cursor) != actor:
			return Result.failure("combat_phase", "当前阶段不能宣告战斗")
		if str(state.get("lateTurnSegment", "")) != "ground-combat":
			return Result.failure("combat_segment", "地面战斗只在 ground-combat 段进行")
	if state.get("combat") != null or state.get("barrage") != null:
		return Result.failure("combat_pending", "先结算待决的轰炸或战斗")
	var target := str(action.get("target", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defenders := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != actor and unit.get("combat") == true and str(unit.get("hex", "")) == target:
			defenders.append(id)
	if target == "" or defenders.is_empty():
		return Result.failure("combat_defender_empty", "目标格没有敌方战斗单位")
	# 8.1d：同一格可在一阶段内被多次突袭，突袭不占用战斗阶段的攻击记录。
	if not overrun and (state.get("combatTargets", []) as Array).has(target):
		return Result.failure("combat_target_used", "该格本阶段已被攻击")
	var raw_attackers: Variant = action.get("attackers")
	if not raw_attackers is Array or (raw_attackers as Array).is_empty():
		return Result.failure("combat_attacker_empty", "战斗至少需要一枚攻方单位")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var attackers := []
	var seen := {}
	var bridgehead_attackers := []
	for raw: Variant in raw_attackers:
		var unit_id := str(raw)
		if unit_id == "" or seen.has(unit_id):
			return Result.failure("combat_attacker", "攻方名单重复或为空")
		seen[unit_id] = true
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor or unit.get("attackCapable") != true:
			return Result.failure("combat_attacker", "攻方单位资格不符：%s" % unit_id)
		# OCS 5.7：预备单位未释放前不能攻击。
		if unit.has("reserve"):
			return Result.failure("combat_reserve", "预备单位不能攻击：%s" % unit_id)
		if Modes.is_strategic(unit):
			return Result.failure("combat_strategic", "战略模式单位不能攻击：%s" % unit_id)
		if not overrun and (state.get("combatAttackers", []) as Array).has(unit_id):
			return Result.failure("combat_attacker", "该单位本阶段已经参战：%s" % unit_id)
		var hex := str(unit.get("hex", ""))
		if hex == "" or not (target in (neighbors.get(hex, []) as Array)):
			return Result.failure("combat_attacker", "攻方单位必须与目标格相邻：%s" % unit_id)
		# TTW 1.4c：跨伏尔加级河攻击的资格由桥况/渡口/冰面决定。
		# TTW 4.3：桥头堡可跨无桥河攻击（战斗值 ×1/4，计入每回合 6 RE）。
		var volga_ok := CampaignVolga.attack_eligible(state, graph, actor, hex, target,
			str(unit.get("mobility", "leg")))
		if not volga_ok:
			if CampaignVolga.is_volga(graph, hex, target) \
					and CampaignBridgehead.attack_allowed(state, data, unit, hex):
				bridgehead_attackers.append(unit_id)
			else:
				return Result.failure("combat_volga_crossing", "跨伏尔加级河攻击资格不符：%s" % unit_id)
		attackers.append(unit_id)
	# TTW 2.3c-E：AGS 每回合一次 +1/-1 战斗 DRM，须在掷骰前宣告。
	var ags_drm := int(action.get("agsDrm", 0))
	var ags_error := CampaignAgs.request_error(state, actor, ags_drm, attackers, defenders, units, data)
	if ags_error != "":
		return Result.failure(ags_error, CampaignAgs.message(ags_error))
	# TTW 3.3d-B：战斗序列第 2 步后，对每个攻击堆免费打一次 12-16 栏守势轰炸。
	# 玩家未划方面军边界/未编属时 plan 为空，盘面与既有流程不变。
	var posture_barrages := CampaignPosture.plan_defensive_barrages(state, data, actor, attackers, defenders)
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(target, [])
	var terrain := str(action.get("terrain", ""))
	if terrain == "" and not terrains.is_empty():
		terrain = str(terrains[0])
	if not terrains.has(terrain):
		return Result.failure("combat_terrain", "该格没有此地形：%s" % terrain)
	var attacking_terrain: Variant = action.get("attackingTerrain")
	var weather: Dictionary = state.get("weather", {})
	var frozen := str(weather.get("ground", "dry")) == "freeze"
	if action.get("chooseDefenderSupply") == true:
		var attacker_supply: Variant = action.get("supply")
		if not attacker_supply is Dictionary:
			return Result.failure("combat_supply", "战斗必须先支付攻方战斗补给")
		var affordable := _attacker_payment(state, actor, attacker_supply, attackers, units, data)
		if not affordable.ok:
			return affordable
		var declaration := action.duplicate(true)
		declaration.erase("chooseDefenderSupply")
		var pending := state.duplicate(true)
		pending["combat"] = {"step": "defender-supply", "attacker": actor,
			"defender": _opponent(actor), "target": target, "attackers": attackers, "defenders": defenders,
			"overrun": overrun, "declaration": declaration}
		return Result.success(pending)
	var supply_res := _pay_combat_supply(state, actor, action, attackers, defenders, units, data, defense)
	if not supply_res.ok:
		return supply_res
	# TTW 3.3d-B：战斗序列第 2 步，守势方面军对每个攻击堆免费轰炸一次 12-16 栏。
	var barrage_results := []
	if not posture_barrages.is_empty():
		var resolved := DefensiveBarrage.resolve(state, data, posture_barrages, actor)
		if not resolved.ok:
			return resolved
		state = resolved.value.state
		units = state.opening.units
		barrage_results = resolved.value.results
		var survivors := []
		for id: String in attackers:
			var survivor: Dictionary = units.get(id, {})
			if not survivor.is_empty() and str(survivor.get("hex", "")) != "":
				survivors.append(id)
		attackers = survivors
		if attackers.is_empty():
			var skipped: Dictionary = state.duplicate(true)
			skipped["combatSkipped"] = {"reason": "defensive-barrage", "target": target,
				"results": barrage_results, "turn": int(state.get("turn", 1))}
			return Result.success(skipped)
	var attack := _attack_strength(state, graph, units, definitions, attackers, target,
		terrain, attacking_terrain, frozen, bridgehead_attackers, actor, data)
	var bridgehead_re := CampaignBridgehead.attack_re(state, units, bridgehead_attackers)
	if bridgehead_re > 0.0:
		var limited := CampaignBridgehead.attack_limit_error(state, bridgehead_re)
		if not limited.ok:
			return limited
	var defender_withheld := bool(supply_res.value.get("defenderWithheld", false))
	var supplied: Array = supply_res.value.get("defenderSuppliedUnits", defenders if not defender_withheld else [])
	var defend := 0.0
	for id: String in defenders:
		var unit: Dictionary = units[id]
		var strength := CombatTerrain.combat_strength(_facts(unit, definitions, false, terrain, frozen, true,
			SeriesRules.options(data).get("proportionalLoss", false)), data)
		# OCS 5.7：预备单位受攻击时以半战斗强度防御。
		if unit.has("reserve"):
			strength *= 0.5
		# OCS 9.5b/12.4：守方不付战斗补给时半强度防御。
		if id not in supplied:
			strength *= 0.5
		defend += strength
	var attacker_leader := _leader(attackers, units, data)
	var defender_leader := _leader(defenders, units, data)
	var posture_defender_bonus := posture_defender_ar_bonus(state, data, defender_leader, defenders)
	var turn := int(state.get("turn", 1))
	var has_city := false
	var city_info: Variant = graph.get("cities", {}).get(target, {})
	if city_info is Dictionary:
		has_city = str((city_info as Dictionary).get("level", "")) in ["Major City", "Minor City"]
	for raw: Variant in terrains:
		if str(raw).to_lower().contains("city"):
			has_city = true
	# 1.6c：河流是格边而非格地形；只看实际提供 AR 的攻方领队是否跨河，
	# 不能因为同堆叠里另一枚单位跨河就给领队加成。
	var crossing_river := CampaignVolga.is_river(graph,
		str(units[attacker_leader].get("hex", "")), target)
	# 2.4a：目标格属于已宣布要塞城即算堡垒格，不必等界面显式标注。
	var has_fortress := bool(action.get("targetFortress", false)) \
		or bool(state.get("campaign", {}).get("fortressAt", {}).get(target, false)) \
		or not CampaignFortress.city_hexes_at(state, target).is_empty()
	var hedgehog_level := _hedgehog_level(state, target)
	var pool_hedgehog := false
	if hedgehog_level <= 0 and EventModifiers.hedgehog_pool(state, _opponent(actor)) > 0:
		hedgehog_level = 1
		pool_hedgehog = true
	var attacker_ar := CombatTerrain.combat_rating(units[attacker_leader], data) \
		+ EventModifiers.ar_bonus(units[attacker_leader], turn) \
		+ SpecialRules.mountain_ar_bonus(state, units[attacker_leader], definitions, terrain) \
		+ SpecialRules.assault_ar_penalty(units[attacker_leader], definitions, true, terrain,
			has_city, has_fortress, hedgehog_level > 0, crossing_river)
	var defender_ar := CombatTerrain.combat_rating(units[defender_leader], data) \
		+ EventModifiers.ar_bonus(units[defender_leader], turn) \
		+ SpecialRules.mountain_ar_bonus(state, units[defender_leader], definitions, terrain) \
		+ SpecialRules.assault_ar_penalty(units[defender_leader], definitions, false, terrain,
			has_city, has_fortress, hedgehog_level > 0, crossing_river) \
		+ posture_defender_bonus
	var event_drm := EventModifiers.combat_drm(state, actor, turn) \
		- EventModifiers.combat_drm(state, _opponent(actor), turn)
	var modifier := attacker_ar - defender_ar + event_drm \
		+ CampaignAgs.combat_drm(state, actor) + ags_drm \
		- CampaignPosture.attack_ar_penalty(state, data, units[attacker_leader])
	var table_res := Crt.load_table("")
	if not table_res.get("ok", false):
		return table_res
	var rolls := CombatRolls.new(state.get("rng", {}), {})
	var roll: Dictionary = CombatResult.roll_combat(table_res.value,
		CombatTerrain.combat_terrain_category(terrain), attack, defend, modifier, hedgehog_level, rolls)
	if not roll.ok:
		return roll
	var next: Dictionary = state.duplicate(true)
	next["rng"] = rolls.rng
	var plan: Dictionary = supply_res.value
	if plan.has("attackerSettlement"):
		CampaignPayments.commit(next, actor, plan.attackerSettlement)
		plan.erase("attackerSettlement")
	else:
		CampaignSupply.debit_dump(next, actor, str(plan.get("attackerDump", "")),
			int(plan.get("attackerCost", 0)))
	if plan.has("defenderSettlement"):
		CampaignPayments.commit(next, _opponent(actor), plan.defenderSettlement)
		plan.erase("defenderSettlement")
	elif not bool(plan.get("defenderWithheld", true)):
		CampaignSupply.debit_dump(next, _opponent(actor), str(plan.get("defenderDump", "")),
			int(plan.get("defenderCost", 0)))
	if plan.has("attackSupply"):
		CampaignPosture.commit_attack_supply(next, plan.attackSupply)
	if bridgehead_re > 0.0:
		CampaignBridgehead.commit_crossing(next, turn, bridgehead_re)
	if pool_hedgehog:
		EventModifiers.take_hedgehog(next, _opponent(actor))
	# OCS 9.12a：DG 结果在掷骰后立即生效，必须先于任何撤退（9.12e 依赖此状态）。
	if bool(roll.value.get("disorganize", false)):
		for id: String in defenders:
			_disorganize(next.opening.units[id])
	if ags_drm != 0:
		CampaignAgs.commit(next, turn)
	next["combat"] = {"target": target, "attacker": actor, "defender": _opponent(actor),
		"attackers": attackers, "defenders": defenders, "step": "attacker-result", "roll": roll.value,
		"attackerLeader": attacker_leader, "defenderLeader": defender_leader, "terrain": terrain,
		"supply": supply_res.value, "heldAtStart": _held_at_start(units),
		"attackerOrigins": _origins(attackers, units), "overrun": overrun,
		"hedgehog": hedgehog_level, "bridgeheadRe": bridgehead_re, "agsDrm": ags_drm}
	if not posture_barrages.is_empty():
		next["combat"]["sequenceStep"] = 2
		next["combat"]["defensiveBarrages"] = barrage_results if not barrage_results.is_empty() \
			else posture_barrages
	if overrun:
		return Result.success(next)
	var targets: Array = (next.get("combatTargets", []) as Array).duplicate()
	targets.append(target)
	next["combatTargets"] = targets
	var attacked: Array = (next.get("combatAttackers", []) as Array).duplicate()
	attacked.append_array(attackers)
	next["combatAttackers"] = attacked
	return Result.success(next)


static func _hedgehog_level(state: Dictionary, hex: String) -> int:
	var level := 0
	for raw: Variant in state.get("opening", {}).get("hedgehogs", []):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			level = maxi(level, int((raw as Dictionary).get("level", 1)))
	return level


static func _attack_strength(state: Dictionary, graph: Dictionary, units: Dictionary,
		definitions: Dictionary, attackers: Array, target: String, terrain: String,
		attacking_terrain: Variant, frozen: bool, bridgehead_ids: Array, actor: String = "",
		data: Dictionary = {}) -> float:
	var total := 0.0
	for id: String in attackers:
		var unit: Dictionary = units[id]
		var origin := str(unit.get("hex", ""))
		var side_terrain := terrain
		if attacking_terrain is Dictionary and (attacking_terrain as Dictionary).has(origin):
			side_terrain = str(attacking_terrain[origin])
		# TTW 1.4c：跨伏尔加级河按 Major 河倍率减力；跨渡口再 ×¼。
		var volga := CampaignVolga.is_volga(graph, origin, target)
		if volga:
			side_terrain = "major-river"
		var strength := CombatTerrain.combat_strength(_facts(unit, definitions, true, side_terrain, frozen, true,
			SeriesRules.options(data).get("proportionalLoss", false)), data)
		if volga:
			# TTW 4.3：桥头堡过河攻击战斗值减至 1/4，优先于渡口倍率。
			if bridgehead_ids.has(id):
				strength *= CampaignBridgehead.ATTACK_FACTOR
			else:
				strength *= CampaignVolga.ferry_attack_factor(state, graph, actor, origin, target)
		total += strength
	return total


static func _choose_defense_supply(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var pending: Variant = state.get("combat")
	if not pending is Dictionary or pending.get("step") != "defender-supply" or pending.defender != actor:
		return Result.failure("combat_defender_turn", "当前不是本方的防御补给窗口")
	var payments: Variant = action.get("payments", [])
	var internal: Variant = action.get("internalUnitIds", [])
	if not payments is Array or not internal is Array:
		return Result.failure("combat_supply", "防御补给计划格式无效")
	var next := state.duplicate(true)
	next.erase("combat")
	return _declare_combat(next, pending.attacker, pending.declaration, data,
		{"payments": payments, "internalUnitIds": internal})


## 3.3d-B 的 AR +1 只给真正合格的守方领队；不合格领队不能把收益带给整堆。
static func posture_defender_ar_bonus(state: Dictionary, data: Dictionary, leader: String,
		defenders: Array) -> int:
	if leader == "":
		return 0
	return CampaignPosture.DEFENDING_AR_BONUS \
		if CampaignPosture.defender_eligible_ids(state, data, defenders).has(leader) else 0


## OCS 12.4：攻方 1T/攻击步；守方 2T/场，≤1 RE 为 1T；守方可拒付而半强度防御。
static func _pay_combat_supply(state: Dictionary, actor: String, action: Dictionary,
		attackers: Array, defenders: Array, units: Dictionary, data: Dictionary, defense: Dictionary) -> Dictionary:
	var raw: Variant = action.get("supply")
	if not raw is Dictionary:
		return Result.failure("combat_supply", "战斗必须先支付攻方战斗补给")
	var supply: Dictionary = raw
	var paid := _attacker_payment(state, actor, supply, attackers, units, data)
	if not paid.ok:
		return paid
	var plan: Dictionary = paid.value
	plan["defenderWithheld"] = true
	# TTW 3.3d 末条：每个 Front HQ 每回合最多 2 SP 进攻补给。
	var cap := CampaignPosture.attack_supply_check(state, data, units, attackers,
		plan.get("attackerInternal", []))
	if not cap.ok:
		return cap
	plan["attackSupply"] = cap.value
	# TTW 3.3d-B：Regrouping 边界内、可 trace 的单位逐个免付防御战斗补给；
	# 混合堆里不合格的单位仍按 OCS 12.4 付款，拒付者才半强度。
	var eligible_ids := CampaignPosture.defender_eligible_ids(state, data, defenders)
	if eligible_ids.size() == defenders.size():
		plan["defenderWithheld"] = true
		plan["defenderSuppliedUnits"] = eligible_ids
		return Result.success(plan)
	var paid_ids := []
	for defender_raw: Variant in defenders:
		var id := str(defender_raw)
		if not eligible_ids.has(id):
			paid_ids.append(id)
	if not defense.is_empty():
		var payment := CampaignPayments.open(state, data, _opponent(actor))
		var supplied := SeriesCombatSupply.defend_with_supply(payment.board, payment.ledger, paid_ids,
			defense.payments, defense.internalUnitIds)
		if not supplied.ok:
			return supplied
		var supplied_ids: Array = eligible_ids.duplicate()
		for id: Variant in supplied.value.suppliedUnits:
			if not supplied_ids.has(str(id)):
				supplied_ids.append(str(id))
		plan.merge({"defenderWithheld": supplied_ids.size() < defenders.size(),
			"defenderSuppliedUnits": supplied_ids, "defenderInternal": defense.internalUnitIds,
			"defenderPayments": defense.payments, "defenderSettlement": payment.ledger.settle(supplied.value.units)}, true)
		return Result.success(plan)
	if bool(supply.get("defenderWithheld", false)):
		plan["defenderWithheld"] = true
		plan["defenderSuppliedUnits"] = eligible_ids
		return Result.success(plan)
	var defender := _opponent(actor)
	var stack := paid_ids.map(func(id: String) -> Dictionary: return units[id])
	var defender_cost := SeriesCombatSupply.defensive_supply_cost(stack)
	var defender_network := CampaignSupply.network_for(state, data, defender)
	var dumps: Dictionary = state.get("supplyDumps", {}).get(defender, {})
	for candidate: String in dumps:
		if int(dumps[candidate]) < defender_cost:
			continue
		var traceable := true
		for id: String in paid_ids:
			var unit: Dictionary = units[id]
			if not defender_network.can_use_dump(str(unit.get("hex", "")), candidate,
					str(unit.get("mobility", "leg")), id):
				traceable = false
				break
		if traceable:
			var supplied_ids: Array = eligible_ids.duplicate()
			for id: String in paid_ids:
				supplied_ids.append(id)
			plan.merge({"defenderDump": candidate, "defenderCost": defender_cost,
				"defenderWithheld": false, "defenderSuppliedUnits": supplied_ids}, true)
			break
	if not plan.has("defenderSuppliedUnits"):
		plan["defenderWithheld"] = true
		plan["defenderSuppliedUnits"] = eligible_ids
	return Result.success(plan)


static func _attacker_payment(state: Dictionary, actor: String, supply: Dictionary, attackers: Array,
		units: Dictionary, data: Dictionary) -> Dictionary:
	if supply.has("payments") or supply.has("internal"):
		var payments: Variant = supply.get("payments", [])
		var internal: Variant = supply.get("internal", [])
		if not payments is Array or not internal is Array or supply.has("source"):
			return Result.failure("combat_supply", "战斗补给计划格式无效")
		for id: Variant in internal:
			if not id is String:
				return Result.failure("combat_supply", "储备名单须使用参战单位编号")
		var payment := CampaignPayments.open(state, data, actor)
		var supplied := SeriesCombatSupply.attack_with_supply(payment.board, payment.ledger, attackers, payments, internal)
		if not supplied.ok:
			return supplied
		return Result.success({"attackerPayments": payments, "attackerInternal": internal,
			"attackerSettlement": payment.ledger.settle(supplied.value.units)})
	var source: Dictionary = supply.get("source", {})
	var dump_hex := str(source.get("hex", ""))
	if str(source.get("kind", "")) != "dump" or dump_hex == "":
		return Result.failure("combat_supply", "本版只支持从具象补给站直取战斗补给")
	var attacker_cost := 0
	for id: String in attackers:
		attacker_cost += Losses.remaining(units.get(id, {}))
	var network := CampaignSupply.network_for(state, data, actor)
	for id: String in attackers:
		var unit: Dictionary = units[id]
		if not network.can_use_dump(str(unit.get("hex", "")), dump_hex, str(unit.get("mobility", "leg")), id):
			return Result.failure("combat_supply", "有攻方单位 trace 不到该补给站")
	if int(state.get("supplyDumps", {}).get(actor, {}).get(dump_hex, 0)) < attacker_cost:
		return Result.failure("combat_supply", "补给站不足以支付攻方 %d T" % attacker_cost)
	return Result.success({"attackerDump": dump_hex, "attackerCost": attacker_cost})


## OCS 9.10–9.12：攻方先结算（硬损失→选项），再结算守方；选项可拆成步损与撤退，
## 撤退逐格判定敌方 ZOC（9.12e）。损失按玩家给定的承受顺序（lossOrder）分配，
## 遵守 9.11c（AR 单位先吃第一步、未人人一步前不得吃第二步）。
static func _resolve_combat_result(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var combat_value: Variant = state.get("combat")
	if not combat_value is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat_value
	var step := str(current.get("step", ""))
	var attacker_side := str(current.get("attacker", ""))
	var defender_side := str(current.get("defender", _opponent(attacker_side)))
	var as_attacker := step == "attacker-result" and attacker_side == actor
	var as_defender := step == "defender-result" and defender_side == actor
	if not as_attacker and not as_defender:
		return Result.failure("combat_resolve_order", "须按攻方先、守方后的顺序结算")
	var ids: Array = (current.get("attackers", []) if as_attacker else current.get("defenders", [])) as Array
	var leader := str(current.get("attackerLeader", "")) if as_attacker \
		else str(current.get("defenderLeader", ""))
	var result_value: Variant = (current.get("roll", {}) as Dictionary).get(
		"attacker" if as_attacker else "defender", {})
	var result: Dictionary = result_value if result_value is Dictionary else {}
	var ignore := bool(action.get("ignoreDefenderOption", false))
	if ignore and (as_attacker or not bool(current.get("defenderMayIgnore", false))):
		return Result.failure("combat_option_ignore", "当前不能忽略守方选项")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var remaining := {}
	var available := 0
	for id: String in ids:
		var left := Losses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var obligations_res := _combat_result_obligations(result, available, ignore,
		int(action.get("optionLosses", 0)))
	if not obligations_res.get("ok", false):
		return obligations_res
	var obligations: Dictionary = obligations_res.value
	var order_res := _loss_order(action, int(obligations.get("totalLosses", 0)), leader,
		remaining, ids)
	if not order_res.get("ok", false):
		return order_res
	var allocation_res := _combat_loss_allocation(remaining, leader, order_res.value,
		int(obligations.get("totalLosses", 0)))
	if not allocation_res.get("ok", false):
		return allocation_res
	var settled := Losses.apply(state, allocation_res.value, data)
	if not settled.get("ok", false):
		return settled
	var next: Dictionary = settled.value
	CampaignVolga.drop_ferries(next)
	# OCS 5.7d：守方在突袭/常规战斗中防御时，只要承受任何战斗结果（含被忽略的 Do1），
	# 就要先把预备标记从守方堆叠移除。必须在战后撤退与拆出（20.0a 第三窗口）之前做，
	# 否则先克隆出来的拆分单位会继承 reserve，与随后被清旗标的母单位永久不一致、无法吸收。
	if as_defender:
		for id: String in ids:
			if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
				next.opening.units[id].erase("reserve")
	var distance := int(obligations.get("retreatDistance", 0))
	var raw_plans: Variant = action.get("retreats", [])
	if not raw_plans is Array:
		return Result.failure("combat_retreat", "撤退计划格式不正确")
	var plans: Array = raw_plans
	if distance > 0 or not plans.is_empty():
		# TTW SR 1.6b：被迫撤退的铁路炮兵就地销毁，不进入撤退计划。
		# TTW 2.3b/c：Army HQ / Army Group HQ 被迫撤退即毁；走正常损失账
		# （苏军 VP、下次补员阶段免费重建），而不是只从盘面抹掉。
		var doomed: Array = []
		for id: Variant in ids:
			var doomed_unit: Dictionary = next.opening.units.get(str(id), {})
			if _is_railway_gun(doomed_unit) and str(doomed_unit.get("hex", "")) != "":
				doomed.append(str(id))
			elif _retreat_hq_lost(doomed_unit) and str(doomed_unit.get("hex", "")) != "":
				var lost: Dictionary = Losses.apply(next, {str(id): maxi(1, Losses.remaining(doomed_unit))}, data)
				if lost.get("ok", false):
					next = lost.value
					doomed.append(str(id))
		if not doomed.is_empty():
			next = next.duplicate(true)
			for id: String in doomed:
				# 已经由 Losses.apply 处理的 HQ 不再走 _mark_destroyed。
				if next.opening.units.get(id, {}).get("deadPile", false) != true:
					_mark_destroyed(next, id)
			ids = ids.filter(func(entry: Variant): return not doomed.has(str(entry)))
		var retreat_orders: Variant = action.get("breakdowns", [])
		var retreat_res := _execute_retreat(next, actor, ids, distance, plans, current, data,
			retreat_orders if retreat_orders is Array else [])
		if not retreat_res.get("ok", false):
			return retreat_res
		next = retreat_res.value
	if as_attacker:
		return _finish_attacker_result(next, current, ids, result, obligations, distance, data)
	return _finish_defender_result(next, current, data)


## 攻方结算后：进击标记资格（9.10d 全吃选项才给）、转入守方结算。
static func _finish_attacker_result(next: Dictionary, current: Dictionary, ids: Array,
		result: Dictionary, obligations: Dictionary, distance: int, data: Dictionary) -> Dictionary:
	var unmet := int(obligations.get("unmetOptions", 0))
	var threshold: Variant = result.get("exploit")
	# 8.1e：突袭无论结果如何都不给进击标记。
	if (threshold is int or threshold is float) and unmet == 0 \
			and not bool(current.get("overrun", false)) \
			and str(next.get("cursor", {}).get("phase", "")) == "combat":
		var grantable := _exploit_eligible(threshold, current.get("attackerOrigins", []), ids,
			next.get("opening", {}).get("units", {}), data)
		for id: String in grantable:
			next.opening.units[id]["exploit"] = true
			next.opening.units[id]["exploitRating"] = threshold
	var pending: Dictionary = (current as Dictionary).duplicate(true)
	pending["step"] = "defender-result"
	pending["defenderMayIgnore"] = unmet > 0 or distance > 0
	pending["attackerRetreated"] = distance > 0
	next["combat"] = pending
	return Result.success(next)


## 守方结算后：目标格清空且攻方未以选项撤退才给进击窗口。
static func _finish_defender_result(next: Dictionary, current: Dictionary, data: Dictionary) -> Dictionary:
	var defender_side := str(current.get("defender", _opponent(str(current.get("attacker", "")))))
	var target := str(current.get("target", ""))
	# OCS 5.7d 的预备清除已在 _resolve_combat_result 承伤后、撤退/拆出之前完成。
	var empty := not _occupied_by(next.get("opening", {}).get("units", {}), target, defender_side)
	var survivors := false
	for id: String in current.get("attackers", []):
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			survivors = true
			break
	# OCS 8.0：突袭时守方撤退或被消灭，全体攻击单位无额外成本进入该格；
	# 攻方以选项撤退（8.1f）则本阶段移动结束，不再推进。
	if bool(current.get("overrun", false)):
		if empty and not bool(current.get("attackerRetreated", false)) and survivors:
			var entered := _enter_target(next, current, data)
			if not entered.ok:
				return entered
			next = entered.value
			CampaignFrontHq.enforce(next, data)
			CampaignLuftflotte.enforce(next, data)
		next.erase("combat")
		return Result.success(next)
	if empty and not bool(current.get("attackerRetreated", false)) and survivors:
		var pending: Dictionary = (current as Dictionary).duplicate(true)
		pending["step"] = "advance"
		next["combat"] = pending
	else:
		next.erase("combat")
	# TTW 2.2b：守方结算后若苏军已进入航空队 HQ 10 格内，立即移走。
	CampaignLuftflotte.enforce(next, data)
	return Result.success(next)


## ── 撤退（OCS 9.12） ───────────────────────────────────────────

## 执行撤退：distance 格；plans 为空时按 BFS 自动选路。逐格结算 ZOC 效果（9.12e）。
static func _execute_retreat(state: Dictionary, side: String, involved: Array, distance: int,
		plans: Array, combat: Dictionary, data: Dictionary, orders: Array = []) -> Dictionary:
	if distance == 0 and plans.is_empty():
		return Result.success(state)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var expected: Array = []
	for id: String in involved:
		if units.has(id) and str(units[id].get("hex", "")) != "":
			expected.append(id)
	if expected.is_empty():
		return Result.success(state)
	var routes: Array = plans.duplicate(true)
	var eliminated: Array = []
	if routes.is_empty():
		var auto := _auto_retreat_plans(state, side, expected, distance, combat, data)
		if not auto.get("ok", false):
			return auto
		routes = (auto.value as Dictionary).get("plans", [])
		eliminated = (auto.value as Dictionary).get("eliminated", [])
		if not eliminated.is_empty():
			var allocation := {}
			for raw: Variant in eliminated:
				var id := str(raw)
				if units.has(id) and str(units[id].get("hex", "")) != "":
					allocation[id] = maxi(1, Losses.remaining(units[id]))
			var lost := Losses.apply(state, allocation, data)
			if not lost.get("ok", false):
				return lost
			state = lost.value
			units = state.get("opening", {}).get("units", {})
			expected = expected.filter(func(entry: Variant): return not eliminated.has(entry))
			if expected.is_empty():
				return Result.success(state)
	var covered := {}
	var resolved := []
	for raw: Variant in routes:
		if not raw is Dictionary:
			return Result.failure("combat_retreat", "撤退计划格式不正确")
		var plan: Dictionary = raw
		var plan_units: Array = (plan.get("units", []) as Array).duplicate()
		if plan_units.is_empty():
			return Result.failure("combat_retreat", "撤退计划缺少单位")
		var origin := ""
		for id: String in plan_units:
			if not expected.has(id) or covered.has(id):
				return Result.failure("combat_retreat", "撤退单位必须恰好覆盖幸存参战单位")
			covered[id] = true
			var hex := str(units[id].get("hex", ""))
			if origin == "":
				origin = hex
			elif hex != origin:
				return Result.failure("combat_retreat", "同一撤退计划须从同格出发")
		var path: Array = (plan.get("path", []) as Array).duplicate()
		if path.size() != distance:
			return Result.failure("combat_retreat", "撤退须恰好 %d 格" % distance)
		resolved.append({"origin": origin, "units": plan_units, "path": path,
			"zocLosses": plan.get("zocLosses", {})})
	for id: String in expected:
		if not covered.has(id):
			return Result.failure("combat_retreat", "撤退单位必须恰好覆盖幸存参战单位")
	# OCS 20.0a 第三窗口：战后撤退前，撤退堆里的多步单位可拆出拆分单位，
	# 拆分单位随母单位沿同一条撤退路线同行。
	if not orders.is_empty():
		var departing: Array = []
		for route: Dictionary in resolved:
			for id: String in route.get("units", []):
				departing.append(id)
		var split: Dictionary = CampaignBreakdown.detach_orders(state, side, orders, departing, data)
		if not split.ok:
			return split
		state = split.value.state
		units = state.get("opening", {}).get("units", {})
		var created_by_parent := {}
		for entry: Dictionary in (split.value.created as Array):
			var entry_parent := str(entry.get("parentId", ""))
			if not created_by_parent.has(entry_parent):
				created_by_parent[entry_parent] = []
			created_by_parent[entry_parent].append(str(entry.get("id", "")))
		for route: Dictionary in resolved:
			var route_units: Array = route.get("units", [])
			var extra: Array = []
			for id: String in route_units:
				if created_by_parent.has(id):
					extra.append_array(created_by_parent[id])
			if not extra.is_empty():
				route["units"] = route_units + extra
	# TTW 2.4a：要塞城内的轴心单位不得撤出城市（后续入城者同样受限）。
	if side == "axis":
		for route: Dictionary in resolved:
			for id: String in route.get("units", []):
				var at := str(units[id].get("hex", ""))
				for raw: Variant in route.get("path", []):
					var to := str(raw)
					if CampaignFortress.exit_refusal(state, id, at, to) != "":
						return Result.failure("fortress_city_no_exit", "要塞城内的轴心单位不得撤出城市")
					at = to
	var raw_zoc := _enemy_zoc(state, side, data)
	var settled := state
	for route: Dictionary in resolved:
		for index in range((route.path as Array).size()):
			var step_res := _retreat_step(settled, side, route, index, raw_zoc, data)
			if not step_res.get("ok", false):
				return step_res
			settled = step_res.value
	return Result.success(settled)


static func _air_mission_message(code: String) -> String:
	match code:
		"air_mission_hip_shoot":
			return "苏军不得执行贴地射击任务"
		"air_mission_range":
			return "任务格距允许的方面军/空军集团军 HQ 超过 15 格"
		"air_mission_mix":
			return "不同空军集团军的飞机不得同任务混编"
		"air_mission_regrouping":
			return "Regrouping 方面军的飞机不得执行 Barrage 表任务"
		"air_mission_luftflotte_range":
			return "轴心任务格距 Luftflotte HQ 超过 60 格"
	return "空中任务不合法"


static func _is_railway_gun(unit: Dictionary) -> bool:
	var abilities: Variant = unit.get("abilities", [])
	return abilities is Array and (abilities as Array).has("railway_gun")


## TTW 2.3b/c：军/集团军群 HQ 被迫撤退即毁（方面军 HQ 走 3.3a-D，不在此列）。
static func _retreat_hq_lost(unit: Dictionary) -> bool:
	if str(unit.get("kind", "")) != "hq":
		return false
	var kind := str(unit.get("hqKind", ""))
	return Losses.ARMY_HQ_KINDS.has(kind) or Losses.ARMY_GROUP_HQ_KINDS.has(kind)


## TTW SR 1.6b：铁路炮兵被迫撤退即销毁；记入 destroyedUnits 供补员台账与战报。
static func _mark_destroyed(state: Dictionary, unit_id: String) -> void:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not units.has(unit_id):
		return
	var unit: Dictionary = units[unit_id]
	unit["hex"] = ""
	unit["deadPile"] = true
	unit["outOfSupply"] = false
	unit["currentRe"] = 0
	unit["stepsLost"] = int(unit.get("printedSteps", 1))
	var destroyed: Array = state.get("destroyedUnits", [])
	destroyed.append({"id": unit_id, "definition": str(unit.get("definition", "")),
		"side": str(unit.get("side", "")), "kind": str(unit.get("kind", ""))})
	state["destroyedUnits"] = destroyed
	OpeningAlerts.return_to_pool(state, unit)


## 自动选路：按出发格分组，BFS 找到恰好 distance 步的路径（避开战斗开始时敌占格）。
## 9.12c：整组无共同路线时，按单位拆分；只消灭自身也无路的单位，其余单位继续成组/单独撤退。
static func _auto_retreat_plans(state: Dictionary, side: String, expected: Array, distance: int,
		combat: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var by_origin := {}
	for id: String in expected:
		var hex := str(units[id].get("hex", ""))
		if not by_origin.has(hex):
			by_origin[hex] = []
		by_origin[hex].append(id)
	var plans := []
	var eliminated: Array = []
	for origin: String in by_origin:
		var planned := _plan_retreat_origin(state, side, origin, distance, combat, data,
			by_origin[origin])
		if not planned.get("ok", false):
			return planned
		plans.append_array((planned.value as Dictionary).get("plans", []))
		eliminated.append_array((planned.value as Dictionary).get("eliminated", []))
	return Result.success({"plans": plans, "eliminated": eliminated})


## 一个出发格内的撤退计划。先试整组共同路线；不成立再逐单位探测，
## 有路的继续成组（仍不行则各自单独），无路的才按 9.12 消灭。
static func _plan_retreat_origin(state: Dictionary, side: String, origin: String, distance: int,
		combat: Dictionary, data: Dictionary, group: Array) -> Dictionary:
	var whole := _retreat_path(state, side, origin, distance, combat, data, group)
	if whole.get("ok", false):
		return Result.success({"plans": [{"units": group, "path": whole.value}], "eliminated": []})
	if str(whole.get("errorCode", "")) != "combat_retreat":
		return whole
	var survivors: Array = []
	var trapped: Array = []
	for raw: Variant in group:
		var id := str(raw)
		var single := _retreat_path(state, side, origin, distance, combat, data, [id])
		if single.get("ok", false):
			survivors.append(id)
		elif str(single.get("errorCode", "")) == "combat_retreat":
			trapped.append(id)
		else:
			return single
	if survivors.is_empty():
		return Result.success({"plans": [], "eliminated": trapped})
	var together := _retreat_path(state, side, origin, distance, combat, data, survivors)
	if together.get("ok", false):
		return Result.success({"plans": [{"units": survivors, "path": together.value}],
			"eliminated": trapped})
	if str(together.get("errorCode", "")) != "combat_retreat":
		return together
	var plans: Array = []
	for raw: Variant in survivors:
		var id := str(raw)
		var single := _retreat_path(state, side, origin, distance, combat, data, [id])
		if not single.get("ok", false):
			return single
		plans.append({"units": [id], "path": single.value})
	return Result.success({"plans": plans, "eliminated": trapped})


static func _retreat_path(state: Dictionary, side: String, origin: String, distance: int,
		combat: Dictionary, data: Dictionary, unit_ids: Array = []) -> Dictionary:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var bridge_hexes: Dictionary = CampaignBridges.occupied(state, definitions)
	var weather := _retreat_weather(state)
	var held: Array = (combat.get("heldAtStart", {}) as Dictionary).get(_opponent(side), [])
	var blocked := {}
	for hex: String in held:
		blocked[hex] = true
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var fortress_city := CampaignFortress.city_hexes_at(state, origin) if side == "axis" else []
	var frontier := [[origin]]
	var guard := 0
	while not frontier.is_empty() and guard < 64:
		guard += 1
		var next_frontier := []
		for path: Array in frontier:
			var at := str(path[path.size() - 1])
			for raw: Variant in neighbors.get(at, []):
				var to := str(raw)
				if path.has(to) or blocked.has(to) or not _retreat_hex_ok(units, to, side) \
						or _retreat_source_refusal(data, side, to) is Dictionary:
					continue
				# 9.12：撤退路径须避开禁入地形（桥层按 13.8b/1.5 计入）。
				var crossable := true
				for raw_id: Variant in unit_ids:
					var unit: Dictionary = units.get(str(raw_id), {})
					if not _retreat_terrain_ok(state, side, graph, bridge_hexes, definitions, weather,
							unit, at, to, data):
						crossable = false
						break
				if not crossable:
					continue
				if not unit_ids.is_empty() \
						and AxisAllies.stack_step_error(state, data, unit_ids, at, to) != "":
					continue
				if not fortress_city.is_empty() and not fortress_city.has(to):
					continue
				var candidate: Array = path.duplicate()
				candidate.append(to)
				if candidate.size() - 1 == distance:
					# 9.12：终点与出发格的直线距离必须正好等于撤退格数（可绕行，但不许少撤）。
					if not SeriesRetreat.end_distance_ok(origin, to, distance):
						continue
					return Result.success(candidate.slice(1))
				next_frontier.append(candidate)
		frontier = next_frontier
	return Result.failure("combat_retreat", "没有可撤退的格")


## 战役层地形判定。thaw 期全域禁地面移动（campaign_movement 同口径），不另造 Thaw 列；
## 伏尔加级格边由 CampaignVolga.retreat_eligible 单独判，取费表里没有 volga 列。
static func _retreat_terrain_ok(state: Dictionary, side: String, graph: Dictionary,
		bridge_hexes: Dictionary, definitions: Dictionary, weather: String, unit: Dictionary,
		from: String, to: String, data: Dictionary) -> bool:
	if weather == "":
		return true
	if CampaignVolga.is_volga(graph, from, to):
		return CampaignVolga.retreat_eligible(state, graph, from, to,
			str(unit.get("mobility", "leg")))
	var mobility := str(unit.get("mobility", "leg"))
	var overlay: Dictionary = CampaignBridges.overlay_from(bridge_hexes, graph, side, from, to, true,
		definitions, unit)
	var cost: Variant = TerrainCost.step_cost(graph, from, to, mobility, weather, true, data, overlay)
	# "all" 是该机动类型完全不可通行，和 null 一样要排除。
	return cost != null and not (cost is String)


static func _retreat_weather(state: Dictionary) -> String:
	var raw: Variant = state.get("weather")
	var ground := "dry"
	if raw is Dictionary:
		ground = str((raw as Dictionary).get("ground", "dry"))
	if not (ground in ["dry", "freeze", "mud"]):
		return ""
	return ground


## 进入一格：先结算 ZOC 步损与 DG，再落位；恰好同格的友军战斗单位一并 DG（9.12e）。
static func _retreat_step(state: Dictionary, side: String, route: Dictionary, index: int,
		raw_zoc: Dictionary, data: Dictionary) -> Dictionary:
	var path: Array = route.get("path", [])
	if index < 0 or index >= path.size():
		return Result.failure("combat_retreat", "撤退步号越界")
	var to := str(path[index])
	var moving := []
	for id: String in route.get("units", []):
		if state.opening.units.has(id) and str(state.opening.units[id].get("hex", "")) != "":
			moving.append(id)
	if moving.is_empty():
		return Result.success(state)
	# TTW 1.4c：完好/修复桥任何单位可撤；冻结时仅 Leg 可撤；渡口与赫尔松渡口不可撤退。
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var bridge_hexes: Dictionary = CampaignBridges.occupied(state, definitions)
	var weather := _retreat_weather(state)
	var from := str(state.opening.units[moving[0]].get("hex", ""))
	for id: String in moving:
		var mobility := str(state.opening.units[id].get("mobility", "leg"))
		if not CampaignVolga.retreat_eligible(state, graph, from, to, mobility):
			return Result.failure("combat_retreat", "该单位不能经此伏尔加级河岸撤退")
		var unit_from := str(state.opening.units[id].get("hex", ""))
		if not _retreat_terrain_ok(state, side, graph, bridge_hexes, definitions, weather,
				state.opening.units[id], unit_from, to, data):
			return Result.failure("combat_retreat", "撤退穿过禁入地形")
		var allied_error := AxisAllies.step_error(state, data, state.opening.units[id], unit_from, to)
		if allied_error != "":
			return Result.failure("combat_retreat", AxisAllies.message(allied_error))
	var source_refusal: Variant = _retreat_source_refusal(data, side, to)
	if source_refusal is Dictionary:
		return Result.failure(str(source_refusal.get("code", "s08:enemy-supply-source-entry")),
			str(source_refusal.get("message", "单位不得进入敌方图缘补给源格")))
	if not _retreat_hex_ok(state.opening.units, to, side):
		return Result.failure("combat_retreat", "撤退穿过敌占格")
	# OCS v4.3 §5.8a：战斗值为零的战略单位被迫撤入原始敌方 ZOC 时整枚消灭。
	if raw_zoc.has(to):
		var eliminated := {}
		for id: String in moving:
			var unit: Dictionary = state.opening.units[id]
			if Modes.is_strategic(unit):
				eliminated[id] = Losses.remaining(unit)
		if not eliminated.is_empty():
			var destroyed := Losses.apply(state, eliminated, data)
			if not destroyed.ok:
				return destroyed
			state = destroyed.value
			for id: String in eliminated:
				moving.erase(id)
			if moving.is_empty():
				return Result.success(state)
	var facts := []
	for id: String in moving:
		var unit: Dictionary = state.opening.units[id]
		facts.append({"id": id, "combat": unit.get("combat") == true,
			"disorganized": unit.get("disorganized") == true})
	var effects := _retreat_step_effects(raw_zoc.has(to), index == 1, facts)
	var loss_id := str((route.get("zocLosses", {}) as Dictionary).get(index, ""))
	var candidates: Array = effects.get("lossCandidates", [])
	if candidates.is_empty():
		loss_id = ""
	elif not candidates.has(loss_id):
		loss_id = str(candidates[0])
	var next: Dictionary = state
	if loss_id != "":
		var applied := Losses.apply(next, {loss_id: 1}, data)
		if not applied.get("ok", false):
			return applied
		next = applied.value
	for id: String in moving:
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			next.opening.units[id]["hex"] = to
	# OCS 9.14b–f：撤退进入敌方设施/运输队/机场/工事格时同样结算夺取。
	var entered := CampaignCapture.resolve_entry(next, side, to, moving, data, false,
		path.slice(index + 1))
	if not entered.ok:
		return entered
	next = entered.value
	# TTW 1.5a：舟桥被逼撤退时其渡口立即移除。
	CampaignVolga.remove_ferries_of(next, moving)
	CampaignVolga.reconcile_repairs(next, data)
	if moving.any(func(id: String) -> bool: return next.opening.units[id].get("combat") == true):
		CampaignExtenders.axis_entry(next, side, [to])
	if bool(effects.get("disorganize", false)):
		for id: String in next.opening.units:
			var unit: Dictionary = next.opening.units[id]
			if str(unit.get("side", "")) == side and str(unit.get("hex", "")) == to \
					and unit.get("combat") == true:
				_disorganize(unit)
	return Result.success(next)


static func _retreat_hex_ok(units: Dictionary, hex: String, side: String) -> bool:
	var enemy_combat_present := false
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) != side \
				and unit.get("combat") == true:
			enemy_combat_present = true
			break
	## §9.12f：战斗开始时/当前含敌方战斗单位的格不可穿越。
	return not SeriesRetreat.entry_blocked(enemy_combat_present)


## TTW S08 p.53：08 撤退同样不得进入敌方图缘补给源；其他剧本仍按 9.12f/9.14 处理。
static func _retreat_source_refusal(data: Dictionary, side: String, hex: String) -> Variant:
	var opponent := _opponent(side)
	var sources: Array = data.get("view", {}).get("supplySources", {}).get(opponent, [])
	return ScenarioJudges.supply_source_entry_refusal(
		str(data.get("scenarioId", "")), hex, sources)


## OCS 9.12e：进入敌方未抵消 ZOC 时整堆 DG；进入前已 DG 的战斗单位须再吃一步损失。
static func _retreat_step_effects(entered_raw_enemy_zoc: bool, second_retreat_hex: bool,
		units: Array) -> Dictionary:
	var combat_present := false
	for unit: Dictionary in units:
		if unit.get("combat") == true:
			combat_present = true
			break
	## §9.12e：进敌方未抵消 ZOC 且堆内有战斗单位才整堆 DG。
	var entered_zoc: bool = SeriesRetreat.ezoc_takes_dg(entered_raw_enemy_zoc, combat_present)
	var candidates := []
	if entered_zoc:
		for unit: Dictionary in units:
			if unit.get("combat") == true and unit.get("disorganized") == true:
				candidates.append(str(unit.get("id", "")))
	## §9.12a/§9.12e：进 ZOC 即 DG；第二步（step_index 1）战斗单位再吃一次 DG。
	var disorganize: bool = SeriesRetreat.hex_takes_dg(entered_zoc, 1 if second_retreat_hex else 0, combat_present)
	return {"disorganize": disorganize,
		"lossCandidates": candidates}


## 敌方未抵消 ZOC：与敌战斗单位相邻的格（4.5a，预备/DG/移动面不投射）。
static func _enemy_zoc(state: Dictionary, side: String, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var zoc := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == side or str(unit.get("hex", "")) == "":
			continue
		if not CampaignSupply.projects_zoc(unit):
			continue
		for raw: Variant in neighbors.get(str(unit.get("hex", "")), []):
			zoc[str(raw)] = true
	return zoc


## 8.0：突袭守方清空后，全体幸存攻击单位无额外成本进入目标格并夺取控制。
## extra_ids 为战后推进窗口拆出的拆分单位（OCS 20.0a：随母单位一同进格）。
static func _enter_target(next: Dictionary, current: Dictionary, data: Dictionary,
		extra_ids: Array = []) -> Dictionary:
	var target := str(current.get("target", ""))
	var actor := str(current.get("attacker", ""))
	var arrived_ids := []
	var entrants: Array = (current.get("attackers", []) as Array).duplicate()
	entrants.append_array(extra_ids)
	for raw: Variant in entrants:
		var unit_id := str(raw)
		if not next.opening.units.has(unit_id):
			continue
		var unit: Dictionary = next.opening.units[unit_id]
		if str(unit.get("hex", "")) == "":
			continue
		unit["hex"] = target
		arrived_ids.append(unit_id)
	var controls: Dictionary = next.opening.get("hexControl", {})
	if controls.has(target):
		controls[target] = actor
		next.opening.hexControl = controls
	# OCS 9.14b–f：战后推进进入目标格时同样结算夺取；空军基地按战后夺取表。
	var entered := CampaignCapture.resolve_entry(next, actor, target, arrived_ids, data, true)
	if not entered.ok:
		return entered
	next = entered.value
	if not arrived_ids.is_empty():
		CampaignExtenders.axis_entry(next, actor, [target])
	return Result.success(next)


## 进击：攻方幸存单位进入目标格，夺取控制键。
static func _advance_combat(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var combat: Variant = state.get("combat")
	if not combat is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat
	if str(current.get("step", "")) != "advance" or str(current.get("attacker", "")) != actor:
		return Result.failure("combat_advance_order", "当前不是进击窗口")
	if bool(current.get("attackerRetreated", false)):
		return Result.failure("combat_advance_retreated", "攻方以选项撤退后不能推进")
	var next: Dictionary = state.duplicate(true)
	var target := str(current.get("target", ""))
	if _occupied_by(next.opening.units, target, str(current.get("defender", ""))):
		return Result.failure("combat_advance_occupied", "目标格仍有守方，不能推进")
	# OCS 20.0a 第二窗口：战后推进前，攻方存活参战者可拆出拆分单位，随同进入目标格。
	var extra_ids: Array = []
	var orders: Variant = action.get("breakdowns", [])
	if orders is Array and not (orders as Array).is_empty():
		var departing: Array = []
		for raw_id: Variant in current.get("attackers", []):
			departing.append(str(raw_id))
		var split: Dictionary = CampaignBreakdown.detach_orders(next, actor, orders, departing, data)
		if not split.ok:
			return split
		next = split.value.state
		for entry: Dictionary in (split.value.created as Array):
			extra_ids.append(str(entry.get("id", "")))
	# TTW S08 p.53：单位不得进入敌方图缘补给源格；普通战斗可打，但不能推进进去。
	var defender_side := str(current.get("defender", _opponent(str(current.get("attacker", "")))))
	var enemy_sources: Array = data.get("view", {}).get("supplySources", {}).get(defender_side, [])
	var source_refusal: Variant = ScenarioJudges.supply_source_entry_refusal(
		str(data.get("scenarioId", "")), target, enemy_sources)
	if source_refusal is Dictionary:
		return Result.failure(str(source_refusal.get("code", "s08:enemy-supply-source-entry")),
			str(source_refusal.get("message", "单位不得进入敌方图缘补给源格")))
	# TTW 1.4c：战后推进每条伏尔加级河岸每阶段 ≤3 RE（跨阶段重置）。
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var ledger := {}
	var stored: Variant = state.get("volgaAdvance")
	if stored is Dictionary and str((stored as Dictionary).get("phase", "")) == str(state.get("cursor", {}).get("phase", "")):
		ledger = (stored as Dictionary).get("re", {}).duplicate()
	var entrants: Array = (current.get("attackers", []) as Array).duplicate()
	entrants.append_array(extra_ids)
	for raw_id: Variant in entrants:
		var id := str(raw_id)
		if not next.opening.units.has(id):
			continue
		var unit: Dictionary = next.opening.units[id]
		if str(unit.get("hex", "")) == "":
			continue
		if CampaignVolga.is_volga(graph, str(unit.get("hex", "")), target):
			var key := CampaignVolga.TerrainCost.edge_key(str(unit.get("hex", "")), target)
			var used := float(ledger.get(key, 0.0)) + float(unit.get("currentRe", unit.get("printedRe", 0.0)))
			if used > float(CampaignVolga.ADVANCE_RE_LIMIT):
				return Result.failure("combat_advance_volga", "跨伏尔加级河推进超过每阶段 3 RE")
			ledger[key] = used
	var entered := _enter_target(next, current, data, extra_ids)
	if not entered.ok:
		return entered
	next = entered.value
	# TTW 3.3a-D：敌战斗单位进入方面军 HQ 格时，立即位移到 5 格外的合法铁路格。
	CampaignFrontHq.enforce(next, data)
	# TTW 2.2b：苏军战斗单位进入航空队 HQ 10 格内时，立即移走。
	CampaignLuftflotte.enforce(next, data)
	if not ledger.is_empty():
		next["volgaAdvance"] = {"phase": str(state.get("cursor", {}).get("phase", "")), "re": ledger}
	elif stored != null:
		next.erase("volgaAdvance")
	# TTW 1.5b：可攻单位占桥端会清空对方修复进度。
	CampaignVolga.reconcile_repairs(next, data)
	next.erase("combat")
	return Result.success(next)


# ── 事实与工具 ───────────────────────────────────────────────────

static func _facts(unit: Dictionary, definitions: Dictionary, attacking: bool, terrain: String,
		frozen: bool, supplied: bool, proportional: bool = false) -> Dictionary:
	var face := _face_stats(unit, definitions)
	var factor := 0.0 if Modes.is_strategic(unit) else 1.0
	return {"attacking": attacking, "terrain": terrain, "frozen": frozen, "supplied": supplied,
		"enemyAntiTank": 0, "combatClass": str(unit.get("combatClass", "other")),
		"strength": int(face.get("attack", unit.get("strength", 0))),
		"printedRe": float(unit.get("printedRe", 0.0)), "stepsLost": int(unit.get("stepsLost", 0)),
		# §21.2：当前军力按军力点数（印刷步数）折算，没有 printedSteps 时退回印刷 RE。
		"printedSteps": int(unit.get("printedSteps", unit.get("printedRe", 0))),
		"proportionalLoss": proportional,
		"antiTank": int(unit.get("antiTank", 0)), "outOfSupply": unit.get("outOfSupply", false) == true,
		"artilleryDivision": false, "attackFactor": factor, "defenseFactor": factor}


## OCS v4.3 §5.4：DG 替代原有模式标记，保留放置时的朝向。
## TTW 3.3a-D：方面军 HQ 不受 DG 影响。
static func _disorganize(unit: Dictionary) -> void:
	if str(unit.get("side", "")) == "soviet" and str(unit.get("kind", "")) == "hq" \
			and str(unit.get("hqKind", "")) == "front":
		return
	unit["disorganized"] = true
	unit.erase("reserve")
	unit.erase("exploit")
	unit.erase("exploitRating")
	if Modes.is_strategic(unit):
		unit.erase("strat")
		unit["mode"] = "move"


static func _face_stats(unit: Dictionary, definitions: Dictionary) -> Dictionary:
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var move_face := Modes.is_strategic(unit) or str(unit.get("mode", "combat")) != "combat"
	var key := "moveStats" if move_face else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	return stats if stats is Dictionary else {}


static func _leader(ids: Array, units: Dictionary, data: Dictionary = {}) -> String:
	var best := ""
	var rating := -1
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		var value := CombatTerrain.combat_rating(unit, data)
		if value > rating:
			rating = value
			best = id
	return best


## OCS 9.10/9.11b：强制损失先截断到剩余步数；选项损失须在剩余额度内；
## 未以损失满足的选项转为撤退格数（9.12）。
## §9.10/§9.10a/§9.11b：强制损失截断、选项损失上限、"未吃满的选项折算撤退格"全在通规
## `combat_outcome.obligations`，本层只补一个"守方忽略选项"的入参。
static func _combat_result_obligations(result: Dictionary, available: int, ignore: bool,
		option_losses: int) -> Dictionary:
	return SeriesOutcome.obligations(result, available,
		{"ignoreOption": ignore, "optionLosses": option_losses})


## 玩家给定的承受顺序；缺省为 allocation（{unitId, steps}）或按 9.11c 自动均摊。
static func _loss_order(action: Dictionary, required: int, leader: String, remaining: Dictionary,
		ids: Array) -> Dictionary:
	var raw: Variant = action.get("lossOrder")
	if raw is Array:
		var order := []
		for item: Variant in raw:
			order.append(str(item))
		if order.size() != required:
			return Result.failure("combat_loss", "须恰好承受 %d 步损失" % required)
		return Result.success(order)
	var allocation: Variant = action.get("allocation")
	if allocation is Array:
		var counts := {}
		for item: Variant in allocation:
			if not item is Dictionary:
				return Result.failure("combat_loss", "损失分配格式不正确")
			var id := str((item as Dictionary).get("unitId", ""))
			counts[id] = int(counts.get(id, 0)) + int((item as Dictionary).get("steps", 0))
		var order := _order_from_counts(counts, leader, ids)
		if order.size() != required:
			return Result.failure("combat_loss", "须恰好承受 %d 步损失" % required)
		return Result.success(order)
	return Result.success(_default_loss_order(remaining, leader, required, ids))


## OCS 9.11c：从 AR 单位吃第一步，逐轮均摊。
static func _default_loss_order(remaining: Dictionary, leader: String, required: int,
		ids: Array) -> Array:
	var order := []
	var counts := {}
	if required > 0 and int(remaining.get(leader, 0)) <= 0:
		return []
	while order.size() < required:
		var best := ""
		if order.is_empty() and int(remaining.get(leader, 0)) > 0:
			best = leader
		else:
			var least := 999999
			for id: String in ids:
				if int(remaining.get(id, 0)) <= int(counts.get(id, 0)):
					continue
				var have := int(counts.get(id, 0))
				if have < least:
					least = have
					best = id
		if best == "":
			break
		order.append(best)
		counts[best] = int(counts.get(best, 0)) + 1
	return order


## 把分配计数还原为逐轮均摊顺序（第一轮 AR 单位在首位）。
static func _order_from_counts(counts: Dictionary, leader: String, ids: Array) -> Array:
	var maximum := 0
	for id: String in counts:
		maximum = maxi(maximum, int(counts[id]))
	var order := []
	for round_index in range(1, maximum + 1):
		var round_ids := []
		for id: String in ids:
			if int(counts.get(id, 0)) >= round_index:
				round_ids.append(id)
		if round_index == 1 and round_ids.has(leader):
			round_ids.erase(leader)
			round_ids.push_front(leader)
		order.append_array(round_ids)
	return order


## 枚举符合 9.11c 的分配方案（供守方选择哪枚挨打）；最多 8 条。
static func _candidate_allocations(remaining: Dictionary, leader: String, required: int,
		ids: Array) -> Array:
	var out := []
	if required <= 0:
		out.append({})
		return out
	_enumerate_allocations(remaining, leader, required, ids, {}, out)
	if out.is_empty():
		var order := _default_loss_order(remaining, leader, required, ids)
		var counts := {}
		for id: String in order:
			counts[id] = int(counts.get(id, 0)) + 1
		if not counts.is_empty():
			out.append(counts)
	return out


static func _enumerate_allocations(remaining: Dictionary, leader: String, required: int,
		ids: Array, counts: Dictionary, out: Array) -> void:
	if out.size() >= 8:
		return
	var placed := 0
	for id: String in counts:
		placed += int(counts[id])
	if placed == required:
		out.append(counts.duplicate())
		return
	var least := 999999
	for id: String in ids:
		if int(counts.get(id, 0)) < int(remaining.get(id, 0)):
			least = mini(least, int(counts.get(id, 0)))
	if least == 999999:
		return
	var eligible := []
	for id: String in ids:
		if int(counts.get(id, 0)) < int(remaining.get(id, 0)) \
				and int(counts.get(id, 0)) == least:
			eligible.append(id)
	if placed == 0 and eligible.has(leader):
		eligible = [leader]
	for id: String in eligible:
		counts[id] = int(counts.get(id, 0)) + 1
		_enumerate_allocations(remaining, leader, required, ids, counts, out)
		counts[id] = int(counts.get(id, 0)) - 1
		if counts[id] <= 0:
			counts.erase(id)
		if out.size() >= 8:
			return


## OCS 9.11c：AR 单位必须吃第一点；未人人一步前不得有单位吃第二点。
## 逐轮均摊判定在通规 combat_loss_order.gd，本层只保留 01 的错误码与未知单位提示。
static func _combat_loss_allocation(remaining: Dictionary, leader: String, order: Array,
		required: int) -> Dictionary:
	for raw: Variant in order:
		if not remaining.has(str(raw)):
			return Result.failure("combat_loss", "只能分配参战单位：%s" % str(raw))
	var validated := SeriesLossOrder.validate(remaining, leader, order, required)
	if not validated.get("ok", false):
		if str(validated.get("errorCode", "")) == "loss_order_leader":
			return Result.failure("combat_loss_leader", "损失须从 AR 单位开始，并恰好分配 %d 步" % required)
		return Result.failure("combat_loss_even", "未人人一步前任何单位不能吃第二步")
	return Result.success(validated.value.allocation)


## OCS 9.13b：进击标记资格——非突袭、战斗阶段、选项全吃损失、至多两处相邻出发格、逐单位 AR 达标且非 DG。
## §9.10d/§9.13b：进击资格判定在通规 `combat_outcome.exploit_eligibility`；
## 本层只提供盘面事实（在场单位、AR、DG）与相邻判定（mapGraph）。
static func _exploit_eligible(threshold: Variant, origins: Variant, ids: Array, units: Dictionary,
		data: Dictionary) -> Array:
	if not (threshold is int or threshold is float):
		return []
	var attackers := []
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		if str(unit.get("hex", "")) == "":
			continue
		attackers.append({"id": id, "rating": int(unit.get("actionRating", 0)),
			"disorganized": unit.get("disorganized") == true})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var adjacent := func(a: String, b: String) -> bool:
		return str(b) in (neighbors.get(str(a), []) as Array)
	return SeriesOutcome.exploit_eligibility({
		"threshold": threshold, "overrun": false, "combatPhase": true, "unmetOptions": 0,
		"origins": origins if origins is Array else [], "attackers": attackers}, adjacent)


static func _held_at_start(units: Dictionary) -> Dictionary:
	var held := {"axis": [], "soviet": []}
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var side := str(unit.get("side", ""))
		if held.has(side):
			held[side].append(hex)
	return held


## 8.1：记录本移动段开始时各单位的格，供“本阶段开始时就同堆”判定。
static func _origins_snapshot(units: Dictionary) -> Dictionary:
	var origins := {}
	for id: String in units:
		var hex := str(units[id].get("hex", ""))
		if hex != "":
			origins[id] = hex
	return {"moved": [], "zocNegated": [], "origins": origins}


static func _origins(ids: Array, units: Dictionary) -> Array:
	var out := []
	for id: String in ids:
		var hex := str(units.get(id, {}).get("hex", ""))
		if hex != "" and not out.has(hex):
			out.append(hex)
	return out


static func _has_spotter(state: Dictionary, side: String, target: String, neighbors: Dictionary) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) in (neighbors.get(target, []) as Array):
			return true
	return false


static func _phase_barraged(state: Dictionary, target: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	for record: Dictionary in state.get("barrageHistory", []):
		# 14.7d-A：低空扫射不占每格每阶段一次，同格还可以再承受一次常规轰炸。
		if record.get("hipShoot") == true:
			continue
		if int(record.get("turn", 0)) == int(state.get("turn", 1)) \
				and str(record.get("phasing", "")) == str(cursor.get("phasing", "")) \
				and str(record.get("phase", "")) == str(cursor.get("phase", "")) \
				and str(record.get("target", "")) == target:
			return true
	return false


## 10.0e-B：飞机每阶段只能轰炸一次。
static func _used_aircraft(state: Dictionary, piece_id: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	for record: Dictionary in state.get("barrageHistory", []):
		if int(record.get("turn", 0)) != int(state.get("turn", 1)) \
				or str(record.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(record.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		for raw: Variant in record.get("aircraft", []):
			if str(raw) == piece_id:
				return true
	return false


static func _used_re(state: Dictionary, unit_id: String) -> int:
	var cursor: Dictionary = state.get("cursor", {})
	var total := 0
	for record: Dictionary in state.get("barrageHistory", []):
		if int(record.get("turn", 0)) != int(state.get("turn", 1)) \
				or str(record.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(record.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		for battery: Dictionary in record.get("batteries", []):
			if str(battery.get("unitId", "")) == unit_id:
				total += int(battery.get("re", 1))
	return total


static func _distance(neighbors: Dictionary, from: String, to: String, limit: int) -> int:
	if from == to:
		return 0
	var queue := [[from, 0]]
	var seen := {from: true}
	while not queue.is_empty():
		var head: Array = queue.pop_front()
		var hex := str(head[0])
		var depth := int(head[1])
		if depth >= limit:
			continue
		for raw: Variant in neighbors.get(hex, []):
			var next := str(raw)
			if next == to:
				return depth + 1
			if seen.has(next):
				continue
			seen[next] = true
			queue.append([next, depth + 1])
	return limit + 1


static func _barrage_column(table: Dictionary, strength: int) -> int:
	var columns: Array = table.get("columns", [])
	for index: int in columns.size():
		var range := _range(str(columns[index]))
		if not range.is_empty() and strength >= int(range.min) and strength <= int(range.max):
			return index
	return columns.size() - 1


static func _range(label: String) -> Dictionary:
	var plain := RegEx.create_from_string("^(\\d+)$").search(label)
	if plain:
		var value := int(plain.get_string(1))
		return {"min": value, "max": value}
	var span := RegEx.create_from_string("^(\\d+)-(\\d+)$").search(label)
	if span:
		return {"min": int(span.get_string(1)), "max": int(span.get_string(2))}
	var more := RegEx.create_from_string("^(\\d+)\\+$").search(label)
	if more:
		return {"min": int(more.get_string(1)), "max": 999999}
	var less := RegEx.create_from_string("^(\\d+) or less$").search(label)
	if less:
		return {"min": -1, "max": int(less.get_string(1))}
	return {}


static func _barrage_shifts(density: float, terrain: String, hedgehog: int, spotter: bool) -> int:
	var density_shift := -1 if density <= 1.0 else (0 if density <= 3.0 else mini(ceili(density) - 3, 4))
	var category := CombatTerrain.combat_terrain_category(terrain)
	var terrain_shift := 0 if category == "Open" else (-2 if category == "Extr Close" else -1)
	return density_shift + terrain_shift + (-1 if hedgehog > 0 else 0) + (0 if spotter else -3)


static func _cell(table: Dictionary, row: int, column: int) -> String:
	var matrix: Array = table.get("matrix", [])
	if row < 0 or row >= matrix.size():
		return "-"
	var line: Array = matrix[row]
	if column < 0 or column >= line.size():
		return "-"
	return str(line[column])


static func _load_table(file_name: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path := (base + "/scripts/rules/series/data/tables/" + file_name).simplify_path()
	return Crt.load_table(path)


## 回合日期轨（TTW 半周轨）：数据包 `view.turnDates` 按回合号给日期；
## 缺表时退回"每回合 +1 天"，仅作无日历数据的兜底。
static func _next_date(date: String, turn: int, data: Dictionary) -> String:
	var view: Dictionary = data.get("view", {})
	var dates: Variant = view.get("turnDates", view.get("dates", []))
	if dates is Array and turn >= 1 and turn <= (dates as Array).size():
		var scheduled := str((dates as Array)[turn - 1])
		if scheduled != "":
			return scheduled
	return _next_date_plus_day(date)


static func _next_date_plus_day(date: String) -> String:
	var parts := date.split("-")
	if parts.size() != 3:
		return date
	var stamp := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]),
		"month": int(parts[1]), "day": int(parts[2]), "hour": 0, "minute": 0, "second": 0})
	var next := Time.get_datetime_dict_from_unix_time(stamp + 86400)
	return "%04d-%02d-%02d" % [int(next.year), int(next.month), int(next.day)]


static func _occupied_by(units: Dictionary, hex: String, side: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) == side \
				and unit.get("combat") == true:
			return true
	return false


static func _opponent(side: String) -> String:
	return "soviet" if side == "axis" else "axis"
