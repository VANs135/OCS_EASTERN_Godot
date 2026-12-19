extends RefCounted

## 剧本 01 战役回合的状态机（剧本专属部分）。
##
## 通用机械（提交收口、整备关闭、增援开局、预回合天气/事件、首回合跳表）
## 已上收 `campaign_turn_engine.gd`；本文件只剩三件剧本自己的东西：
##   ① 初设盘面的记录装配（哪一方、日期、战役层 VP/补员池/方面军）；
##   ② 命令分发顺序（跨阶段动作先接管，再按 cursor.phase 路由到各阶段模块）；
##   ③ 本剧本的条款落点（见 scenarios/01-dnepr-battles/rules.gd）。
## 日程段之后的补给表/补员/移动仍未迁移。

const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const OpeningAlerts := preload("res://works/third-winter/rules/opening_alerts.gd")
const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")
const CampaignTurnEngine := preload("res://works/third-winter/rules/campaign_turn_engine.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const CampaignPanzerLoss := preload("res://works/third-winter/rules/campaign_panzer_loss.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignFrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const CampaignFormationBounds := preload("res://works/third-winter/rules/campaign_formation_bounds.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignAgs := preload("res://works/third-winter/rules/campaign_ags.gd")
const CampaignLuftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const CampaignRvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")
const CampaignSupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const CampaignReaction := preload("res://works/third-winter/rules/campaign_reaction.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignSetup := preload("res://works/third-winter/rules/campaign_setup.gd")
const CampaignOverrun := preload("res://works/third-winter/rules/campaign_overrun.gd")
const Transport := preload("res://works/third-winter/rules/transport_points.gd")
const CampaignExtenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const CampaignKampfgruppe := preload("res://works/third-winter/rules/campaign_kampfgruppe.gd")
const CampaignFortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const CampaignEvents := preload("res://works/third-winter/rules/campaign_events.gd")
const CampaignInitiative := preload("res://works/third-winter/rules/campaign_initiative.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const Rumania := preload("res://works/third-winter/rules/campaign_rumania.gd")
const ReplacementBank := preload("res://works/third-winter/rules/campaign_replacement_bank.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignAirPlacement := preload("res://works/third-winter/rules/campaign_air_placement.gd")
const CampaignSetupChoice := preload("res://works/third-winter/rules/campaign_setup_choice.gd")
const CampaignAirRefit := preload("res://works/third-winter/rules/campaign_air_refit.gd")
const CampaignAirOperations := preload("res://works/third-winter/rules/campaign_air_operations.gd")
const CampaignAirfieldWork := preload("res://works/third-winter/rules/campaign_airfield_work.gd")
const CampaignHedgehogs := preload("res://works/third-winter/rules/campaign_hedgehogs.gd")
const HexControl := preload("res://scripts/rules/series/hex_control.gd")
const TTWStacking := preload("res://works/third-winter/rules/stacking.gd")

const SKIP_SUPPLY := "skip-campaign-supply-tables"
const SKIP_REPLACEMENTS := "skip-campaign-replacement-tables"
const REFIT_ACTION := "complete-campaign-refit"
const REINFORCEMENT_OPENING_ACTION := "complete-campaign-reinforcement-opening"
## TTW S02 p.11 的跳表出处，记账时要落下。
const SKIP_SOURCE := "TTW S02 p.11"


## 席位、起始日期、总回合、首回合天气与 VP 全在数据包（`view.scenario` / `view.firstTurn`）；
## 本函数不再持有任何剧本字面，缺数据就干净拒绝，免得代码里再藏一份"第二真相"。
static func create_record(facts: Dictionary, seed: float, campaign_data: Dictionary = {}) -> Dictionary:
	var scenario_cfg: Dictionary = campaign_data.get("view", {}).get("scenario", {})
	var first_turn: Dictionary = campaign_data.get("view", {}).get("firstTurn", {})
	if scenario_cfg.is_empty() or first_turn.is_empty():
		return Result.failure("campaign_setup_missing", "初设缺少 view.scenario / view.firstTurn")
	var scenario_id := str(campaign_data.get("scenarioId", facts.get("scenarioId", "")))
	if scenario_id == "":
		return Result.failure("campaign_setup_missing", "初设缺少剧本号")
	var seat := str(scenario_cfg.get("first", ""))
	if seat != "axis" and seat != "soviet":
		return Result.failure("campaign_setup_invalid", "先手方必须是 axis 或 soviet")
	var date := str(first_turn.get("date", ""))
	var campaign_block: Dictionary = campaign_data.get("campaign", campaign_data)
	var alert_state_result := _opening_alert_state(facts, campaign_data, seed)
	if not alert_state_result.ok:
		return alert_state_result
	var alert_state: Dictionary = alert_state_result.value
	var opening := {
		"seat": seat,
		"rng": {},
		"units": alert_state.units,
		"pieces": facts.pieces,
		"lossChoices": facts.get("lossChoices", []),
		"drawnAlerts": alert_state.drawn,
		"availableAlerts": alert_state.remaining,
		"dumps": facts.dumps,
		"airBases": facts.get("airBases", []),
		"hedgehogs": facts.get("hedgehogs", []),
		"fortresses": _opening_fortresses(facts, campaign_data),
		"rvgkMarkers": facts.get("rvgkMarkers", {}),
		"kgMarkers": facts.get("kgMarkers", {}),
		"railheads": facts.get("railheads", []),
		"hexControl": _opening_control(facts, campaign_data),
		"weather": facts.get("weather", {"ground": "dry", "flight": "normal"}),
		"first": seat,
	}
	var optional_rules := OptionalRules.seed(facts.get("optionalRules", []), campaign_data)
	var state := {
		"kind": "campaign",
		"turn": 1,
		"when": {"date": date, "scenarioId": scenario_id},
		"opening": opening,
		"cursor": {"phase": "setup"},
		"setup": {"done": {"axis": false, "soviet": false}},
		"rng": Rng.create_rng_state(seed),
		"weather": null,
		"weatherHistory": CampaignWeather.initial_history(),
		"preTurnRolls": [],
		"ferries": [],
		"optionalRules": optional_rules,
		"supplyDumps": _opening_dumps(facts.get("dumps", {})),
		"campaign": {
			"replacementPools": ReplacementBank.initial(campaign_block.get("replacementPools", {})),
			"fronts": (campaign_block.get("fronts", []) as Array).duplicate(true),
			"barrageMarkers": (campaign_block.get("barrageMarkers", []) as Array).duplicate(true),
			"vp": CampaignVictory.initial(int(facts.get("vp", 0)), campaign_block.get("vp", {}))},
		"totalTurns": int(scenario_cfg.get("turns", 0)),
	}
	# 剧本 Set-Up Information 的「Rail Cap」；07 的「Rail Cap: None」用 noRailCap 记成 0/0。
	var rail_cap: Variant = scenario_cfg.get("railCap")
	if rail_cap is Dictionary:
		state["railCap"] = (rail_cap as Dictionary).duplicate(true)
	elif bool(scenario_cfg.get("noRailCap", false)):
		state["railCap"] = {"axis": 0.0, "soviet": 0.0}
	# 剧本 Set-Up Information 的伏尔加桥初始桥况（02 p.11：D35.13 完好、D25.04 被毁、其余已由苏军修复）。
	var volga_bridges: Variant = scenario_cfg.get("volgaBridges")
	if volga_bridges is Dictionary:
		state["volgaBridges"] = (volga_bridges as Dictionary).duplicate(true)
	# 剧本 Set-Up Information 直接声明河面为 “Ice”（02 p.11：The Dnepr River is "Ice"）：
	# 冰情按已满足三回合冻结起步，之后仍由 1.4b 的连续计数决定解冻。
	if bool(scenario_cfg.get("riverIce", false)):
		state["weatherHistory"] = CampaignWeather.ice_history()
	# TTW 2.1b / 3.1b：原文只写 any air base 的飞机先留在待放置池，由玩家在初设时落位。
	var air_pool := _opening_air_pool(facts)
	if not air_pool.is_empty():
		state["airPool"] = air_pool
	var setup_choices: Variant = facts.get("setupChoices")
	if setup_choices is Array and not (setup_choices as Array).is_empty():
		state["setupChoices"] = (setup_choices as Array).duplicate(true)
		state["setupChoicePlaced"] = []
	CampaignExtenders.seed_special(state, facts.get("steHexes", []), campaign_data)
	var formation_checked := CampaignFormationBounds.validate(state, campaign_data)
	if not formation_checked.ok:
		return formation_checked
	return Result.success(CommandLog.create_record(state))


## `opening.pool` 同时装警戒营与「any air base」的飞机：这里只挑飞机，其余留给 2.4b。
static func _opening_air_pool(facts: Dictionary) -> Array:
	var result := []
	for raw: Variant in (facts.get("pool", []) as Array):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if not str(row.get("definition", "")).begins_with("aircraft:"):
			continue
		var entry := row.duplicate(true)
		# 初设阵列按原始池序铺卡，落位/回手都回原格，不重排（v32 飞机阵列卡）。
		entry["setupOrder"] = result.size()
		result.append(entry)
	return result


## TTW 2.4a：要塞城的唯一证据是开局盘上放了要塞单位（`abilities` 含 `fortress_defense`），
## 城名与全部城格取自 `mapGraph.cities`；01 的 Poltava / Homostayivka 另在
## `opening.fortresses` 显式登记，按城名去重后一并保留。
static func _opening_fortresses(facts: Dictionary, campaign_data: Dictionary) -> Array:
	var result := []
	var seen := {}
	for raw: Variant in (facts.get("fortresses", []) as Array):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var name := str(row.get("city", ""))
		if name == "" or seen.has(name):
			continue
		seen[name] = true
		result.append(row.duplicate(true))
	var cities_value: Variant = campaign_data.get("view", {}).get("mapGraph", {}).get("cities", {})
	if not cities_value is Dictionary:
		return result
	var by_name := {}
	for hex: String in (cities_value as Dictionary):
		var info: Variant = (cities_value as Dictionary)[hex]
		if not info is Dictionary:
			continue
		var level := str((info as Dictionary).get("level", ""))
		if level != "Major City" and level != "Minor City":
			continue
		var city := str((info as Dictionary).get("name", ""))
		if city == "":
			continue
		if not by_name.has(city):
			by_name[city] = []
		(by_name[city] as Array).append(hex)
	var placed := {}
	for id: String in (facts.get("units", {}) as Dictionary):
		var unit: Variant = (facts.get("units", {}) as Dictionary)[id]
		if not unit is Dictionary:
			continue
		var abilities: Variant = (unit as Dictionary).get("abilities", [])
		if not abilities is Array or not (abilities as Array).has("fortress_defense"):
			continue
		placed[str((unit as Dictionary).get("hex", ""))] = true
	for city: String in by_name:
		if seen.has(city):
			continue
		var hexes: Array = by_name[city]
		var hit := false
		for hex: Variant in hexes:
			if placed.has(str(hex)):
				hit = true
				break
		if not hit:
			continue
		seen[city] = true
		result.append({"city": city, "hexes": hexes.duplicate(), "sinceTurn": 1})
	return result


## 战役包若带警戒营池，返回池库存；01–07 的开局抽取由 _opening_alert_state 扣减。
## 01–07 的 `opening.pool` 是普通补员池，只挑 id/definition 属警戒营的条目。
static func _opening_alerts(campaign_data: Dictionary) -> Array:
	var opening: Dictionary = campaign_data.get("opening", {})
	var profiles := _alert_profiles(campaign_data)
	for key: String in ["alertPool", "pool"]:
		var raw: Variant = opening.get(key, [])
		if not raw is Array:
			continue
		var kept := []
		for entry: Variant in raw:
			if not entry is Dictionary:
				continue
			var definition := str((entry as Dictionary).get("definition", ""))
			var id := str((entry as Dictionary).get("id", ""))
			if definition == "":
				continue
			if id.to_lower().contains("alert") or profiles.has(definition):
				kept.append((entry as Dictionary).duplicate(true))
		if not kept.is_empty():
			return kept
	return []


static func _alert_profiles(campaign_data: Dictionary) -> Dictionary:
	var profiles := {}
	var opening: Dictionary = campaign_data.get("opening", {})
	var deployment: Dictionary = campaign_data.get("deployment", {})
	for source: Variant in [opening.get("alertProfiles", {}), deployment.get("alertProfiles", {})]:
		if source is Dictionary:
			profiles.merge((source as Dictionary).duplicate(true), true)
	return profiles


## 01–07 的随机警戒位在 `opening.alertDraws` 里，按印刷格直接落子；
## 08/09 各自有 opening.gd，不走这里，避免同一本剧本抽两次。
static func _opening_alert_state(facts: Dictionary, campaign_data: Dictionary, seed: float) -> Dictionary:
	var units: Dictionary = (facts.get("units", {}) as Dictionary).duplicate(true)
	var draws: Variant = facts.get("alertDraws", [])
	if not draws is Array or draws.is_empty():
		return Result.success({"units": units, "drawn": [], "remaining": _opening_alerts(campaign_data)})
	var pool := _opening_alerts(campaign_data)
	if pool.is_empty():
		return Result.failure("campaign_alert_pool", "初设有 Alert 抽取位置，但警戒营池为空")
	var profiles := _alert_profiles(campaign_data)
	if profiles.is_empty():
		return Result.failure("campaign_alert_profile", "初设缺少警戒营算子档案")
	var outcome := OpeningAlerts.draw_at(Rng.create_rng_state(seed), pool, draws, profiles)
	if not outcome.ok:
		return outcome
	for id: String in outcome.value.units:
		if units.has(id):
			return Result.failure("campaign_alert_duplicate", "警戒营算子编号与初设重复：%s" % id)
		units[id] = outcome.value.units[id]
	return Result.success({"units": units, "drawn": outcome.value.drawn, "remaining": outcome.value.remaining})


## §13.3h：控制只落聚落这一层（城市/村镇），铁路不存在占领，通行按轨距与 ZOC 判。
## 数据包给了显式控制就照用；没给的（02–07）按开局战线默认占领，再由当前占领覆盖。
static func _opening_control(facts: Dictionary, campaign_data: Dictionary) -> Dictionary:
	var declared: Dictionary = facts.get("hexControl", {})
	if not declared.is_empty():
		return declared
	var graph: Dictionary = campaign_data.get("view", {}).get("mapGraph", {})
	if graph.is_empty():
		return {}
	var settle := HexControl.settlements(graph)
	return HexControl.overlay(
		HexControl.seed(graph, facts.get("units", {}), settle.keys(), {}),
		facts.get("units", {}), settle)


## 初设补给站与战役层 side→格→T 记账同源；空表会让后续补给规则看不到开局存量。
## 离图空军盒（location=off-map + box）记在 `off-map-air:<box>` 键，不因无 hex 而丢失。
static func _opening_dumps(dumps: Dictionary) -> Dictionary:
	var result := {"axis": {}, "soviet": {}}
	for _id: String in dumps:
		var dump: Variant = dumps[_id]
		if not dump is Dictionary:
			continue
		var side := str((dump as Dictionary).get("side", ""))
		var hex := str((dump as Dictionary).get("hex", ""))
		if hex == "" and str((dump as Dictionary).get("location", "")) == "off-map":
			var box := str((dump as Dictionary).get("box", ""))
			if box != "":
				hex = "off-map-air:%s" % box
		if (side != "axis" and side != "soviet") or hex == "":
			continue
		result[side][hex] = int(result[side].get(hex, 0)) + int((dump as Dictionary).get("tokens", 0))
	return result


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return CampaignTurnEngine.submit(record, seat, command, data, {
		"apply": func(state: Dictionary, actor: String, action: Dictionary, payload: Dictionary) -> Dictionary:
			var settled := _apply(state, actor, action, payload)
			if settled.ok and action.get("type") not in [CampaignMovement.TYPE_MOVE, Transport.CAMPAIGN_REPACK]:
				var progress: Variant = settled.value.get("groundMovement")
				if progress is Dictionary:
					progress.erase("activeTransport")
			return settled,
		"victory": {
			"score": Callable(CampaignVictory, "score"),
			"sudden_death": Callable(CampaignVictory, "sudden_death"),
			"finish": Callable(CampaignVictory, "finish"),
		} if CampaignVictory.uses_campaign_points(data) else {},
	})


## 只接预回合、飞机整备关闭、增援与移动；后续阶段仍未迁移。
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	return _apply(state, actor, action, data)


## 分发顺序即剧本条款优先级：跨阶段动作先接管，再按 cursor 路由。
static func _apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	var cursor: Dictionary = state.get("cursor", {})
	# OCS v4.3 §9.14c：待决的进格夺取由原属方安排"哪些被夺取、哪些被转移"，
	# 窗口不结清前其它命令一律拒绝（与 5.7b 的守方补给同构）。
	var capture_pending: Variant = state.get("capturePending")
	if capture_pending is Array and not (capture_pending as Array).is_empty():
		if kind != CampaignCapture.TYPE_SETTLE:
			return Result.failure("capture_pending", "先安排进格夺取的位移")
		return CampaignCapture.settle(state, actor, action, data)
	if kind == CampaignCapture.TYPE_SETTLE:
		return CampaignCapture.settle(state, actor, action, data)
	# OCS 20.0d：阶段末吸收窗口是阻塞态——窗口在盘时只有 absorb-campaign-breakdown 能过。
	if state.get("breakdownAbsorb") is Dictionary:
		if kind != CampaignBreakdown.TYPE_ABSORB:
			return Result.failure("breakdown_absorb_pending", "先吸收同格的拆分单位")
		return CampaignBreakdown.absorb(state, actor, action, data)
	if kind == CampaignBreakdown.TYPE_ABSORB:
		return CampaignBreakdown.absorb(state, actor, action, data)
	# OCS ch.14 / TTW 1.3、2.2c–d、3.2：扫荡、运输破坏、转场、空运、空投及其应答状态机。
	# 战斗轰炸/贴地射击仍走 CampaignCombat；这里只接管非轰炸任务与空投计划。
	if CampaignAirOperations.handles(kind):
		return CampaignAirOperations.apply(state, actor, action, data)
	if state.get("airMission") is Dictionary or state.get("airfieldCapacityChoice") is Dictionary:
		return Result.failure("air_mission_pending", "先完成当前空军任务或基地超容选择")
	var combat: Variant = state.get("combat")
	if combat is Dictionary and combat.get("step") == "defender-supply":
		return CampaignCombat.apply(state, actor, action, data) if kind == CampaignCombat.TYPE_DEFENSE_SUPPLY \
			else Result.failure("combat_pending", "先选择守方战斗补给")
	if combat is Dictionary and kind in [CampaignCombat.TYPE_RESOLVE, CampaignCombat.TYPE_DEFENDER_OPTION,
			CampaignCombat.TYPE_ADVANCE]:
		return CampaignCombat.apply(state, actor, action, data)
	# OCS v4.3 §4.8a — 超堆叠拥有者自选消灭单位至 10 RE；增援阶段除外。
	if kind == TTWStacking.TYPE_REDUCE:
		return TTWStacking.reduce_overstack(state, actor, action)
	match kind:
		FrontBarrage.ASSIGN:
			return FrontBarrage.assign(state, actor, action, data)
		FrontBarrage.PLACE:
			return FrontBarrage.place(state, actor, action, data)
		FrontBarrage.CLOSE:
			return FrontBarrage.close(state, actor, data)
	if kind in [SKIP_SUPPLY, SKIP_REPLACEMENTS]:
		if kind == SKIP_REPLACEMENTS and Rumania.due(state, actor):
			return Result.failure("rumania_check_required", "先掷本回合的罗马尼亚崩溃检查")
		# 固定补员只有在真有 Pax 可领时才挡跳表；07 的 fixedPax 已按原文清掉。
		if kind == SKIP_REPLACEMENTS and int(CampaignReinforcement.rules(data, actor).get("fixedPax", 0)) > 0:
			return Result.failure("campaign_skip_not_due", "请按剧本领取固定补员")
		var which := "supply" if kind == SKIP_SUPPLY else "replacements"
		return CampaignTurnEngine.skip_first_turn_tables(state, actor, which, data, SKIP_SOURCE)
	if kind == "roll-campaign-supply" and first_turn_skip(data, state, "supply"):
		return Result.failure("campaign_supply_first_turn", "首回合补给已在初设中部署")
	if kind == "roll-campaign-replacements" and first_turn_skip(data, state, "replacements") \
			and int(CampaignReinforcement.rules(data, actor).get("fixedPax", 0)) <= 0:
		return Result.failure("campaign_replacement_first_turn", "本剧本首回合跳过补员表")
	# TTW 3.5a 标记铁路移动：属移动阶段的铁路调度，不受地面移动段顺序约束，先接管。
	if kind == CampaignRvgk.TYPE_MARKER_MOVE:
		return CampaignRvgk.marker_move(state, data, str(action.get("boxId", "")),
			action.get("path", []))
	# TTW 3.3b：方面军边界与 Army HQ 最低编成；边界在苏军增援阶段一次提交。
	if kind == CampaignFrontBoundary.TYPE_SET:
		return CampaignFrontBoundary.apply(state, actor, action, data)
	# TTW 3.3c–e：方面军姿态切换只在苏军增援阶段的首/尾窗口开放，先在阶段路由前接管。
	if kind == CampaignPosture.TYPE_CHANGE:
		return CampaignPosture.apply(state, actor, action, data)
	# TTW 2.4a 要塞宣布可在敌方移动段立即执行，故在阶段路由之前接管。
	if kind == CampaignFortress.TYPE_DECLARE:
		return CampaignFortress.apply(state, actor, action, data)
	# 剧本专规（07 的 1 Pz A HQ 一次性转移）跨阶段路由前接管，校验仍看 cursor。
	if kind == CampaignScenarioRules.TYPE_RELOCATE_HQ:
		return CampaignScenarioRules.apply(state, actor, action, data)
	# 剧本 03 p.22：初设阶段苏军玩家自选进攻方面军；校验在模块内看 cursor。
	if kind == CampaignScenarioRules.TYPE_CHOOSE_POSTURE:
		return CampaignScenarioRules.apply_posture_choice(state, actor, action, data)
	# TTW 2.2b：航空队 HQ 每局一次的补给投放，只在轴心移动阶段；在阶段路由前接管。
	if kind == CampaignLuftflotte.TYPE_PLACE_SUPPLY:
		return CampaignLuftflotte.place_supply(state, actor, action, data)
	# TTW 2.3a：Kessel HQ 在轴心增援阶段放置/移走，返还计时由模块自管；先于增援路由接管。
	if kind in [CampaignKessel.TYPE_PLACE, CampaignKessel.TYPE_REMOVE]:
		return CampaignKessel.apply(state, actor, action, data)
	# OCS 8.0 突袭与 TTW 2.4e KG 反应跨阶段（移动/反应/进击），在阶段路由之前接管。
	if kind == CampaignOverrun.TYPE_OVERRUN:
		return CampaignOverrun.apply(state, actor, action, data,
			str(cursor.get("phase", "")) == "reaction")
	if kind in [CampaignKampfgruppe.TYPE_ROLL, CampaignKampfgruppe.TYPE_CLAIM,
			CampaignKampfgruppe.TYPE_PLACE, CampaignKampfgruppe.TYPE_RECALL,
			CampaignKampfgruppe.TYPE_SUPPLY]:
		return CampaignKampfgruppe.apply(state, actor, action, data)
	# TTW 1.5/1.5a：渡口操作由舟桥模块按移动阶段校验，不随阶段路由落到战斗。
	if kind in [CampaignVolga.TYPE_DEPLOY_FERRY, CampaignVolga.TYPE_REMOVE_FERRY]:
		return CampaignMovement.apply(state, actor, action, data)
	if kind in [CampaignPanzerLoss.TYPE_ROLL, CampaignPanzerLoss.TYPE_CHOOSE]:
		return CampaignPanzerLoss.apply(state, actor, action, data)
	# TTW 2.1b / 3.1b 的飞机进驻只在初设阶段，跨阶段路由前先接管好给出明确拒绝。
	if kind == CampaignAirPlacement.TYPE:
		return CampaignAirPlacement.apply(state, actor, action, data)
	if kind == CampaignAirPlacement.TYPE_RETURN:
		return CampaignAirPlacement.return_to_pool(state, actor, action, data)
	# 初设信息里的 SP / 运输点 / Hedgehog / 任意方面军 HQ 单位：只在初设阶段自由落位。
	if kind == CampaignSetupChoice.TYPE:
		return CampaignSetupChoice.apply(state, actor, action, data)
	# 通规 15.1：飞机整备阶段逐基地整备；阶段判定在模块内，这里先接管给出明确拒绝。
	if kind == CampaignAirRefit.TYPE:
		return CampaignAirRefit.apply(state, actor, action, data)
	# TTW 2.2h：轴心在移动阶段修/降空军基地或简易跑道；阶段判定在模块内。
	if kind == CampaignAirfieldWork.TYPE:
		return CampaignAirfieldWork.apply(state, actor, action, data)
	# TTW 1.1b + OCS 16.0b–c：移动阶段构筑/拆除环形工事（战役态适配层，阶段与上限在模块内）。
	if kind == CampaignHedgehogs.TYPE:
		return CampaignHedgehogs.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "setup":
		return CampaignSetup.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "aircraft-refit":
		return CampaignTurnEngine.complete_refit(state, actor, kind, data, REFIT_ACTION,
			func(next: Dictionary, caller: String, payload: Dictionary) -> void:
				FrontBarrage.recover(next, caller, payload))
	if str(cursor.get("phase", "")) == "reinforcement":
		if str(state.get("reinforcement", {}).get("stage", "")) in ["ordinary", "closing"]:
			return CampaignReinforcement.apply(state, actor, action, data)
		if kind == REINFORCEMENT_OPENING_ACTION:
			var advanced := state.duplicate(true)
			# TTW 3.3e 卡面：Move right one box during the Reinforcement Phase of each
			# Soviet Player Turn。只有苏军增援阶段推进姿态计时；轴心增援阶段开局不动。
			if actor == "soviet":
				CampaignPosture.advance_posture(advanced)
			return CampaignTurnEngine.close_reinforcement_opening(advanced, actor, kind,
				REINFORCEMENT_OPENING_ACTION)
		return CampaignTurnEngine.close_reinforcement_opening(state, actor, kind,
			REINFORCEMENT_OPENING_ACTION)
	if str(cursor.get("phase", "")) == "movement":
		# TTW 2.3c D：AGS 的 1 SP 装车/卸货，先于铁路与地面移动接管。
		if kind in [CampaignAgs.TYPE_LOAD_SUPPLY, CampaignAgs.TYPE_PLACE_SUPPLY]:
			return CampaignAgs.apply_supply(state, actor, action, data)
		# OCS §13.3：铁路运输的登车/运行/卸货只活在移动阶段，先于普通地面移动接管。
		if kind in [CampaignRailTransport.TYPE_LOAD, CampaignRailTransport.TYPE_MOVE,
				CampaignRailTransport.TYPE_UNLOAD]:
			return CampaignRailTransport.apply(state, actor, action, data)
		if state.get("movementSegment") == "barrage" and kind in [
				CampaignCombat.TYPE_BARRAGE, CampaignCombat.TYPE_BARRAGE_TERRAIN,
				CampaignCombat.TYPE_BARRAGE_LOSS, CampaignCombat.TYPE_AIR_FLAK]:
			return CampaignCombat.apply(state, actor, action, data)
		# OCS 14.7d：低空扫射就在移动环节打，不占该格每阶段一次的常规轰炸名额，
		# 所以移动段也要把轰炸命令交给轰炸模块，不能落到地面移动。
		if CampaignCombat.hip_shoot_route_open(state, action):
			return CampaignCombat.apply(state, actor, action, data)
		# OCS 20.0a 第一窗口：开始移动时拆出 1 RE 拆分单位（窗口校验在模块内）。
		if kind == CampaignBreakdown.TYPE_DETACH:
			return CampaignBreakdown.detach(state, actor, action, data)
		if kind in [CampaignFuel.TYPE_FUEL, CampaignFuel.TYPE_FORMATION_FUEL]:
			return CampaignFuel.apply(state, actor, action, data)
		return CampaignMovement.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "supply":
		return CampaignSupplyStage.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "reaction":
		# OCS 12.5c：反应阶段照样要付油——先接管燃料补给，其余交反应阶段。
		if kind in [CampaignFuel.TYPE_FUEL, CampaignFuel.TYPE_FORMATION_FUEL]:
			return CampaignFuel.apply(state, actor, action, data)
		return CampaignReaction.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) in ["combat", "exploitation", "cleanup"]:
		# OCS 12.5c：进击移动同样要先付油（战斗与清理阶段由燃料模块自己拒绝）。
		if kind in [CampaignFuel.TYPE_FUEL, CampaignFuel.TYPE_FORMATION_FUEL]:
			return CampaignFuel.apply(state, actor, action, data)
		return CampaignCombat.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) != "pre-turn":
		return Result.failure("campaign_preturn_closed", "预回合已经结束")
	match kind:
		"determine-campaign-weather":
			return _weather(state, data)
		"roll-campaign-event":
			return CampaignTurnEngine.event_step(state, str(state.get("opening", {}).get("seat", "")))
		CampaignEvents.TYPE_RESOLVE:
			return CampaignEvents.apply(state, actor, action, data)
		CampaignInitiative.TYPE_ROLL, CampaignInitiative.TYPE_ELECT:
			return CampaignInitiative.apply(state, actor, action, data)
		_:
			return Result.failure("campaign_action_unavailable", "这项战役操作尚未迁移")


## 天气终局：1.8 只写立即结束，剧本 01 指定按 5.0 的 campaign VP 判定胜负。
static func _weather(state: Dictionary, data: Dictionary = {}) -> Dictionary:
	return CampaignTurnEngine.weather_step(state, data,
		func(next: Dictionary) -> Dictionary:
			return CampaignVictory.finish_at_end(next, data, "april-mud"),
		bool(data.get("view", {}).get("scenario", {}).get("randomEvents", true)),
		CampaignVictory.uses_campaign_points(data))


## TTW S02 p.11：26 Jan 双方不掷普通补给表与补员表；盘面 SP 已就位。
static func first_turn_skip(data: Dictionary, state: Dictionary, which: String) -> bool:
	return CampaignTurnEngine.first_turn_skip(data, state, which)
