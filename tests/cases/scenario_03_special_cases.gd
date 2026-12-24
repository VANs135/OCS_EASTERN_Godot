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
	_test_setup_choice_catalog(data, expect)


## 03 的自由初设条目 `Sov 76 AA Div`（`land:id:2456`）须与剧本 catalog 同源：
## 定义在 catalog 中登记且与条目标签/阵营一致、候选格都在剧本格网内、不重复登记固定初设。
## 初设包指纹形态与剧本数据清单的同源可用性一并核对。
static func _test_setup_choice_catalog(data: Dictionary, expect: Callable) -> void:
	var definition_id := "land:id:2456"
	var view: Dictionary = data.get("view", {}) if data.get("view") is Dictionary else {}
	var catalog: Dictionary = view.get("catalog", {}) if view.get("catalog") is Dictionary else {}
	var definitions: Dictionary = catalog.get("definitions", {}) if catalog.get("definitions") is Dictionary else {}
	var definition: Dictionary = definitions.get(definition_id, {}) if definitions.get(definition_id) is Dictionary else {}
	expect.call(not definition.is_empty() and str(definition.get("name", "")) == "Sov 76 AA Div"
		and str(definition.get("side", "")) == "soviet" and str(definition.get("sourceId", "")) == "2456",
		"03 catalog 登记 Sov 76 AA Div（land:id:2456）且名称/阵营/源号一致")
	var opening: Dictionary = data.get("opening", {})
	var matched: Array = []
	for raw: Variant in (opening.get("setupChoices", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("definition", "")) == definition_id:
			matched.append(raw)
	expect.call(matched.size() == 1, "03 初设选条只登记一次 Sov 76 AA Div")
	if matched.is_empty():
		return
	var choice: Dictionary = matched[0]
	var hexes: Dictionary = {}
	for raw_hex: Variant in (data.get("hexIds", []) as Array):
		hexes[str(raw_hex)] = true
	var outside := []
	for raw_hex: Variant in (choice.get("candidates", []) as Array):
		if not hexes.has(str(raw_hex)):
			outside.append(str(raw_hex))
	expect.call(int(choice.get("count", 0)) == 1 and str(choice.get("side", "")) == "soviet"
		and str(choice.get("label", "")) == str(definition.get("name", "")) and outside.is_empty(),
		"03 初设选条与 catalog 同名同方、候选格在剧本格网内")
	var duplicated := 0
	for raw_unit: Variant in (opening.get("units", {}) as Dictionary).values():
		if raw_unit is Dictionary:
			var unit: Dictionary = raw_unit
			if str(unit.get("definition", unit.get("definitionId", ""))) == definition_id:
				duplicated += 1
	expect.call(duplicated == 0, "03 初设选条不与固定初设重复登记")
	expect.call(str(data.get("fingerprint", "")).length() == 64,
		"03 初设包指纹与剧本数据清单同源可用")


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