extends RefCounted

## 剧本 02「诸神的黄昏」作品层：开局包、初设收口、首回合天气、p.11 跳表与胜利阈值。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const Rules := preload("res://works/third-winter/scenarios/02-gotterdammerung/gotterdammerung_rules.gd")
const Volga := preload("res://works/third-winter/rules/campaign_volga.gd")
const Weather := preload("res://works/third-winter/rules/campaign_weather.gd")

const PACK := "works/third-winter/data/packs/02-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _pack(expect)
	if data.is_empty():
		return
	_test_pack(data, expect)
	_test_setup_ui_flow(data, expect)
	_test_setup_and_weather(data, expect)
	_test_first_turn_skips(data, expect)
	_test_rules(data, expect)
	_test_river_ice(data, expect)


static func _pack(expect: Callable) -> Dictionary:
	var text := FileAccess.get_file_as_string(PACK)
	var parsed: Variant = JSON.parse_string(text)
	var ok := parsed is Dictionary
	expect.call(ok, "02 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "02-gotterdammerung", "02 包标识")
	expect.call((data.get("hexIds", []) as Array).size() > 8000, "02 包覆盖 A–D 全图")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 938, "02 导出 938 枚地面算子（含 p.11 补登的第 4 乌克兰方面军 HQ 与 267 步兵师）")
	expect.call((data.opening.get("pool", []) as Array).size() == 99, "02 保留 99 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 66, "02 空军基地标记 66 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 16, "02 环形工事标记 16 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 10, "02 铁路端点 10 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 365, "02 盘面补给合计 365T（85 SP×4 + 25T 计数器；D19.34 与 B19.0 是接缝同一格）")
	expect.call(int(data.opening.get("turns", 0)) == 27, "02 回合数 27")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "freeze", "02 首回合封冻")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 4, "02 初设四个方面军（p.11 D44.01 含第 4 乌克兰方面军 HQ）")
	expect.call(str(campaign.fronts[0].get("posture", "")) == "offensive", "02 第 1 方面军进攻姿态")
	expect.call(int(campaign.fronts[2].get("turnsInPosture", 0)) > 3, "02 第 3 方面军已退守超过 3 回合")
	expect.call((campaign.get("barrageMarkers", []) as Array).size() == 4, "02 轰炸标记四份")
	expect.call(int(campaign.barrageMarkers[2].get("trackSlot", 0)) == 1, "02 第 3 方面军轰炸在 1 格")
	expect.call(int(campaign.get("vp", {}).get("start", 0)) == 2, "02 起始 VP 2")
	expect.call((campaign.get("events", {}).get("table", {}).get("common", []) as Array).size() > 0, "02 复用战役事件表")


static func _test_setup_ui_flow(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 21.0)
	expect.call(opened.ok, "02 初设 UI 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var info: Dictionary = session.view().get("setupInfo", {}) if session.view().get("setupInfo") is Dictionary else {}
	expect.call(str(info.get("side", "")) == "soviet", "02 初设 UI 投射当前布设方为苏军")
	var pending: Dictionary = info.get("pending", {}) if info.get("pending") is Dictionary else {}
	expect.call(int(pending.get("air", 0)) == 72, "02 苏军初设待落位飞机 72 架")
	var groups: Array = info.get("air", {}).get("groups", []) if info.get("air", {}).get("groups") is Array else []
	expect.call(groups.size() == 2, "02 苏军飞机按完好/减损两组投影")
	var hexes: Array = info.get("usableHexBases", []) if info.get("usableHexBases") is Array else []
	expect.call(not hexes.is_empty(), "02 苏军初设给出可用空军基地格")
	if hexes.is_empty():
		return
	var first_chip := {}
	var origin_group_index := -1
	var origin_chip_index := -1
	for group_index in groups.size():
		var raw_group_now: Variant = groups[group_index]
		var group_chips: Array = (raw_group_now as Dictionary).get("chips", []) \
			if raw_group_now is Dictionary else []
		for chip_index in group_chips.size():
			var raw_chip_now: Variant = group_chips[chip_index]
			if raw_chip_now is Dictionary and not bool((raw_chip_now as Dictionary).get("placed", false)):
				first_chip = raw_chip_now
				origin_group_index = group_index
				origin_chip_index = chip_index
				break
		if not first_chip.is_empty():
			break
	var piece_id := str(first_chip.get("id", ""))
	var picked: Dictionary = session.dispatch({"kind": "setup-air-pick", "pieceId": piece_id})
	expect.call(picked.ok and str(session.view().get("setupInfo", {}).get("air", {}).get("selected", "")) == piece_id,
		"02 初设点选飞机卡进入选格")
	var picked_targets: Array = session.view().get("frame", {}).get("targets", [])
	expect.call(picked_targets.size() == hexes.size(), "02 初设选机后地图标出可用空军基地格")
	var placed: Dictionary = session.dispatch({"kind": "setup-air-place", "pieceId": piece_id,
		"base": {"kind": "hex", "hex": str(hexes[0])}})
	expect.call(placed.ok and int(session.view().get("setupInfo", {}).get("pending", {}).get("air", 0)) == 71,
		"02 初设点基地格落一架飞机")
	if placed.ok:
		var placed_groups_raw: Variant = session.view().get("setupInfo", {}).get("air", {}).get("groups", [])
		var placed_groups: Array = placed_groups_raw if placed_groups_raw is Array else []
		var same_slot := origin_group_index >= 0 and origin_group_index < placed_groups.size()
		if same_slot:
			var slot_chips: Array = (placed_groups[origin_group_index] as Dictionary).get("chips", [])
			same_slot = origin_chip_index >= 0 and origin_chip_index < slot_chips.size() \
				and str((slot_chips[origin_chip_index] as Dictionary).get("id", "")) == piece_id \
				and bool((slot_chips[origin_chip_index] as Dictionary).get("placed", false))
		expect.call(same_slot, "02 飞机落位后原格压暗不重排")
		var placed_chip := {}
		for raw_group: Variant in session.view().get("setupInfo", {}).get("air", {}).get("groups", []):
			for raw_chip: Variant in (raw_group as Dictionary).get("chips", []):
				if raw_chip is Dictionary and bool((raw_chip as Dictionary).get("placed", false)):
					placed_chip = raw_chip
					break
			if not placed_chip.is_empty():
				break
		var returned: Dictionary = session.dispatch({"kind": "command", "action": {
			"type": "return-campaign-aircraft", "side": "soviet",
			"pieceId": str(placed_chip.get("id", ""))}})
		expect.call(returned.ok and int(session.view().get("setupInfo", {}).get("pending", {}).get("air", 0)) == 72,
			"02 初设点压暗卡回手回到待落位池")
	var done_soviet: Dictionary = session.dispatch({"kind": "command", "action": {
		"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(done_soviet.ok and str(session.view().get("actor", "")) == "axis" \
		and str(session.view().get("setupInfo", {}).get("side", "")) == "axis",
		"02 苏军完成初设后初设窗口交给轴心")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 21.0)
	expect.call(opened.ok, "02 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "02 开局停在初设")
	expect.call(str(session.view().get("actor", "")) == "soviet", "02 初设观察方为苏军")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "02 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "02 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "02 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "02 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "freeze", "02 首回合地面封冻")
	expect.call(str(state.weather.get("flight", "")) == "none", "02 首回合无飞行")
	expect.call(int(state.get("totalTurns", 0)) == 27, "02 状态机回合上限 27")
	expect.call(str(state.when.get("scenarioId", "")) == "02-gotterdammerung", "02 状态空军基地景号")


static func _test_first_turn_skips(data: Dictionary, expect: Callable) -> void:
	expect.call(Campaign.first_turn_skip(data, {"turn": 1}, "supply"), "02 首回合跳过补给表")
	var state := {"turn": 1, "cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"reinforcement": {"stage": "ordinary", "window": {"segment": "supply", "supplyAward": null}}}
	var supply: Dictionary = Campaign.apply(state, "soviet",
		{"type": Campaign.SKIP_SUPPLY}, data)
	expect.call(supply.ok, "02 跳过补给表可执行")
	if supply.ok:
		expect.call(str(supply.value.reinforcement.window.segment) == "variable-replacements",
			"02 跳补给后进入补员段")
		var replacement: Dictionary = Campaign.apply(supply.value, "soviet",
			{"type": Campaign.SKIP_REPLACEMENTS}, data)
		expect.call(replacement.ok, "02 跳过补员表可执行")
		if replacement.ok:
			expect.call(str(replacement.value.reinforcement.window.segment) == "rebuild-consolidate",
				"02 跳补员后进入重建段")
	var on_turn_two: Dictionary = Campaign.apply({"turn": 2,
		"cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"reinforcement": {"stage": "ordinary", "window": {"segment": "supply"}}},
		"soviet", {"type": Campaign.SKIP_SUPPLY}, data)
	expect.call(not on_turn_two.ok, "02 跳表只限首回合")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "02-gotterdammerung", "02 专规模块场景号")
	expect.call(Rules.BRIDGES.intact.has("D35.13"), "02 D35.13 桥完整")
	expect.call(Rules.BRIDGES.destroyed.has("D25.4"), "02 D25.4 桥被毁（包内写法）")
	expect.call(bool(Rules.RIVER_ICE), "02 专规声明第聂伯河冰封（p.11）")
	expect.call(int(Rules.VICTORY.start) == 2, "02 专规起始 VP")
	expect.call(CampaignVictory.result_for(12) == "soviet", "02 ≥12 苏军胜")
	expect.call(CampaignVictory.result_for(6) == "axis", "02 ≤6 轴心胜")
	expect.call(CampaignVictory.result_for(7) == "draw", "02 7–11 平局")
	expect.call(CampaignVictory.sudden_death(16) == "soviet", "02 突然死亡 16")
	expect.call(CampaignVictory.sudden_death(-2) == "axis", "02 突然死亡 −2")
	var raw := FileAccess.get_file_as_string("res://works/third-winter/scenarios/02-gotterdammerung/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "02 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "02 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "all-map", "02 清单 play-area 全图")
		expect.call((manifest.provides as Array).has("reinforcements"), "02 清单提供增援")


## p.11：The Dnepr River is "Ice"（1.4b）。开局即冰面，不必等三回合封冻；
## 之后解冻仍走 1.4b 的连续计数。
static func _test_river_ice(data: Dictionary, expect: Callable) -> void:
	expect.call(bool(data.view.scenario.get("riverIce", false)), "02 视图声明河面冰封")
	var made := Campaign.create_record(data.opening, 21.0, data)
	expect.call(made.ok, "02 可建盘（冰情）")
	if not made.ok:
		return
	var state: Dictionary = made.value.state
	expect.call(bool(state.weatherHistory.get("ice", false)), "02 开局第聂伯河即 Ice")
	expect.call(Volga.ice(state), "02 1.4c 冰面口径生效")
	# 1.4b：成冰后连续三回合 Mud/Thaw/Dry 才恢复 normal，第三个非冻结回合起解除。
	var history: Dictionary = state.weatherHistory.duplicate(true)
	for i: int in 3:
		var resolved: Dictionary = Weather.resolve({"month": 5, "day": i + 1}, history,
			func(_check: String) -> int: return 4, {"ground": "dry", "flight": "normal"},
			Weather.THAW_TIMING, true)
		expect.call(bool(resolved.get("ok", false)), "02 冰情第 %d 回合可推演" % (i + 1))
		if not bool(resolved.get("ok", false)):
			return
		history = resolved.state
		if i < 2:
			expect.call(bool(history.ice), "02 解冻未满三回合仍为 Ice")
	expect.call(not bool(history.ice), "02 连续三回合非冻结后解除冰面")
