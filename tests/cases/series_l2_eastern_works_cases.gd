extends RefCounted

## 东线三作（第三冬 / TFB / 克里米亚）L2 投影契约用例：
## 用真实剧本状态生成投影，验证 validate_profile / validate_view、模块启停与共享面板可渲染。

const Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")
const Session := preload("res://scripts/session/series_session.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const TTWProj := preload("res://works/third-winter/view/series_projection.gd")
const TfbMatch := preload("res://works/tfb/runtime/match.gd")
const TfbProj := preload("res://works/tfb/view/series_projection.gd")
const TfbOptions := preload("res://works/tfb/rules/options.gd")
const TfbUi := preload("res://works/tfb/view/match_ui.gd")
const CrimeaMatch := preload("res://works/crimea/runtime/match.gd")
const CrimeaProj := preload("res://works/crimea/view/series_projection.gd")
const CrimeaOptions := preload("res://works/crimea/rules/options.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_third_winter(expect, compare)
	_third_winter_sessions(expect, compare)
	_third_winter_replacement(expect, compare)
	_tfb(expect, compare)
	_crimea(expect, compare)
	_options(expect, compare)


static func _third_winter(expect: Callable, compare: Callable) -> void:
	var bundle: Dictionary = ScorpionData.read_for("works/third-winter/data/packs/01-opening-data.json", "01-dnepr-battles")
	expect.call(bundle.ok, "第三冬 01 资料可读")
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = Campaign.create_record(data.opening, 7.0, data).value
	var view: Dictionary = DnieperView.project(record, {}, data, "soviet")
	var projected: Dictionary = TTWProj.project(view, record.state, data)
	_expect_project(expect, compare, "third-winter", TTWProj.build_profile(), projected,
		["front_posture", "fortification", "replacement", "rail", "logistics", "offmap_air",
			"weather_victory", "crossing", "reserve_box", "airdrop"])


## 覆盖第三冬三类视图（第聂伯系、08 蝎子、09 基洛沃格勒）；其余剧本由门禁探针全量核对。
static func _third_winter_sessions(expect: Callable, compare: Callable) -> void:
	var packs := [
		["07-opening-data.json", "07-hubes-pocket"],
		["08-opening-data.json", "08-korsun-pocket"],
		["09-opening-data.json", "09-kirovograd-armor-defense"],
	]
	for pair: Array in packs:
		var scenario_id := str(pair[1])
		var bundle: Dictionary = ScorpionData.read_for("works/third-winter/data/packs/" + str(pair[0]), scenario_id)
		expect.call(bundle.ok, "%s 资料可读" % scenario_id)
		if not bundle.ok:
			continue
		var opened: Dictionary = LocalSession.open(bundle.value, 7.0)
		expect.call(opened.ok, "%s 会话可打开" % scenario_id)
		if not opened.ok:
			continue
		var session: RefCounted = opened.value
		var profile: Dictionary = session.l2_profile()
		var projected: Dictionary = session.l2_view()
		expect.call(not profile.is_empty(), "%s 暴露 L2 profile" % scenario_id)
		expect.call(Contract.validate_profile(profile).ok, "%s L2 profile 通过契约校验" % scenario_id)
		var checked: Dictionary = Contract.validate_view(projected)
		expect.call(checked.ok, "%s L2 投影通过契约校验：%s" % [scenario_id, str(checked.errors)])
		expect.call(int((projected.get("common", {}) as Dictionary).get("footer", {}).get("turns", 0)) > 0,
			"%s L2 投影回合总数非零" % scenario_id)


static func _third_winter_replacement(expect: Callable, compare: Callable) -> void:
	var bundle: Dictionary = ScorpionData.read_for("works/third-winter/data/packs/01-opening-data.json", "01-dnepr-battles")
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = Campaign.create_record(data.opening, 7.0, data).value
	var view: Dictionary = DnieperView.project(record, {}, data, "soviet")
	var normal_state: Dictionary = record.state.duplicate(true)
	normal_state["reinforcement"] = {"window": {
		"segment": "variable-replacements", "stage": "ordinary", "phasing": "soviet",
		"replacementAward": {"pax": 2, "ally": 1, "air": 1, "eq": [4, 5], "special": true},
	}}
	var rows: Array = TTWProj.project(view, normal_state, data).modules.replacement.window.rows
	compare.call(rows.map(func(row: Dictionary) -> String: return str(row.get("label", ""))),
		["结算段", "增援阶段", "行动方", "补员奖励"], "补员窗口行标题使用中文")
	compare.call(str(rows[0].get("value", "")), "补员表", "结算段值译为中文")
	compare.call(str(rows[2].get("value", "")), "苏军", "行动方值译为中文")
	compare.call(str(rows[3].get("value", "")), "Pax 2 · 盟军 Pax 1 · 空军 1 · Eq 4/5 · 特殊补员",
		"补员奖励字典格式化为可读摘要")
	for row: Dictionary in rows:
		expect.call(not str(row.get("value", "")).contains("{") and not str(row.get("value", "")).contains("\""),
			"补员窗口不显示字典字面量")
	var fixed_state: Dictionary = record.state.duplicate(true)
	fixed_state["reinforcement"] = {"window": {"replacementAward": {"pax": 1, "fixed": true, "alert": 2}}}
	var fixed_value := str(TTWProj.project(view, fixed_state, data).modules.replacement.window.rows[0].get("value", ""))
	compare.call(fixed_value, "固定 · Pax 1 · Alert 2", "固定补员与 Alert 摘要")
	var skipped_state: Dictionary = record.state.duplicate(true)
	skipped_state["reinforcement"] = {"window": {"replacementAward": {"skipped": true}}}
	var skipped_value := str(TTWProj.project(view, skipped_state, data).modules.replacement.window.rows[0].get("value", ""))
	compare.call(skipped_value, "本回合跳过", "跳过补员摘要")


static func _tfb(expect: Callable, compare: Callable) -> void:
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 11)
	expect.call(opened.ok, "TFB 05 会话可打开")
	if not opened.ok:
		return
	var projected: Dictionary = TfbProj.project({}, opened.value.record.state)
	_expect_project(expect, compare, "tfb", TfbProj.build_profile(), projected,
		["front_posture", "fortification", "replacement", "rail", "logistics", "offmap_air",
			"weather_victory", "reserve_box"])
	var weather_rows: Array = projected.modules.weather_victory.weather.rows
	compare.call(weather_rows.map(func(row: Dictionary) -> String: return str(row.get("label", ""))),
		["地面", "飞行", "冰面"], "TFB 天气行标题译为中文")
	expect.call(weather_rows.all(func(row: Dictionary) -> bool:
		var value := str(row.get("value", ""))
		return not ["true", "false", "ground", "flight", "ice", "freeze", "none"].has(value)),
		"TFB 天气行不显示原始键值")
	var tfb_forts: Array = projected.modules.fortification.get("entries", [])
	var found_inactive := false
	for row: Dictionary in tfb_forts:
		if not str(row.get("label", "")).contains("Pinsk") or not str(row.get("label", "")).contains("未激活"):
			continue
		var opts: Array = row.get("options", [])
		if opts.is_empty():
			continue
		var opt: Dictionary = opts[0]
		var act: Dictionary = opt.get("action", {})
		if str(act.get("type", "")) == "activate-garrison":
			found_inactive = true
	expect.call(found_inactive, "TFB 05 未激活 Pinsk 守备队投影激活按钮")
	var opened4: Dictionary = TfbMatch.open("04-festung-kovel", 11)
	expect.call(opened4.ok, "TFB 04 会话可打开")
	if opened4.ok:
		var projected4: Dictionary = TfbProj.project({}, opened4.value.record.state)
		_expect_project(expect, compare, "tfb", TfbProj.build_profile(), projected4,
			["front_posture", "fortification", "replacement", "rail", "logistics", "offmap_air",
				"weather_victory", "reserve_box"])
		var forts4: Array = projected4.modules.fortification.get("entries", [])
		var found_active := false
		for row: Dictionary in forts4:
			if str(row.get("label", "")).contains("Pinsk") and str(row.get("label", "")).contains("已激活"):
				found_active = true
		expect.call(found_active, "TFB 04 Pinsk 守备队投影为已激活")
		var fronts4: Array = projected4.modules.front_posture.get("fronts", [])
		expect.call(not fronts4.is_empty() and str((fronts4[0] as Dictionary).get("postureLabel", "")) == "进攻"
			and int((fronts4[0] as Dictionary).get("turnsInPosture", -1)) == 8,
			"TFB 04 方面军投影为进攻姿态第 8 回合")
	_tfb03(expect, compare)
	_tfb02(expect, compare)


## TFB 03 维捷布斯克：两张方面军卡、苏军可变补员按钮、轴心 Pax/Alert 按钮、撤编/到达记账与三档胜负投影。
static func _tfb03(expect: Callable, compare: Callable) -> void:
	var opened3: Dictionary = TfbMatch.open("03-vitebsk-winter-siege", 11)
	expect.call(opened3.ok, "TFB 03 会话可打开")
	if not opened3.ok:
		return
	var game3: Dictionary = opened3.value
	var state3: Dictionary = game3.record.state
	var hex_ids3: Array = TfbUi._scenario_hexes("03-vitebsk-winter-siege").map(
		func(hex_row: Dictionary) -> String: return str(hex_row.get("id", "")))
	var model3: Dictionary = TfbUi.board_model({"state": state3, "scenarioId": "03-vitebsk-winter-siege"})
	var sees_256 := false
	for raw_model_unit: Variant in model3.units:
		var model_unit: Dictionary = raw_model_unit
		if str(model_unit.get("hex", "")) == "B20.15" and str(model_unit.get("label", "")) == "Ge 256 Inf Div":
			sees_256 = true
	expect.call(hex_ids3.has("B20.15") and sees_256,
		"TFB 03 盘面把勘误可玩格 B20.15 纳入，初设 Ge 256 Inf Div 在 B20.15 可见（不再被 board_model 剔除）")
	var projected3: Dictionary = TfbProj.project({}, state3)
	_expect_project(expect, compare, "tfb", TfbProj.build_profile(), projected3,
		["front_posture", "fortification", "replacement", "rail", "logistics", "offmap_air",
			"weather_victory", "reserve_box"])
	var fronts3: Array = projected3.modules.front_posture.get("fronts", [])
	expect.call(fronts3.size() == 2
		and str((fronts3[0] as Dictionary).get("title", "")) == "Sov HQ 1st Baltic Front"
		and str((fronts3[1] as Dictionary).get("title", "")) == "Sov HQ Western Front"
		and str((fronts3[0] as Dictionary).get("postureLabel", "")) == "进攻"
		and str((fronts3[0] as Dictionary).get("limitText", "")) == "进攻第 4 回合"
		and str((((fronts3[0] as Dictionary).get("options", [])[0] as Dictionary).get("action", {}) as Dictionary).get("unitId", "")) \
			== str((fronts3[0] as Dictionary).get("id", "")),
		"TFB 03 投影给两张方面军卡（1st Baltic / Western，进攻第 4 回合），切换动作带 unitId")
	expect.call(not bool(projected3.modules.front_posture.get("barrage", {}).get("available", true)),
		"TFB 03 剧本无弹幕标记，投影 barrage 不可用")
	var active_garrisons := 0
	var inactive_garrisons := 0
	for row: Dictionary in projected3.modules.fortification.get("entries", []):
		if str(row.get("label", "")).contains("已激活"):
			active_garrisons += 1
		elif str(row.get("label", "")).contains("未激活"):
			inactive_garrisons += 1
	expect.call(active_garrisons == 2 and inactive_garrisons == 1,
		"TFB 03 守备队投影：Vitebsk 两处已激活、Polotsk 未激活")
	var rep_rows3: Array = projected3.modules.replacement.window.rows
	var rep_labels3: Array = rep_rows3.map(func(row: Dictionary) -> String: return str(row.get("label", "")))
	expect.call(rep_labels3.has("轴心增援") and rep_labels3.has("苏军补员")
		and str(rep_rows3[rep_labels3.find("轴心增援")].get("value", "")) == "SP 0/4 · Pax 0/2 · Alert 0/1"
		and str(rep_rows3[rep_labels3.find("苏军补员")].get("value", "")) == "SP 0/3",
		"TFB 03 补员窗口行给出轴心增援 SP/Pax/Alert 与苏军每回合 3 SP")

	# 苏军增援段：每个合法集团军 HQ 给出 1/2/3 SP 选项；方面军卡（满 3 回合）开放转整编。
	var sov_state: Dictionary = state3.duplicate(true)
	sov_state["kind"] = "playing"
	sov_state["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	sov_state["sovietReinforcementHqs"] = ["B15.26", "B15.29", "B19.30", "B22.28", "B24.15", "B25.21"]
	var sov_view: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "soviet",
		"date": "1943-12-15", "turn": 1}, sov_state)
	var sov_opts: Array = sov_view.modules.replacement.window.options
	var sov_sp_opts := 0
	var found_sov_max := false
	for raw_sopt: Variant in sov_opts:
		var sopt: Dictionary = raw_sopt
		var sact: Dictionary = sopt.get("action", {}) if sopt.get("action") is Dictionary else {}
		if str(sact.get("type", "")) == "tfb-reinforce-soviet-sp":
			sov_sp_opts += 1
			if str(sact.get("hex", "")) == "B25.21" and int(sact.get("sp", 0)) == 3:
				found_sov_max = true
	expect.call(sov_sp_opts == 18 and found_sov_max,
		"TFB 03 苏军增援段投影 6 个集团军 HQ × 1/2/3 SP 共 18 个补员按钮")
	var found_front_enabled := false
	for raw_front: Variant in sov_view.modules.front_posture.get("fronts", []):
		var front_options: Array = (raw_front as Dictionary).get("options", [])
		if not front_options.is_empty() and bool((front_options[0] as Dictionary).get("enabled", false)):
			found_front_enabled = true
	expect.call(found_front_enabled, "TFB 03 苏军增援段方面军卡（满 3 回合）开放转整编按钮")

	# 轴心增援段：5 个 HQ ×（1/2 SP · 1/2 Pax · 抽 Alert）共 25 个按钮。
	var axis_state: Dictionary = state3.duplicate(true)
	axis_state["kind"] = "playing"
	axis_state["cursor"] = {"turn": 1, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	var axis_view: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "axis",
		"date": "1943-12-15", "turn": 1}, axis_state)
	var axis_opts: Array = axis_view.modules.replacement.window.options
	var found_pax := false
	var found_alert := false
	for raw_aopt: Variant in axis_opts:
		var aopt: Dictionary = raw_aopt
		var aact: Dictionary = aopt.get("action", {}) if aopt.get("action") is Dictionary else {}
		if str(aact.get("type", "")) == "tfb-reinforce-pax" and str(aact.get("hex", "")) == "B11.31" \
				and int(aact.get("pax", 0)) == 2:
			found_pax = true
		if str(aact.get("type", "")) == "tfb-reinforce-alert" and str(aact.get("hex", "")) == "B7.26":
			found_alert = true
	expect.call(axis_opts.size() == 25 and found_pax and found_alert,
		"TFB 03 轴心增援段投影 5 个 HQ ×（1/2 SP · 1/2 Pax · 抽 Alert）共 25 个按钮")

	# 撤离、到达补员记账与到达表待放置行。
	var ledger_state: Dictionary = state3.duplicate(true)
	TfbMatch._apply_scheduled_withdrawals(ledger_state, game3, "1943-12-29")
	TfbMatch._apply_arrival_grants(ledger_state, game3, "1943-12-19")
	var ledger_view: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "soviet",
		"date": "1943-12-29", "turn": 5}, ledger_state)
	var ledger_values := {}
	for row: Dictionary in ledger_view.modules.replacement.window.rows:
		ledger_values[str(row.get("label", ""))] = str(row.get("value", ""))
	expect.call(ledger_values.get("苏军 撤编 · Sov HQ 10th Gd Army", "") == "已移出 1 枚（1943-12-29）"
		and ledger_values.get("苏军 撤离 · Sov HQ 10th Gd Army", "") == "已撤离"
		and ledger_values.get("到达补员记账", "") == "1x Tiger Repl（1943-12-19）",
		"TFB 03 投影撤离十条与到达补员记账行（去掉 src: 前缀）")
	var arrival_view: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "axis",
		"date": "1943-12-19", "turn": 2}, ledger_state)
	var arrival_values := {}
	for row: Dictionary in arrival_view.modules.replacement.window.rows:
		arrival_values[str(row.get("label", ""))] = str(row.get("value", ""))
	expect.call(arrival_values.get("德军 到达 · 1x Tiger Repl", "") == "已记账（补员）"
		and arrival_values.get("德军 到达 · Ge HQ 3 Pz Army", "") == "待放置（Any detrainable hex）",
		"TFB 03 19 Dec 投影：Tiger Repl 已记账，Ge HQ 3 Pz Army 待放置")

	# 维捷布斯克三档胜负投影：轴心两格可追溯补给 → 轴心胜利档激活 + 三行事实。
	var ended_state: Dictionary = state3.duplicate(true)
	var settled: Dictionary = TfbMatch._settle_terminal(ended_state, game3)
	expect.call(settled.ok and str(ended_state.get("outcome", "")) == "axis",
		"TFB 03 投影用例：开局轴心占格且可追溯补给判轴心胜利")
	var ended_view: Dictionary = TfbProj.project({}, ended_state)
	var wv: Dictionary = ended_view.modules.weather_victory
	var bands: Array = wv.victory.get("bands", [])
	expect.call(bands.size() == 3 and str((bands[2] as Dictionary).get("label", "")).begins_with("德军：")
		and bool((bands[2] as Dictionary).get("active", false))
		and not bool((bands[0] as Dictionary).get("active", true))
		and not bool((bands[1] as Dictionary).get("active", true)),
		"TFB 03 胜负档位三行：轴心胜利档按 winner+level 激活，苏军两档未激活")
	var score_rows: Array = wv.victory.get("rows", [])
	expect.call(score_rows.size() == 3
		and str((score_rows[0] as Dictionary).get("value", "")) == "未达成"
		and str((score_rows[1] as Dictionary).get("value", "")) == "占一格或两格"
		and str((score_rows[2] as Dictionary).get("value", "")) == "已满足"
		and str(wv.victory.get("scoreText", "")) == str((ended_state.victory as Dictionary).get("label", "")),
		"TFB 03 胜负事实行：苏军两格未达成 / 轴心占一格或两格 / 无需 Kessel HQ 追溯已满足")
	expect.call(str(wv.victory.get("status", "")) == "对局结束：德军胜利",
		"TFB 03 终局状态行显示对局结束与胜方")


## TFB 02 解放攻势投影：A–D 四图 8711 格、四面方面军卡（姿态/回合/unitId 动作）、
## 5.0a 战役计分 15 行与终局状态行、barrage 不可用。
static func _tfb02(expect: Callable, compare: Callable) -> void:
	var opened2: Dictionary = TfbMatch.open("02-liberation-offensive", 11)
	expect.call(opened2.ok, "TFB 02 会话可打开")
	if not opened2.ok:
		return
	var game2: Dictionary = opened2.value
	var state2: Dictionary = game2.record.state
	var hex_rows2: Array = TfbUi._scenario_hexes("02-liberation-offensive")
	var panels2 := {}
	for raw_hex_row: Variant in hex_rows2:
		var first := str((raw_hex_row as Dictionary).get("id", "")).substr(0, 1)
		panels2[first] = int(panels2.get(first, 0)) + 1
	compare.call(hex_rows2.size(), 8711, "TFB 02 盘面范围 A–D 四图格数")
	expect.call(panels2.has("A") and panels2.has("B") and panels2.has("C") and panels2.has("D")
		and not panels2.has("E"),
		"TFB 02 盘面范围覆盖 A/B/C/D 四图且不含 E 图（%s）" % str(panels2))
	var model2: Dictionary = TfbUi.board_model({"state": state2, "scenarioId": "02-liberation-offensive"})
	var panel_counts2 := {}
	for raw_model_unit: Variant in model2.units:
		var model_unit: Dictionary = raw_model_unit
		var uhex := str(model_unit.get("hex", ""))
		panel_counts2[uhex.substr(0, 1)] = int(panel_counts2.get(uhex.substr(0, 1), 0)) + 1
	compare.call(model2.units.size(), 695, "TFB 02 board_model 初设+警报算子数")
	expect.call(panel_counts2.has("A") and panel_counts2.has("B")
		and panel_counts2.has("C") and panel_counts2.has("D"),
		"TFB 02 board_model 容纳 A–D 四图全部初设与预置警报算子（%s）" % str(panel_counts2))
	var projected2: Dictionary = TfbProj.project({}, state2)
	_expect_project(expect, compare, "tfb", TfbProj.build_profile(), projected2,
		["front_posture", "fortification", "replacement", "rail", "logistics", "offmap_air",
			"weather_victory", "reserve_box"])
	var fronts2: Array = projected2.modules.front_posture.get("fronts", [])
	var card0: Dictionary = fronts2[0] if fronts2.size() > 0 else {}
	var card1: Dictionary = fronts2[1] if fronts2.size() > 1 else {}
	var card2: Dictionary = fronts2[2] if fronts2.size() > 2 else {}
	var card3: Dictionary = fronts2[3] if fronts2.size() > 3 else {}
	var card0_opts: Array = card0.get("options", [])
	var card0_act: Dictionary = (card0_opts[0] as Dictionary).get("action", {}) if not card0_opts.is_empty() else {}
	expect.call(fronts2.size() == 4
		and str(card0.get("title", "")) == "Sov HQ 1st Baltic Front"
		and str(card0.get("postureLabel", "")) == "进攻" and str(card0.get("limitText", "")) == "进攻第 4 回合"
		and str(card0_act.get("unitId", "")) == str(card0.get("id", ""))
		and str(card1.get("title", "")) == "Sov HQ Western Front"
		and str(card1.get("postureLabel", "")) == "整编" and str(card1.get("limitText", "")) == "整编第 3 回合"
		and str(card2.get("title", "")) == "Sov HQ 2nd Belo Front" and str(card2.get("postureLabel", "")) == "整编"
		and str(card3.get("title", "")) == "Sov HQ 1st Belo Front"
		and str(card3.get("postureLabel", "")) == "进攻" and str(card3.get("limitText", "")) == "进攻第 3 回合",
		"TFB 02 投影给四面方面军卡（1st Baltic 进攻4 / Western 整编3 / 2nd Belo 整编3 / 1st Belo 进攻3），切换动作带 unitId")
	expect.call(not bool(projected2.modules.front_posture.get("barrage", {}).get("available", true)),
		"TFB 02 四面军单账本不支持 Front Barrage，投影 barrage 不可用")
	var sov_state2: Dictionary = state2.duplicate(true)
	sov_state2["kind"] = "playing"
	sov_state2["cursor"] = {"turn": 1, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	var sov_view2: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "soviet",
		"date": "1944-01-26", "turn": 1}, sov_state2)
	var enabled2 := 0
	for raw_card: Variant in sov_view2.modules.front_posture.get("fronts", []):
		var sov_opts2: Array = (raw_card as Dictionary).get("options", [])
		if not sov_opts2.is_empty() and bool((sov_opts2[0] as Dictionary).get("enabled", false)):
			enabled2 += 1
	expect.call(enabled2 == 4, "TFB 02 苏军增援段四面方面军（均满 3 回合）全部开放姿态切换按钮")
	_expect_tfb02_rows(expect, compare)


## TFB 02 §5.0a 胜负投影：终局前 15 行记分事实（11 城 + 4 项），终局后 scoreText = 轴心胜利文案。
static func _expect_tfb02_rows(expect: Callable, compare: Callable) -> void:
	var opened_r: Dictionary = TfbMatch.open("02-liberation-offensive", 11)
	if not opened_r.ok:
		expect.call(false, "TFB 02 胜负投影用例可打开会话")
		return
	var game_r: Dictionary = opened_r.value
	var state_r: Dictionary = game_r.record.state
	# 补员与增援投影：02-19 运输点已记账（不显示空名待放置）；04-08 条件块不列为待放置。
	var state_a: Dictionary = state_r.duplicate(true)
	state_a["kind"] = "playing"
	state_a["date"] = "1944-02-19"
	state_a["turn"] = 8
	state_a["cursor"] = {"turn": 8, "phasing": "soviet", "phase": "reinforcement", "first": "soviet"}
	TfbMatch._apply_arrival_grants(state_a, game_r, "1944-02-19")
	var view_a: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "soviet",
		"date": "1944-02-19", "turn": 8}, state_a)
	var rows_a: Array = view_a.modules.replacement.window.get("rows", [])
	var labels_a: Array = rows_a.map(func(row: Dictionary) -> String: return str(row.get("label", "")))
	var values_a: Array = rows_a.map(func(row: Dictionary) -> String: return str(row.get("value", "")))
	var blank_arrival := false
	for row: Dictionary in rows_a:
		if str(row.get("label", "")).ends_with("到达 · "):
			blank_arrival = true
	expect.call(not blank_arrival and labels_a.has("苏军 到达 · 3 Truck Points")
		and labels_a.has("苏军 到达 · 1 Wagon Point")
		and values_a.count("已记账（点数）") == 2
		and not values_a.has("待放置（Any Front HQ）"),
		"TFB 02 02-19 投影将运输点显示为已记账（点数）而非空名待放置")
	var state_c: Dictionary = state_r.duplicate(true)
	state_c["kind"] = "playing"
	state_c["date"] = "1944-04-08"
	state_c["turn"] = 22
	state_c["cursor"] = {"turn": 22, "phasing": "axis", "phase": "reinforcement", "first": "soviet"}
	TfbMatch._apply_arrival_grants(state_c, game_r, "1944-04-08")
	var view_c: Dictionary = TfbProj.project({"phase": "reinforcement", "actor": "axis",
		"date": "1944-04-08", "turn": 22}, state_c)
	var rows_c: Array = view_c.modules.replacement.window.get("rows", [])
	var labels_c: Array = rows_c.map(func(row: Dictionary) -> String: return str(row.get("label", "")))
	var cond_rows := 0
	for label_c: String in labels_c:
		if label_c.contains("Ge He.177") or label_c.contains("Ge 21.Pz Div") \
				or label_c.contains("Ge HG.Pz Div") or label_c.contains("Ge Heer Pz Bn") \
				or label_c.contains("Ge 5.SS Pz KG Gille Pz") or label_c.contains("Ge 7.SS Prinz Eugen") \
				or label_c.contains("Ge 114 Jager Div") or label_c.contains("Ge 22 Luftlanding Div") \
				or label_c.contains("Ge 151 Arty Bn") or label_c.contains("Receive 2x Eq4"):
			cond_rows += 1
	expect.call(cond_rows == 0 and labels_c.has("德军 到达 · Ge 152 Repl Div"),
		"TFB 02 04-08 投影只保留无条件到达 Ge 152 Repl Div，5.0a 条件块不出现在待放置行")
	# 1.8a 四月泥泞终局：flight=null 的天气行不显示 <null>。
	var state_w: Dictionary = state_r.duplicate(true)
	state_w["weather"] = {"ground": "mud", "flight": null, "ice": false}
	var view_w: Dictionary = TfbProj.project({}, state_w)
	var w_rows: Array = view_w.modules.weather_victory.weather.get("rows", [])
	var w_values: Array = w_rows.map(func(row: Dictionary) -> String: return str(row.get("value", "")))
	expect.call(w_rows.size() == 2 and not w_values.has("<null>")
		and w_values.has("泥泞") and w_values.has("未冻结"),
		"TFB 02 april-mud 终局 flight=null 时天气投影跳过飞行行，不显示 <null>")
	TfbMatch._settle_terminal(state_r, game_r)
	var view_r: Dictionary = TfbProj.project({}, state_r)
	var wv2: Dictionary = view_r.modules.weather_victory
	var rows2: Array = wv2.victory.get("rows", [])
	var last_row: Dictionary = rows2.back() if not rows2.is_empty() else {}
	var first_row: Dictionary = rows2[0] if not rows2.is_empty() else {}
	compare.call(rows2.size(), 15, "TFB 02 §5.0a 战役计分事实行数（11 城 + 4 项）")
	expect.call(str(first_row.get("label", "")) == "苏军·明斯克"
		and str(first_row.get("value", "")) == "未控制 / 0 VP"
		and str(last_row.get("label", "")) == "紧急增援 / STAVKA 呼吁（未接线）"
		and str(last_row.get("value", "")) == "0 VP",
		"TFB 02 计分事实行：首行明斯克 未控制/0 VP，末行紧急增援/STAVKA 未接线 0 VP")
	expect.call(str(wv2.victory.get("scoreText", "")) == str(state_r.get("victory", {}).get("label", ""))
		and str(wv2.victory.get("scoreText", "")) == "轴心胜利：净 VP 1 ≤ 3"
		and str(wv2.victory.get("status", "")) == "对局结束：德军胜利",
		"TFB 02 终局投影 scoreText 与状态行：轴心胜利（净 VP 1 ≤ 3）")


static func _crimea(expect: Callable, compare: Callable) -> void:
	var opened: Dictionary = CrimeaMatch.open("03-eviction-notice", 11)
	expect.call(opened.ok, "克里米亚 03 会话可打开")
	if not opened.ok:
		return
	var projected: Dictionary = CrimeaProj.project({}, opened.value.record.state)
	_expect_project(expect, compare, "crimea", CrimeaProj.build_profile(), projected,
		["fortification", "replacement", "rail", "logistics", "offmap_air", "weather_victory",
			"crossing", "reserve_box"])
	var weather_rows: Array = projected.modules.weather_victory.weather.rows
	for row: Dictionary in weather_rows:
		var value := str(row.get("value", ""))
		expect.call(not value.contains("{") and not value.contains("\""),
			"克里米亚天气行不显示字典字面量：%s" % str(row.get("label", "")))
	var ice_rows: Array = weather_rows.filter(
		func(row: Dictionary) -> bool: return str(row.get("label", "")) == "刻赤冰情")
	expect.call(not ice_rows.is_empty(), "克里米亚投影包含刻赤冰情行")
	if not ice_rows.is_empty():
		compare.call(str((ice_rows.back() as Dictionary).get("value", "")).begins_with("未封冻"), true,
			"刻赤冰情投影为可读状态")


static func _expect_project(expect: Callable, compare: Callable, work: String, profile: Dictionary,
		projected: Dictionary, enabled_expected: Array) -> void:
	var profile_check: Dictionary = Contract.validate_profile(profile)
	var view_check: Dictionary = Contract.validate_view(projected)
	expect.call(profile_check.ok, "%s profile 通过契约校验" % work)
	expect.call(view_check.ok, "%s 投影通过契约校验：%s" % [work, str(view_check.errors)])
	var enabled: Array = []
	for module_id: String in Contract.MODULE_ORDER:
		if Contract.module_enabled(projected, module_id):
			enabled.append(module_id)
	compare.call(enabled, enabled_expected, "%s 启用模块集合" % work)
	var panel = L2Panel.new()
	panel.set_l2(profile, projected)
	var texts: Array = []
	_collect_labels(panel, texts)
	expect.call(not texts.is_empty(), "%s 投影可交给共享面板渲染" % work)
	panel.free()


static func _options(expect: Callable, compare: Callable) -> void:
	var options: Dictionary = Session.series_options_from_rules(["21.2", "HR-7", "4.1"])
	compare.call(options.get("proportionalLoss", false), true, "21.2 映射比例损失")
	compare.call(options.get("artilleryFactors", false), true, "HR-7 映射炮兵因子")
	expect.call(not options.has("4.1"), "作品专有规则号不注入共享系列选项")
	var jansen: Dictionary = Session.series_options_from_rules(["4.2"])
	compare.call(jansen.get("jansenFuel", false), true, "4.2 映射通规 Jansen 选项")
	var Bridge := preload("res://scripts/session/native_bridge.gd")
	var bridge: Variant = Bridge.new()
	var tfb_parsed := {"workId": "tfb", "seriesOptions": {}, "opening": {}}
	bridge._apply_start_options(tfb_parsed, {"optionalRules": ["4.2", "4.1"]})
	expect.call(tfb_parsed.seriesOptions.get("jansenFuel", false) == true
		and not tfb_parsed.opening.has("optionalRules"),
		"通规 Jansen 选项经原生桥写入 seriesOptions，非第三冬不落作品专有 opening 规则")
	var ttw_parsed := {"workId": "third-winter", "seriesOptions": {}, "opening": {}}
	bridge._apply_start_options(ttw_parsed, {"optionalRules": ["4.2", "4.1"]})
	expect.call(ttw_parsed.seriesOptions.get("jansenFuel", false) == true
		and (ttw_parsed.opening.get("optionalRules", []) as Array).has("4.2")
		and (ttw_parsed.opening.get("optionalRules", []) as Array).has("4.1"),
		"第三冬同时保留 seriesOptions 与旧 opening.optionalRules")
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 11, options)
	expect.call(opened.ok, "TFB 带系列可选规则可打开")
	if opened.ok:
		var state: Dictionary = opened.value.record.state
		var saved: Dictionary = state.get("seriesRules", {})
		expect.call(saved.get("options", {}).get("proportionalLoss", false) == true, "TFB 记录系列选项")
	var crimea: Dictionary = CrimeaMatch.open("03-eviction-notice", 11, options)
	expect.call(crimea.ok, "克里米亚带系列可选规则可打开")
	if crimea.ok:
		var state: Dictionary = crimea.value.record.state
		expect.call(state.get("seriesRules", {}).get("options", {}).get("artilleryFactors", false) == true,
			"克里米亚记录系列选项")
	_options_rule_consumption(expect, compare)


static func _options_rule_consumption(expect: Callable, compare: Callable) -> void:
	var defaults := SeriesRules.options_from_state({})
	compare.call(defaults.get("proportionalLoss", true), false, "无系列规则状态回退 21.2 默认关")
	compare.call(defaults.get("artilleryFactors", true), false, "无系列规则状态回退 HR-7 默认关")
	compare.call(defaults.get("supplyCaches", true), false, "§21.10 缓存选项保持未启用默认关")
	var facts := {"attacking": true, "strength": 6.0, "printedRe": 3.0, "printedSteps": 3,
		"stepsLost": 1, "supplied": true, "terrain": "Open", "combatClass": "other"}
	var batteries := [{"id": "b1", "strength": 10, "remainingSteps": 1, "usedRe": 0,
		"firingFactors": 4, "barrageFactor": 1}]
	var proportional: Dictionary = Session.series_options_from_rules(["21.2"])
	var artillery: Dictionary = Session.series_options_from_rules(["HR-7"])
	for work: String in ["tfb", "crimea"]:
		var is_tfb := work == "tfb"
		var base_open: Dictionary = _open_work_options(work, {})
		var loss_open: Dictionary = _open_work_options(work, proportional)
		var fire_open: Dictionary = _open_work_options(work, artillery)
		expect.call(base_open.ok and loss_open.ok and fire_open.ok, "%s 可按默认/21.2/HR-7 打开会话" % work)
		if not (base_open.ok and loss_open.ok and fire_open.ok):
			continue
		var base_state: Dictionary = base_open.value.record.state
		var loss_state: Dictionary = loss_open.value.record.state
		var fire_state: Dictionary = fire_open.value.record.state
		var base_strength: float = TfbOptions.combat_strength(facts, {}, base_state) if is_tfb \
			else CrimeaOptions.combat_strength(facts, {}, base_state)
		var loss_strength: float = TfbOptions.combat_strength(facts, {}, loss_state) if is_tfb \
			else CrimeaOptions.combat_strength(facts, {}, loss_state)
		compare.call(is_equal_approx(base_strength, 3.0), true,
			"%s 未开 21.2 时按步损减半计战斗强度" % work)
		compare.call(is_equal_approx(loss_strength, 4.0), true,
			"%s 开启 21.2 后按比例损失计战斗强度" % work)
		var denied: Dictionary = TfbOptions.barrage_volley(batteries, base_state) if is_tfb \
			else CrimeaOptions.barrage_volley(batteries, base_state)
		expect.call(not denied.ok and denied.get("errorCode", "") == "barrage_battery",
			"%s 未开 HR-7 时拒绝炮兵只打部分轰炸值" % work)
		var fired: Dictionary = TfbOptions.barrage_volley(batteries, fire_state) if is_tfb \
			else CrimeaOptions.barrage_volley(batteries, fire_state)
		expect.call(fired.ok, "%s 开启 HR-7 后接受炮兵发射因子" % work)
		if fired.ok:
			compare.call(float(fired.value.get("strength", 0)), 4.0, "%s HR-7 按所选因子折算轰炸强度" % work)


static func _open_work_options(work: String, options: Dictionary) -> Dictionary:
	if work == "tfb":
		return TfbMatch.open("05-partisan-army", 11, options)
	return CrimeaMatch.open("03-eviction-notice", 11, options)


static func _collect_labels(node: Node, texts: Array) -> void:
	if node is Label:
		var text := (node as Label).text
		if text != "":
			texts.append(text)
	for child: Node in node.get_children():
		_collect_labels(child, texts)