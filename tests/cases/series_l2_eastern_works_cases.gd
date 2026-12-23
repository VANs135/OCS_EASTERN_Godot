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