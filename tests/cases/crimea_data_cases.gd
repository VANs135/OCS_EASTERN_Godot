extends RefCounted

const Catalog := preload("res://works/crimea/data/catalog.gd")
const Opening := preload("res://works/crimea/runtime/opening.gd")
const Linked := preload("res://scripts/session/linked_campaigns.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var loaded := Catalog.load_catalog()
	expect.call(loaded.ok, "克里米亚定稿数据可读：%s" % loaded.get("errorMessage", ""))
	if not loaded.ok:
		return
	var catalog: Dictionary = loaded.value
	expect.call(catalog.units.size() == 483 and catalog.scenarios.size() == 7,
		"单位 ID 全部入库，七份剧本均登记")
	var infantry: Dictionary = catalog.units[catalog.unitIdsByName["Ge 50 Inf Div"]]
	expect.call(infantry.profile.front.A == "16" and infantry.profile.back.MA == "5",
		"单位正反面数值从分库补齐")
	var scenarios := {}
	var initial_count := 0
	var arrival_count := 0
	for id: String in catalog.scenarios:
		var result := Catalog.scenario_data(catalog, id)
		expect.call(result.ok, "装载 %s：%s" % [id, result.get("errorMessage", "")])
		if not result.ok:
			return
		scenarios[id] = result.value
		initial_count += result.value.setup.units.size()
		arrival_count += result.value.arrivals.size()
		if not result.value.linkedOnly:
			var opening := Opening.prepare(id, 123)
			expect.call(opening.ok and not opening.value.weather.rolled,
				"%s 装配首回合预设天气：%s" % [id, opening.get("errorMessage", "")])
	expect.call(initial_count == 741 and arrival_count == 77, "全部初设与印刷增援块计数可复验")
	_independent(scenarios, expect)
	_linked(expect)


static func _independent(scenarios: Dictionary, expect: Callable) -> void:
	var passage: Dictionary = scenarios["01-rite-of-passage"]
	var blocks := Catalog.arrivals_for(passage, "1941-10-05", "axis")
	expect.call(blocks.size() == 1 and blocks[0].entries.size() > 0
		and Catalog.arrivals_for(passage, "1941-10-01", "axis").is_empty(),
		"到达按印刷日期和阵营索引")
	var tiger: Dictionary = scenarios["02-tiger-by-the-tail"]
	expect.call(tiger.setup.random_draws.size() == 10 and tiger.setup.air[0].location.kind == "airbase-choice",
		"抽取请求与自由机场布设保留为待选")
	var liberation: Dictionary = scenarios["07-liberation-offensive"]
	var choices: Array = liberation.setup.units.filter(func(row: Dictionary) -> bool:
		return row.location.kind == "choice")
	expect.call(not choices.is_empty() and not choices[0].location.has("hex"),
		"任意格布设不会固定到源文件的编辑锚点")
	var boxes: Array = liberation.setup.units.filter(func(row: Dictionary) -> bool:
		return row.location.kind == "box")
	expect.call(not boxes.is_empty() and boxes[0].location.id == "novorossiysk",
		"地图外盒与固定格部署分开装载")
	var sturgeon: Dictionary = scenarios["04-sturgeon-catch"]
	var cross: Dictionary = scenarios["05-cross-of-iron"]
	expect.call(sturgeon.arrivals.is_empty() and sturgeon.optional.size() == 4,
		"钓鲟行动只有可选套件")
	expect.call(cross.conditional.size() == 7 and liberation.conditional.is_empty(),
		"第 4 乌克兰方面军条件段归属正确剧本")
	expect.call(Opening.prepare("06-sword-of-damocles", 0).get("errorCode") == "crimea:linked-scenario",
		"达摩克利斯之剑只通过联动开局")


static func _linked(expect: Callable) -> void:
	var result := Linked.prepare("ttw-crimea", "january", 123)
	expect.call(result.ok, "1 月联动初设可装配：%s" % result.get("errorMessage", ""))
	if not result.ok:
		return
	var state: Dictionary = result.value
	var opening: Dictionary = state.openingData
	expect.call(opening.setup.units.size() == 1068 and opening.setup.air.size() == 120,
		"联动读取合并稿，不重复叠加 F 图独立底稿")
	expect.call(opening.turnDates.size() == 27 and not opening.turnDates.has("1944-02-29")
		and state.weatherByGroup.crimea.ice and state.weatherRolls.is_empty(),
		"按印刷回合轨和首回合已冻的刻赤海峡启动")
	expect.call(opening.objectives.vp.start == 2 and opening.objectives.terminal.turn == 27
		and opening.objectives.terminal.bands.size() == 3, "装载合并战役的起始 VP 和完整档位")
	var moved: Array = opening.setup.units.filter(func(row: Dictionary) -> bool: return row.ref == "Sov 116 UR Bde")
	expect.call(moved.size() == 1 and moved[0].at.map == "F" and state.board.hexes.has(moved[0].worldHex),
		"转隶单位仅在 F 图装配并投影到世界格")
	var arrivals: Array = opening.arrivalsByDate["1944-02-05"]
	var torpedo := false
	for block: Dictionary in arrivals:
		for row: Dictionary in block.entries:
			if row.ref == "Sov IL.4 Naval Torp":
				torpedo = opening.unitDefinitions[row.unitId].source_db == "crm"
	expect.call(torpedo, "联动增援缺项由克里米亚正式单位 ID 补齐")
