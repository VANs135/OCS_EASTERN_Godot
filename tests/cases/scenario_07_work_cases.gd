extends RefCounted

## 剧本 07「胡贝口袋」作品层：开局包、初设收口、首回合冻结、全程进攻方面军与无随机事件。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const Rules := preload("res://works/third-winter/scenarios/07-hubes-pocket/hube_rules.gd")
const FrontBounds := preload("res://works/third-winter/scenarios/07-hubes-pocket/front_bounds.gd")
const CampaignFrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const PACK := "works/third-winter/data/packs/07-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _pack(expect)
	if data.is_empty():
		return
	_test_pack(data, expect)
	_test_setup_and_weather(data, expect)
	_test_rules(data, expect)
	_test_movement_bounds(data, expect)
	_test_front_bounds(data, expect)


static func _pack(expect: Callable) -> Dictionary:
	var text := FileAccess.get_file_as_string(PACK)
	var parsed: Variant = JSON.parse_string(text)
	var ok := parsed is Dictionary
	expect.call(ok, "07 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "07-hubes-pocket", "07 包标识")
	expect.call((data.get("hexIds", []) as Array).size() == 2232, "07 包覆盖 A 图 2232 格")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 281, "07 导出 281 枚地面算子")
	expect.call((data.opening.get("pieces", []) as Array).is_empty(), "07 无在盘飞机")
	expect.call((data.opening.get("pool", []) as Array).size() == 31, "07 保留 31 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 15, "07 空军基地标记 15 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 1, "07 环形工事标记 1 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 6, "07 铁路端点 6 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 267, "07 盘面补给合计 267T（66 SP×4 + 3T 计数器/基地补给）")
	expect.call(int(data.opening.get("turns", 0)) == 8, "07 回合数 8")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "freeze", "07 首回合冻结")
	expect.call(str(data.opening.get("weather", {}).get("flight", "")) == "limited", "07 首回合有限飞行")
	expect.call(str(data.opening.get("first", "")) == "soviet", "07 苏军先手")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 2, "07 两个苏军方面军")
	expect.call(int(campaign.fronts[0].get("front", 0)) == 1, "07 第 1 方面军在场")
	expect.call(bool(campaign.fronts[0].get("alwaysOffensive", false)), "07 第 1 方面军全程进攻")
	expect.call(int(campaign.fronts[1].get("front", 0)) == 2, "07 第 2 方面军在场")
	expect.call(bool(campaign.fronts[1].get("alwaysOffensive", false)), "07 第 2 方面军全程进攻")
	expect.call((campaign.get("barrageMarkers", []) as Array).is_empty(), "07 不使用炮兵弹幕标记")
	expect.call(int(campaign.get("vp", {}).get("start", -1)) == 0, "07 不以 VP 开局")
	var scenario: Dictionary = data.view.scenario
	expect.call(str(scenario.get("first", "")) == "soviet", "07 视图声明苏军先手")
	expect.call(bool(scenario.get("randomEvents", true)) == false, "07 视图声明不用随机事件")
	expect.call(bool(scenario.get("firstTurnSkips", {}).get("supply", false)), "07 首回合不收 SP")
	expect.call((scenario.get("noReplacementSides", []) as Array) == ["soviet"], "07 视图声明苏军无补员、轴心仍有 1 Pax")
	expect.call(bool(scenario.get("noRvGK", false)), "07 视图声明无 RVGK")
	expect.call(bool(scenario.get("noRailCap", false)), "07 视图声明无铁路容量")
	expect.call(int(scenario.get("movementBounds", {}).get("northOfRow", 0)) == 25, "07 禁止进入 xx.25 以北")
	expect.call((scenario.get("movementBounds", {}).get("dnestr", []) as Array).size() == 2, "07 登记 Dnestr 南界")
	expect.call(int(scenario.get("victory", {}).get("startQualifyingUnits", 0)) == 76, "07 胜利基线 76 个合格单位")
	expect.call((scenario.get("fortresses", []) as Array) == ["A14.22"], "07 仅 Tarnopol 要塞")
	expect.call((scenario.get("offMapAir", {}).get("hexes", []) as Array).size() == 2, "07 两个地图外空军基地")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 27.0)
	expect.call(opened.ok, "07 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "07 开局停在初设")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "07 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "07 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "07 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "07 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "freeze", "07 首回合地面冻结")
	expect.call(str(state.weather.get("flight", "")) == "limited", "07 首回合有限飞行")
	expect.call(str(state.cursor.get("phase", "")) == "aircraft-refit", "07 无随机事件直接进入整备")
	expect.call(int(state.get("totalTurns", 0)) == 8, "07 状态机回合上限 8")
	expect.call(str(state.when.get("scenarioId", "")) == "07-hubes-pocket", "07 状态空军基地景号")
	expect.call(Campaign.first_turn_skip(data, {"turn": 1}, "supply"), "07 首回合跳过补给表")
	var refit: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "complete-campaign-refit"}})
	expect.call(refit.ok, refit.get("errorMessage", "07 首回合整备可收口"))
	if not refit.ok:
		return
	var boundary_view: Dictionary = session.view()
	var control: Variant = boundary_view.get("frontBoundaryControl")
	expect.call(control is Dictionary and not (control as Dictionary).is_empty(),
		"07 首回合苏军增援给出玩家划界入口")
	if not control is Dictionary or (control as Dictionary).is_empty():
		return
	var begun: Dictionary = session.dispatch({"kind": "apply", "key": str(control.key)})
	expect.call(begun.ok, begun.get("errorMessage", "07 可进入拉线态"))
	for hex: String in ["A28.1", "A43.35"]:
		var point: Array = data.view.hexLayout.hexes[hex]
		var clicked: Dictionary = session.dispatch({"kind": "board-left", "x": float(point[0]),
			"y": float(point[1]), "revision": int(session.revision())})
		expect.call(clicked.ok, clicked.get("errorMessage", "07 可点 %s 划界" % hex))
	var drawn: Dictionary = session.state()
	expect.call((drawn.campaign.get("frontBoundaries", {}).get("ownership", {}) as Dictionary).size() == 2232,
		"07 会话落盘 2232 格方面军归属")
	expect.call((session.view().get("frontBoundaryControl", {}) as Dictionary).is_empty(),
		"07 同回合边界固定，不再给重划入口")
	var finished: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "complete-campaign-reinforcement-opening"}})
	expect.call(finished.ok, finished.get("errorMessage", "07 划界后可结束增援开局"))


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "07-hubes-pocket", "07 专规模块场景号")
	expect.call(int(Rules.TURNS) == 8, "07 专规 8 回合")
	expect.call(str(Rules.FIRST) == "soviet", "07 专规苏军先手")
	expect.call(str(Rules.FIRST_TURN_WEATHER.ground) == "freeze", "07 专规首回合冻结")
	expect.call(bool(Rules.BARRAGE) == false, "07 专规无弹幕")
	expect.call(bool(Rules.RANDOM_EVENTS) == false, "07 专规不用随机事件")
	expect.call((Rules.POSTURES as Array).size() == 2, "07 专规两个方面军")
	expect.call(bool(Rules.POSTURES[0].alwaysOffensive), "07 专规第 1 方面军全程进攻")
	expect.call(bool(Rules.POSTURES[1].alwaysOffensive), "07 专规第 2 方面军全程进攻")
	expect.call(int(Rules.MOVEMENT_BOUNDS.northOfRow) == 25, "07 专规北界 xx.25")
	expect.call((Rules.MOVEMENT_BOUNDS.dnestr as Array).size() == 2, "07 专规 Dnestr 南界")
	expect.call(int(Rules.VICTORY.startQualifyingUnits) == 76, "07 专规胜利基线 76")
	expect.call(int(Rules.VICTORY.perUnits) == 4, "07 专规每 4 单位 1 VP")
	expect.call(int(Rules.VICTORY.major) == 10, "07 专规大胜 10 VP")
	expect.call(int(Rules.VICTORY.tarnopolPoints) == 3, "07 专规 Tarnopol +3")
	expect.call(bool(Rules.NO_RAIL_CAP), "07 专规无铁路容量")
	expect.call((Rules.NO_REPLACEMENT_SIDES as Array) == ["soviet"], "07 专规仅苏军无补员")
	expect.call(bool(Rules.NO_RVGK), "07 专规无 RVGK")
	expect.call(int(Rules.SUPPLY_AWARDS.sovietSPPerTurn) == 6, "07 苏军每回合 6 SP")
	expect.call(int(Rules.SUPPLY_AWARDS.axisSPPerTurn) == 9, "07 轴心每回合 9 SP")
	expect.call(int(Rules.FRONT_BOUNDARIES.multiUnitFormationsPerFront) == 8, "07 每方面军 8 个多单位编制")
	expect.call(bool(Rules.FRONT_BOUNDARIES.placedByPlayer), "07 方面军边界由玩家放置")
	expect.call(bool(Rules.FRONT_BOUNDARIES.inheritUntilRedrawn), "07 方面军边界默认继承到下次增援")
	expect.call(str(Rules.FRONT_BOUNDARIES.centerGuidance) == "苏联战线中间", "07 边界放在战线中间")
	expect.call((Rules.OFF_MAP_AIR.hexes as Array).size() == 2, "07 两个地图外空军基地")
	expect.call(bool(Rules.OFF_MAP_AIR.luftflotte4Immobile), "07 Luftflotte 4 不得移动")
	var raw := FileAccess.get_file_as_string("res://works/third-winter/scenarios/07-hubes-pocket/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "07 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "07 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "panels", "07 清单 play-area 为分图")
		expect.call((manifest.playArea.get("panels", []) as Array) == ["A"], "07 清单只声明 A 图")
		expect.call((manifest.provides as Array).has("reinforcements"), "07 清单提供增援")


## 07 南北边界：北界按第 25 行（含）以北；南界用专规集罗马尼亚边界线，
## 不再按 `dnestr` 两端格号另截主河。
static func _test_movement_bounds(data: Dictionary, expect: Callable) -> void:
	var bounded: Dictionary = data.duplicate(true)
	var attached := ScorpionData.attach_special_rules(bounded)
	expect.call(attached.ok, "07 可注入专规集罗马尼亚边界")
	expect.call(CampaignMovement.scenario_bound_error(bounded, "A1.0") != "",
		"07 德涅斯特河以南拒绝进入")
	expect.call(CampaignMovement.scenario_bound_error(bounded, "A20.25") != "",
		"07 第 25 行（含）以北拒绝进入")
	expect.call(CampaignMovement.scenario_bound_error(bounded, "A14.22") == "",
		"07 Tarnopol 在允许区内")
	expect.call(CampaignMovement.scenario_bound_error(bounded, "A34.1") == "",
		"07 边界格本身不按南侧处理")


## 07 p.49：每个方面军 8 个多单位编成，必须留在本方面军一侧。
## 剧本只给“放在苏联战线中间”的指示，没有印定线；边界由玩家在苏军增援阶段划定，
## 下回合默认继承，玩家重划时覆盖旧线。
static func _test_front_bounds(data: Dictionary, expect: Callable) -> void:
	var state := {"turn": 1, "cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"opening": {"units": data.opening.units.duplicate(true)},
		"campaign": data.campaign.duplicate(true)}
	var fronts := FrontBounds.formation_fronts(state, data)
	expect.call(fronts.size() == 16, "07 苏军共 16 个多单位编成")
	var counts := {}
	for formation: String in fronts:
		var front := int(fronts[formation])
		counts[front] = int(counts.get(front, 0)) + 1
	expect.call(int(counts.get(1, 0)) == 8, "07 第 1 方面军 8 个多单位编成")
	expect.call(int(counts.get(2, 0)) == 8, "07 第 2 方面军 8 个多单位编成")
	var shifted := state.duplicate(true)
	shifted.opening.units["campaign-setup:106"].hex = "A10.1"
	expect.call(FrontBounds.formation_fronts(shifted, data) == fronts,
		"07 编成归属在开局固定，不随单位移动改变")
	expect.call(FrontBounds.validate(state, data).ok, "07 多单位编成数量校验通过")
	var tanks: Dictionary = data.opening.units["campaign-setup:276"]
	expect.call(FrontBarrage.is_army_hq_for(data, tanks), "07 坦克集团军 HQ 计入 3.3b 集团军 HQ")
	var assign_state := state.duplicate(true)
	assign_state["reinforcement"] = {"stage": "opening"}
	var assigned := FrontBarrage.assign(assign_state, "soviet",
		{"armyId": "campaign-setup:276", "front": 1}, data)
	expect.call(assigned.ok, assigned.get("errorMessage", "07 坦克集团军 HQ 可手动编入方面军"))
	var north: Dictionary = data.opening.units["campaign-setup:106"]
	expect.call(FrontBounds.ownership(state, data).is_empty(),
		"07 未划边界时不自动生成中线")
	expect.call(FrontBounds.boundary_error(state, data) != "",
		"07 未划边界不能结束苏军增援")
	var missing_boundary := CampaignFrontBoundary.validate_minimum(state, data)
	expect.call(not missing_boundary.ok and str(missing_boundary.errorCode) == "front_boundary_required",
		"07 未划边界收口返回 front_boundary_required")
	expect.call(FrontBounds.movement_error(state, data, north, "A25.21") != "",
		"07 未划边界时编成不能先移动")

	var drawn := CampaignFrontBoundary.apply(state, "soviet", {"boundaries": [
		{"fronts": [1, 2], "a": "A28.1", "b": "A43.35"}]}, data)
	expect.call(drawn.ok, drawn.get("errorMessage", "07 玩家可沿战线中间划一条边界"))
	if not drawn.ok:
		return
	var next: Dictionary = drawn.value
	expect.call((FrontBounds.ownership(next, data) as Dictionary).size() == 2232,
		"07 玩家边界生成 A 图逐格归属")
	expect.call(FrontBounds.boundary_error(next, data) == "",
		"07 玩家边界没有切开 16 个多单位编成")
	var minimum := CampaignFrontBoundary.validate_minimum(next, data)
	expect.call(minimum.ok, minimum.get("errorMessage", "07 划界后可结束苏军增援"))
	expect.call(FrontBounds.movement_error(next, data, north, "A25.21") == "",
		"07 第 1 方面军编成可在本界内移动")
	expect.call(FrontBounds.movement_error(next, data, north, "A41.5") != "",
		"07 第 1 方面军编成不能越到第 2 方面军一侧")
	var hq: Dictionary = data.opening.units["campaign-setup:260"]
	expect.call(FrontBounds.movement_error(next, data, hq, "A41.5") == "",
		"07 方面军 HQ 本身不按多单位编成拦")

	# 划界当场拒绝切开编成：把北侧编成的一个算子格改记到第 2 方面军。
	var cut_hex := str(north.get("hex", ""))
	var cut_ownership: Dictionary = (drawn.value.campaign.frontBoundaries.ownership as Dictionary).duplicate(true)
	cut_ownership[cut_hex] = 2
	var cut_hexes := {"1": [], "2": []}
	for hex: String in cut_ownership:
		var key := str(int(cut_ownership[hex]))
		if cut_hexes.has(key):
			(cut_hexes[key] as Array).append(hex)
	var cut := CampaignFrontBoundary.apply(state, "soviet", {"boundaries": cut_hexes}, data)
	expect.call(not cut.ok and str(cut.get("errorCode", "")) == "front_boundary_formation_position",
		"07 划界当场拒绝切开编成")

	var inherited: Dictionary = next.duplicate(true)
	inherited["turn"] = 2
	expect.call(CampaignFrontBoundary.editable(inherited), "07 下回合进入可重划窗口")
	expect.call(FrontBounds.ownership(inherited, data) == FrontBounds.ownership(next, data),
		"07 未重划时自动继承上回合边界")
	var redrawn := CampaignFrontBoundary.apply(inherited, "soviet", {"boundaries": [
		{"fronts": [1, 2], "a": "A29.1", "b": "A42.35"}]}, data)
	expect.call(redrawn.ok, redrawn.get("errorMessage", "07 下回合可选择不继承并重划边界"))
	if redrawn.ok:
		expect.call(int(redrawn.value.campaign.frontBoundaries.turn) == 2,
			"07 重划边界记入第 2 回合")
		expect.call(FrontBounds.boundary_error(redrawn.value, data) == "",
			"07 重划边界仍没有切开编成")

	# 可行性口径：炮兵全部损失时，最低编成不再硬卡；只要还有一个炮兵在盘，
	# 缺项仍视为未调动到位而拒绝。
	var no_artillery := next.duplicate(true)
	for unit_id: String in no_artillery.opening.units:
		var unit: Dictionary = no_artillery.opening.units[unit_id]
		if CampaignFrontBoundary._role(unit, data) == "artillery":
			unit["hex"] = ""
			unit["deadPile"] = true
			unit["currentRe"] = 0
	var waived := CampaignFrontBoundary.validate_minimum(no_artillery, data)
	expect.call(waived.ok, waived.get("errorMessage", "07 炮兵全灭时 3.3b-C 按可行性放行"))

	# 反过来：盘面还剩一个炮兵，但它不在任何 Assigned Army HQ 的投递距离时，
	# 仍应要求玩家把它调进去，而不是当作“数量不够”直接放行。
	var one_artillery := next.duplicate(true)
	for unit_id: String in one_artillery.opening.units:
		if CampaignFrontBoundary._role(one_artillery.opening.units[unit_id], data) != "artillery":
			continue
		if unit_id == "campaign-setup:166":
			one_artillery.opening.units[unit_id]["hex"] = "A01.30"
			continue
		one_artillery.opening.units[unit_id]["hex"] = ""
		one_artillery.opening.units[unit_id]["deadPile"] = true
		one_artillery.opening.units[unit_id]["currentRe"] = 0
	var still_missing := CampaignFrontBoundary.validate_minimum(one_artillery, data)
	expect.call(not still_missing.ok and still_missing.get("errorCode") == "front_boundary_formation",
		"07 仅存一个炮兵但不在投递距离时仍拒绝")

	# Army HQ 也被打掉时，不要求每个方面军平均摊；只要有一个方面军还能凑到
	# 当前盘面可支撑的 4 个，就按这个重点方面军放行。
	var short_hq := next.duplicate(true)
	var removed := {
		"campaign-setup:233": true, "campaign-setup:234": true,
		"campaign-setup:235": true, "campaign-setup:256": true,
		"campaign-setup:257": true, "campaign-setup:258": true,
		"campaign-setup:272": true, "campaign-setup:274": true,
	}
	for unit_id: String in short_hq.opening.units:
		if not removed.has(unit_id):
			continue
		short_hq.opening.units[unit_id]["hex"] = ""
		short_hq.opening.units[unit_id]["deadPile"] = true
	var short_ok := CampaignFrontBoundary.validate_minimum(short_hq, data)
	expect.call(short_ok.ok, short_ok.get("errorMessage", "07 Army HQ 减员后按重点方面军放行"))

	# 第 1 方面军炮兵全灭、第 2 方面军仍完整时，不应为了“平均”把第 1 方面军
	# 的缺项算成失败；只要第 2 方面军能独立满足最低编成即可。
	var south_full := next.duplicate(true)
	for unit_id: String in south_full.opening.units:
		if unit_id != "campaign-setup:134" and unit_id != "campaign-setup:166":
			continue
		south_full.opening.units[unit_id]["hex"] = ""
		south_full.opening.units[unit_id]["deadPile"] = true
	var south_ok := CampaignFrontBoundary.validate_minimum(south_full, data)
	expect.call(south_ok.ok, south_ok.get("errorMessage", "07 一个方面军完整时不再要求另一个平均补齐"))
