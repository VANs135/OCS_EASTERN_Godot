extends RefCounted

## TTW 03「红色雷霆」p.22 的专规事实：
## 在场仅 3 个方面军（第 4 乌克兰因克里米亚未部署），8 Apr 视为第 1 乌克兰与
## 玩家自选的另一个方面军进攻姿态的第 5 回合；不使用炮兵弹幕标记；
## 苏军补给源为任何公路/铁路进入 A、C 图东缘处；连续三次泥泞即提前终局（1.8）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Weather := preload("res://works/third-winter/rules/campaign_weather.gd")
const Victory := preload("res://works/third-winter/rules/campaign_victory.gd")
const ScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")

const PACK := "works/third-winter/data/packs/03-opening-data.json"
const SCENARIO := "03-red-thunder"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(PACK, SCENARIO)
	expect.call(bundle.ok, "03 数据包可读")
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var made := Campaign.create_record(data.opening, 11.0, data)
	expect.call(made.ok, "03 可建盘")
	if not made.ok:
		return
	var state: Dictionary = made.value.state
	_test_fronts(state, expect)
	_test_posture_choice(state, data, expect)
	_test_no_barrage(state, expect)
	_test_supply_edges(data, expect)
	_test_markers(state, data, expect)
	_test_mud_end(state, data, expect)


## p.22 的 Wrong Gauge 六格与 RVGK-1 记在 C 图 34–35 行（接缝重复行），
## 03 只用 A、C 两图的实体格，标记必须落在 hexIds 内，否则盘面放不下。
static func _test_markers(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	var hexes: Array = data.get("hexIds", [])
	var markers: Array = data.get("opening", {}).get("mapMarkers", [])
	expect.call(markers.size() == 25, "03 标记条目 25 条")
	var outside := []
	var gauges := []
	for marker: Dictionary in markers:
		var hex := str(marker.get("hex", ""))
		if not hexes.has(hex):
			outside.append("%s@%s" % [marker.get("ref"), hex])
		if str(marker.get("ref", "")) == "Wrong Gauge":
			gauges.append(hex)
	expect.call(outside.is_empty(), "03 所有标记都在图内：%s" % [outside])
	expect.call(gauges.size() == 6, "03 Wrong Gauge 六格（p.22）")
	expect.call(gauges.has("A41.1"), "C41.35 落到实体格 A41.1")
	var rvgk_now := []
	for marker: Dictionary in markers:
		if str(marker.get("ref", "")) == "RVGK-1 Marker":
			rvgk_now.append(str(marker.get("hex", "")))
	expect.call(rvgk_now == ["A58.1"], "RVGK-1 标记在实体格 A58.1")


static func _test_fronts(state: Dictionary, expect: Callable) -> void:
	var fronts: Array = state.get("campaign", {}).get("fronts", [])
	expect.call(fronts.size() == 3, "03 在场仅 3 个方面军")
	var offensive: Array = []
	for front: Dictionary in fronts:
		if str(front.get("posture", "")) == "offensive":
			offensive.append(front)
	expect.call(offensive.size() == 2, "03 开局的进攻方面军恰为 2 个")
	var first := {}
	for front: Dictionary in offensive:
		if int(front.get("front", 0)) == 1:
			first = front
	expect.call(not first.is_empty(), "第 1 乌克兰方面军进攻姿态")
	expect.call(int(first.get("turnsInPosture", 0)) >= 5, "第 1 乌克兰已在进攻第 5 回合")


## p.22：8 Apr 视为第 1 乌克兰与「任一其他方面军（玩家自选）」进攻第 5 回合。
## 默认第 2 乌克兰；苏军初设阶段可改选第 3 乌克兰，其余不变。
static func _test_posture_choice(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	expect.call(not ScenarioRules.posture_choice(data).is_empty(), "03 登记方面军自选专规")
	var f2 := _front(state, 2)
	var f3 := _front(state, 3)
	expect.call(str(f2.get("posture", "")) == "offensive" and int(f2.get("turnsInPosture", 0)) == 5,
		"03 默认第 2 乌克兰按第 5 回合进攻")
	expect.call(str(f3.get("posture", "")) == "regrouping" and int(f3.get("turnsInPosture", -1)) == 0,
		"03 默认第 3 乌克兰守势")
	var rows := ScenarioRules.setup_posture_rows(state, data, "soviet", 0)
	expect.call(rows.size() == 1
		and int(rows[0].actions[0].front) == 3
		and str(rows[0].actions[0].type) == ScenarioRules.TYPE_CHOOSE_POSTURE,
		"03 初设入口提供改选第 3 乌克兰")
	expect.call(ScenarioRules.setup_posture_rows(state, data, "axis", 0).is_empty(),
		"03 轴心看不到改选入口")
	var axis_try := Campaign.apply(state, "axis",
		{"type": ScenarioRules.TYPE_CHOOSE_POSTURE, "front": 3}, data)
	expect.call(not axis_try.ok, "03 轴心不能自选进攻方面军")
	var bad := Campaign.apply(state, "soviet",
		{"type": ScenarioRules.TYPE_CHOOSE_POSTURE, "front": 4}, data)
	expect.call(not bad.ok, "03 不在候选中的方面军被拒")
	var fixed := Campaign.apply(state, "soviet",
		{"type": ScenarioRules.TYPE_CHOOSE_POSTURE, "front": 1}, data)
	expect.call(not fixed.ok, "03 第 1 乌克兰固定进攻，不能作为改选项")
	var chosen := Campaign.apply(state, "soviet",
		{"type": ScenarioRules.TYPE_CHOOSE_POSTURE, "front": 3}, data)
	expect.call(chosen.ok, "03 苏军初设阶段可改选第 3 乌克兰进攻")
	if not chosen.ok:
		return
	var next: Dictionary = chosen.value
	var n2 := _front(next, 2)
	var n3 := _front(next, 3)
	var n1 := _front(next, 1)
	expect.call(str(n3.get("posture", "")) == "offensive" and int(n3.get("turnsInPosture", 0)) == 5,
		"03 改选后第 3 乌克兰按第 5 回合进攻")
	expect.call(str(n2.get("posture", "")) == "regrouping" and int(n2.get("turnsInPosture", -1)) == 0,
		"03 改选后第 2 乌克兰回到守势起点")
	expect.call(str(n1.get("posture", "")) == "offensive" and int(n1.get("turnsInPosture", 0)) == 5,
		"03 改选不影响第 1 乌克兰")
	var rows_after := ScenarioRules.setup_posture_rows(next, data, "soviet", 1)
	expect.call(rows_after.size() == 1 and int(rows_after[0].actions[0].front) == 2,
		"03 改选后入口只提供改回第 2 乌克兰")
	var back := Campaign.apply(next, "soviet",
		{"type": ScenarioRules.TYPE_CHOOSE_POSTURE, "front": 2}, data)
	expect.call(back.ok, "03 可改回第 2 乌克兰")
	if back.ok:
		var reverted: Dictionary = back.value
		expect.call(str(_front(reverted, 2).get("posture", "")) == "offensive"
			and int(_front(reverted, 2).get("turnsInPosture", 0)) == 5
			and str(_front(reverted, 3).get("posture", "")) == "regrouping",
			"03 改回后第 2 乌克兰进攻、第 3 乌克兰守势")


static func _front(state: Dictionary, number: int) -> Dictionary:
	for raw: Variant in (state.get("campaign", {}).get("fronts", []) as Array):
		if raw is Dictionary and int((raw as Dictionary).get("front", 0)) == number:
			return raw
	return {}


static func _test_no_barrage(state: Dictionary, expect: Callable) -> void:
	var markers: Array = state.get("campaign", {}).get("barrageMarkers", [])
	expect.call(markers.is_empty(), "03 无炮兵弹幕标记")


static func _test_supply_edges(data: Dictionary, expect: Callable) -> void:
	var sources: Dictionary = data.view.get("supplySources", {})
	var soviet: Array = sources.get("soviet", [])
	var axis: Array = sources.get("axis", [])
	expect.call(not soviet.is_empty(), "03 苏军补给源非空")
	expect.call(not axis.is_empty(), "03 轴心补给源非空")
	var soviet_ok := soviet.all(func(hex: String) -> bool: return _column(hex) == 62)
	expect.call(soviet_ok, "03 苏军补给源都在 A、C 图东缘（62 列）")


static func _test_mud_end(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	expect.call(Victory.uses_campaign_points(data), "03 按 5.0 战役计分")
	var dates: Array = data.view.get("turnDates", [])
	expect.call(dates.size() == int(data.view.scenario.turns), "03 回合日期与回合数一致")
	expect.call(str(dates[0]) == "1944-04-08", "03 首回合是 8 Apr 1944")
	var prescribed: Dictionary = data.opening.get("weather", {})
	var history: Dictionary = Weather.initial_history()
	var mud_run := 0
	var ends := false
	for i: int in dates.size():
		var parts: PackedStringArray = str(dates[i]).split("-")
		var date := {"month": int(parts[1]), "day": int(parts[2])}
		var resolved: Dictionary = Weather.resolve(date, history,
			func(_check: String) -> int: return 4,
			prescribed if i == 0 else {}, Weather.THAW_TIMING, true)
		if not bool(resolved.get("ok", false)):
			expect.call(false, "03 第 %d 回合天气可解析" % (i + 1))
			return
		history = resolved.state
		if str(resolved.weather.ground) == "mud":
			mud_run += 1
		var hit := bool(resolved.get("endGame", false))
		if i == 0:
			expect.call(str(resolved.weather.ground) == "mud", "03 首回合天气为 Mud")
			expect.call(not hit, "03 首回合不终局")
		elif mud_run >= 3 and not ends:
			ends = true
			expect.call(hit, "03 连续三次泥泞即提前终局")
	expect.call(ends, "03 泥泞终局路径被走到")


static func _column(hex: String) -> int:
	var text := hex.strip_edges().trim_prefix("A").trim_prefix("C")
	var parts: PackedStringArray = text.split(".")
	if parts.size() < 2:
		return -1
	return int(parts[0].to_int()) if parts[0].is_valid_int() else -1