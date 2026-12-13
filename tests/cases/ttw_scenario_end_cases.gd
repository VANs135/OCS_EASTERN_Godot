extends RefCounted

const Bundles := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Reinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const SupplyTables := preload("res://works/third-winter/rules/campaign_supply_tables.gd")
const Supply := preload("res://works/third-winter/rules/campaign_supply_phase.gd")
const Victory := preload("res://works/third-winter/rules/campaign_victory.gd")
const Weather := preload("res://works/third-winter/rules/campaign_weather.gd")
const SCENARIOS := ["03-red-thunder", "04-mansteins-fire-brigade", "05-ii-ss-pz-corps-strike",
	"06-rumanian-finish", "07-hubes-pocket"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for index in SCENARIOS.size():
		var opened := Bundles.read_for("works/third-winter/data/packs/%02d-opening-data.json" % (index + 3), SCENARIOS[index])
		expect.call(opened.ok, "收口 · %s" % SCENARIOS[index])
		if not opened.ok:
			continue
		var data: Dictionary = opened.value
		var made := Campaign.create_record(data.opening, 12, data)
		expect.call(made.ok, "收口 · 可装配正式剧本数据")
		if not made.ok:
			continue
		var state: Dictionary = made.value.state
		if index in [1, 2, 3]:
			_half_awards(state.duplicate(true), data, expect)
		if index == 3:
			_no_rumanian_orders(state.duplicate(true), data, expect)
		if index == 4:
			_fixed_awards(state.duplicate(true), data, expect)
		state.turn = state.totalTurns
		state.cursor = {"phase": "cleanup", "phasing": "axis", "first": "soviet"}
		if index == 0:
			state.opening.hexControl.merge({"A41.12": "soviet", "A42.11": "soviet", "A58.1": "soviet"}, true)
			Victory.settle_end(state, data)
			expect.call(Victory.score(state) == 4, "03 · 开局已记的文尼察和乌曼不再重复给分")
			state.opening.hexControl["A58.1"] = "axis"
			Victory.settle_end(state, data)
			expect.call(Victory.score(state) == 2, "03 · 终局失去开局计分目标时扣回")
			continue
		state.campaign.vp.score = 16
		var base := _finish(state, data)
		expect.call(base.get("winner") == ("soviet" if index == 4 else "axis"),
			"收口 · 短剧本终局直接读取本剧本目标")
		match index:
			1:
				state.opening.hexControl["A58.1"] = "soviet"
				expect.call(_finish(state, data).get("winner") == "soviet", "04 · 夺取乌曼即可胜")
			2:
				state["optionalRules"] = ["4.1"]
				for unit: Dictionary in state.opening.units.values():
					if unit.get("side") == "axis" and unit.get("hex") == "A14.22":
						unit.hex = "A20.22"
				expect.call(_finish(state, data).get("winner") == "soviet", "05 · 采用 4.1 后必须占领塔尔诺波尔")
				state.opening.units["test-edge"] = {"side": "soviet", "hex": "A1.18", "combat": true,
					"formation": "1.Tk", "currentRe": 4, "outOfSupply": true}
				state["optionalRules"] = []
				expect.call(_finish(state, data).get("winner") == "soviet", "05 · 一支坦克军够 4 RE 即可，断补也计")
			3:
				state["rumaniaSurrendered"] = true
				expect.call(_finish(state, data).get("winner") == "soviet", "06 · 罗马尼亚实际投降后苏军胜")
			4:
				_evacuation(state, data, expect)
	var survived := Weather.resolve({"month": 4, "day": 15}, {"aprilMudRun": 2},
		func(_check: String) -> int: return 4, {}, Weather.THAW_TIMING, false)
	expect.call(survived.ok and not survived.endGame and survived.weather.flight == "limited",
		"短剧本第三次四月泥泞继续掷飞行天气")


static func _half_awards(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	state.cursor = {"phase": "reinforcement", "phasing": "soviet", "first": "soviet"}
	state["reinforcement"] = {"stage": "ordinary", "window": {"segment": "supply", "rolls": []}}
	var fire_brigade := str(data.scenarioId) == SCENARIOS[1]
	var divisor := 12.0 if fire_brigade else 8.0
	state.turn = 2
	var draw := Rng.roll_dice(state.rng, 2)
	var print_row := SupplyTables.supply("soviet", int(draw.value.value.total), 1944)
	var grant := Campaign.apply(state, "soviet", {"type": "roll-campaign-supply"}, data)
	expect.call(grant.ok and grant.value.reinforcement.window.supplyAward.grossTokens ==
		ceili(float(print_row[0].tokens) / divisor) * 4, "04–06 · 主表补给按剧本除数向上取整 SP")
	if fire_brigade and grant.ok:
		var sites: Array = Supply.plan(grant.value, data, "soviet")[0].sites
		expect.call(sites.size() == 1 and sites[0].hex == "A62.26", "04 · 苏军补给只在 A62.26")
	for seed in range(1, 64):
		var sequence := Rng.create_rng_state(seed)
		var replacements := Rng.roll_dice(sequence, 2)
		if replacements.value.value.total >= 11:
			state.rng = sequence
			break
	state.reinforcement.window.segment = "variable-replacements"
	var replenished := Campaign.apply(state, "soviet", {"type": "roll-campaign-replacements"}, data)
	expect.call(replenished.ok and replenished.value.reinforcement.window.replacementAward.eq == [5, 4]
		and replenished.value.reinforcement.window.replacementAward.pax == 2
		and replenished.value.reinforcement.window.replacementAward.air == 1,
		"04–06 · 三个 Eq 折半向上取两个，优先保留较高 AR")


static func _fixed_awards(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	for side: String in ["axis", "soviet"]:
		var next := state.duplicate(true)
		next.cursor = {"phase": "reinforcement", "phasing": side, "first": "soviet"}
		next["reinforcement"] = {"stage": "ordinary", "window": {"segment": "supply", "rolls": []}}
		var supply := {"type": "roll-campaign-supply"}
		expect.call(not Campaign.apply(next, side, supply, data).ok, "07 · 双方首回合均不得领取额外 SP")
		var skipped := Campaign.apply(next, side, {"type": Campaign.SKIP_SUPPLY}, data)
		expect.call(skipped.ok, "07 · 首回合按印刷跳过补给")
		if skipped.ok:
			var repl := Campaign.apply(skipped.value, side, {"type": "roll-campaign-replacements"}, data)
			if side == "soviet":
				# p.49：苏军 "There are no Replacements at all."。首回合先被 1.7a「第一回合不掷补员」挡住，
				# 按阵营的拒绝（campaign_replacements_none）由 dnieper_no_replacements_cases 在第 3 回合验。
				expect.call(not repl.ok and repl.get("errorCode", "") == "campaign_replacement_first_turn",
					"07 · 苏军首回合不掷补员 · 实 ok=%s err=%s" % [repl.ok, repl.get("errorCode", "")])
			else:
				expect.call(repl.ok and repl.value.rng == next.rng
					and repl.value.reinforcement.window.replacementAward.pax == 1,
					"07 · 轴心领 1 Pax 且不掷主表")
		next.turn = 2
		var grant := Campaign.apply(next, side, supply, data)
		expect.call(grant.ok and grant.value.rng == next.rng
			and grant.value.reinforcement.window.supplyAward.grossTokens == (36 if side == "axis" else 24),
			"07 · 从第二回合起按固定 SP 发放，无需掷骰")
		if not grant.ok:
			continue
		var options := Supply.fixed_placements(grant.value, data, side)
		expect.call(options.size() == (2 if side == "axis" else 25),
			"07 · 德军可任选入口，苏军可按 T 在两个方面军 HQ 分配")
		for placements: Array in options:
			var result := Campaign.apply(grant.value, side,
				{"type": "place-campaign-supply", "placements": placements}, data)
			# p.49 苏军没有补员，放完补给直接进重建合并；p.51 轴心还有 1 Pax 要领。
			var segment := "variable-replacements" if side == "axis" else "rebuild-consolidate"
			expect.call(result.ok and result.value.reinforcement.window.segment == segment,
				"07 · 侧栏放置选项可提交，%s 进 %s" % [side, segment])
		if side == "axis" and options.size() == 2:
			var split: Array = options[0].duplicate(true)
			for row: Dictionary in split:
				if row.pool == "fixed-edge":
					row.tokens -= 1
			split.append({"pool": "fixed-edge", "tokens": 1, "hex": "A1.24"})
			expect.call(not Campaign.apply(grant.value, side,
				{"type": "place-campaign-supply", "placements": split}, data).ok, "07 · 轴心余量不能分给两个入场格")
	state.turn = 5
	state.cursor = {"phase": "reinforcement", "phasing": "axis", "first": "soviet"}
	var orders := Reinforcement.due(data, state.turn, "axis").map(func(row: Dictionary) -> String:
		return str(row.id))
	state["reinforcement"] = {"stage": "ordinary",
		"window": {"segment": "scheduled", "rolls": [], "settledOrders": orders}}
	var eq := Campaign.apply(state, "axis", {"type": "complete-scheduled-reinforcements"}, data)
	var roll := Rng.roll_1d6(state.rng)
	expect.call(eq.ok and eq.value.rng == roll.value.rng
		and int(eq.value.campaign.replacementPools.axis.eq5) ==
			int(state.campaign.replacementPools.axis.eq5) + ceili(float(roll.value.value.total) / 2.0),
		"07 · 4 月 5 日的 AR5 Eq 在关闭日程时按单骰到账")


static func _no_rumanian_orders(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	state.turn = 3
	var printed := Reinforcement.due(data, state.turn, "axis")
	state["rumaniaSurrendered"] = true
	var remaining := Reinforcement.progress(state, data, "axis")
	expect.call(printed.size() > remaining.size() and remaining.all(func(row: Dictionary) -> bool:
		return not str(row.ref).contains("Rum HQ")), "06 · 投降后罗马尼亚集团军司令部不再到达")


static func _evacuation(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if unit.get("side") == "axis" and unit.get("combat") == true:
			unit.hex = "A8.22"
	var result := _finish(state, data)
	expect.call(result.get("winner") == "axis" and result.get("level") == "major"
		and result.get("evacuatedRe") == 76 and result.get("axisVp") == 19,
		"07 · 按开局队列追踪 76 个折算单位，过河得 19 VP")
	state["destroyedUnits"] = [{"definition": "hq:id:4147"}]
	expect.call(_finish(state, data).get("axisVp") == 18, "07 · 第 4 装甲集团军 HQ 历史损失只扣 1 VP")


static func _finish(state: Dictionary, data: Dictionary) -> Dictionary:
	var record := {"state": state, "revision": 0, "receipts": []}
	var result := Campaign.submit(record, "axis", {"id": "last-cleanup", "expectedRevision": 0,
		"action": {"type": "complete-campaign-cleanup"}}, data)
	return result.value.record.state.victory if result.ok else result
