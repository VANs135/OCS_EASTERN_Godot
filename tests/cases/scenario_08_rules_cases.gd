extends RefCounted

## TTW S08 瓶中蝎 p.53 — 剧本专属限制：
## 第 1 回合双方不收 SP 或可变增援；不使用 Front HQ，苏军全部按第 1/2 乌克兰
## 进攻姿态；苏军两个弹幕标记仅第 1 回合可用；随机事件仅普通事件 41–42，
## 且苏军开局持有重掷计数器。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const ScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const Reinforcement := preload("res://works/third-winter/rules/reinforcement.gd")
const CombatLosses := preload("res://works/third-winter/rules/combat_losses.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")

const S08 := "08-korsun-pocket"
## 08 初设局面里撤掉轴心司令部后唯一断补的轴心战斗单位（残部夹具 base 状态）。
const BARRAGE_VP_UNIT := "setup:land:id:4031:1"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_first_turn_awards(expect)
	_test_front_hq(expect)
	_test_front_posture(expect)
	_test_barrage_markers(expect)
	_test_random_events(expect)
	_test_air_army_columns(expect)
	_test_variable_supply(expect)
	_test_barrage_vp(expect)
	_test_overlay(expect)


static func _test_first_turn_awards(expect: Callable) -> void:
	expect.call(_code(ScenarioJudges.scorpion_first_turn_award_refusal(1, "sp", true)) == "s08:first-turn-award",
		"08 第 1 回合不收 SP")
	expect.call(_code(ScenarioJudges.scorpion_first_turn_award_refusal(1, "variable-reinforcement", true)) == "s08:first-turn-award",
		"08 第 1 回合不收可变增援")
	expect.call(ScenarioJudges.scorpion_first_turn_award_refusal(1, "sp", false) == null,
		"08 第 1 回合未发放时放行")
	expect.call(ScenarioJudges.scorpion_first_turn_award_refusal(2, "sp", true) == null,
		"08 第 2 回合起可正常收 SP")
	expect.call(ScenarioJudges.scorpion_first_turn_award_refusal(1, "fixed-reinforcement", true) == null,
		"08 第 1 回合固定增援不受限")


static func _test_front_hq(expect: Callable) -> void:
	expect.call(_code(ScenarioJudges.scorpion_front_hq_refusal(true)) == "s08:front-hq-unused",
		"08 不使用 Front HQ")
	expect.call(ScenarioJudges.scorpion_front_hq_refusal(false) == null, "08 未使用 Front HQ 时放行")


static func _test_front_posture(expect: Callable) -> void:
	var offensive := [
		{"front": 1, "posture": "offensive"},
		{"front": 2, "posture": "offensive"},
	]
	expect.call(ScenarioJudges.scorpion_front_posture_refusal(offensive) == null,
		"08 苏军按第 1/2 乌克兰进攻姿态")
	var regrouping: Array = offensive.duplicate(true)
	regrouping[1].posture = "regrouping"
	expect.call(_code(ScenarioJudges.scorpion_front_posture_refusal(regrouping)) == "s08:front-posture",
		"08 苏军方面军必须保持进攻姿态")
	var third: Array = offensive.duplicate(true)
	third[1].front = 3
	expect.call(_code(ScenarioJudges.scorpion_front_posture_refusal(third)) == "s08:front-posture",
		"08 苏军只归属第 1/2 乌克兰方面军")
	var missing: Array = offensive.slice(0, 1)
	expect.call(_code(ScenarioJudges.scorpion_front_posture_refusal(missing)) == "s08:front-posture",
		"08 必须同时登记第 1/2 乌克兰方面军")


static func _test_barrage_markers(expect: Callable) -> void:
	expect.call(ScenarioJudges.scorpion_barrage_marker_refusal(1) == null, "08 第 1 回合可用弹幕标记")
	expect.call(_code(ScenarioJudges.scorpion_barrage_marker_refusal(2)) == "s08:barrage-turn",
		"08 弹幕标记第 2 回合起不可用")


static func _test_random_events(expect: Callable) -> void:
	expect.call(ScenarioJudges.scorpion_random_event_refusal({"category": "common", "roll": 41}) == null,
		"08 允许普通事件 41")
	expect.call(ScenarioJudges.scorpion_random_event_refusal({"category": "common", "roll": 42}) == null,
		"08 允许普通事件 42")
	expect.call(_code(ScenarioJudges.scorpion_random_event_refusal({"category": "common", "roll": 43})) == "s08:random-event",
		"08 拒绝其他普通事件")
	expect.call(_code(ScenarioJudges.scorpion_random_event_refusal({"category": "campaign", "roll": 41})) == "s08:random-event",
		"08 拒绝战役随机事件")


## TTW S08 p.53 — 2 空军军只在 s8.xx 列（含）以西、5 空军军只在 s9.xx 列（含）以东执行任务；
## 独立飞机全图任意。分区是剧本数据，未登记分区的剧本不加此限制。
static func _test_air_army_columns(expect: Callable) -> void:
	var data := {"view": {"scenario": {"id": S08}}}
	var other := {"view": {"scenario": {"id": "01-dnepr-battles"}}}
	var second := {"airArmy": "2"}
	var fifth := {"airArmy": "5"}
	var independent := {"airArmy": null}
	expect.call(ScenarioRules.air_army_column_refusal(data, "2", 8) == "", "08 2 空军军在西侧 s8 列放行")
	expect.call(ScenarioRules.air_army_column_refusal(data, "2", 9) == "ttw:air-army-column",
		"08 2 空军军越到 s9 列被拒")
	expect.call(ScenarioRules.air_army_column_refusal(data, "5", 9) == "", "08 5 空军军在东侧 s9 列放行")
	expect.call(ScenarioRules.air_army_column_refusal(data, "5", 8) == "ttw:air-army-column",
		"08 5 空军军越到 s8 列被拒")
	expect.call(ScenarioRules.air_army_column_refusal(data, "", 3) == "", "08 独立飞机不受列号分区限制")
	expect.call(ScenarioRules.air_army_columns(other).is_empty(), "未登记分区的剧本不加空军分区")
	expect.call(ScenarioRules.air_army_column_refusal(other, "2", 9) == "",
		"其他剧本的 2 空军军不受 08 分区约束")
	expect.call(AirBases.soviet_restriction("fighter-sweep", [second],
		{"kind": "hex", "hex": "s9.13"}, data) == "ttw:air-army-column",
		"08 任务入口拦截 2 空军军越界任务")
	expect.call(AirBases.soviet_restriction("fighter-sweep", [fifth],
		{"kind": "hex", "hex": "s8.13"}, data) == "ttw:air-army-column",
		"08 任务入口拦截 5 空军军越界任务")
	expect.call(AirBases.soviet_restriction("fighter-sweep", [independent],
		{"kind": "hex", "hex": "s9.13"}, data) == null, "08 独立飞机任务入口放行")
	expect.call(AirBases.soviet_restriction("fighter-sweep", [second],
		{"kind": "hex", "hex": "s9.13"}, other) == null, "其他剧本不套用 08 分区")
	expect.call(AirBases.soviet_restriction("fighter-sweep", [second, fifth],
		{"kind": "hex", "hex": "s9.13"}, data) == "ttw:3.2d", "08 不同集团军不得混编")
	expect.call(AirBases.soviet_restriction("hip-shoot", [independent],
		{"kind": "hex", "hex": "s9.13"}, data) == "ttw:3.2a", "08 苏军不得低空扫射")


## TTW S08 p.53 — 可变补给表：苏军 2-5 = 5 SP、6-8 = 6 SP、9-12 = 7 SP；
## 轴心 2-3 = 4 SP、4-10 = 5 SP、11-12 = 6 SP。
static func _test_variable_supply(expect: Callable) -> void:
	for total in [2, 3, 4, 5]:
		expect.call(Reinforcement.variable_supply_sp("soviet", total) == 5,
			"08 苏军 2d6 %d 得 5 SP" % total)
	for total in [6, 7, 8]:
		expect.call(Reinforcement.variable_supply_sp("soviet", total) == 6,
			"08 苏军 2d6 %d 得 6 SP" % total)
	for total in [9, 10, 11, 12]:
		expect.call(Reinforcement.variable_supply_sp("soviet", total) == 7,
			"08 苏军 2d6 %d 得 7 SP" % total)
	for total in [2, 3]:
		expect.call(Reinforcement.variable_supply_sp("axis", total) == 4,
			"08 轴心 2d6 %d 得 4 SP" % total)
	for total in [4, 7, 10]:
		expect.call(Reinforcement.variable_supply_sp("axis", total) == 5,
			"08 轴心 2d6 %d 得 5 SP" % total)
	for total in [11, 12]:
		expect.call(Reinforcement.variable_supply_sp("axis", total) == 6,
			"08 轴心 2d6 %d 得 6 SP" % total)


## TTW S08 p.53 — 断补轴心单位每损失一步记 1 VP，含“任何原因（损耗、轰炸、战斗）”。
## 战斗/损耗口径已由战斗损失与残部用例看住，本用例专钉炮兵轰炸口径。
static func _test_barrage_vp(expect: Callable) -> void:
	var fixture: Dictionary = _document("works/third-winter/data/packs/08-remnant-gen.json")
	var bundle: Dictionary = _document("works/third-winter/data/packs/08-opening-data.json")
	if fixture.is_empty() or bundle.is_empty():
		expect.call(false, "08 轰炸 VP 用例可读夹具")
		return
	var scenarios: Array = fixture.get("scenarios", [])
	var base: Dictionary = (scenarios[0].get("base", {}) as Dictionary).duplicate(true)
	var hex := str(base.get("units", {}).get(BARRAGE_VP_UNIT, {}).get("hex", ""))
	expect.call(hex != "", "08 轰炸 VP · 夹具含受测单位")
	if hex == "":
		return
	var in_trace := _barrage_pending(base, hex)
	expect.call(not CombatLosses.axis_out_of_trace(in_trace, in_trace.units[BARRAGE_VP_UNIT], bundle),
		"08 轰炸 VP · 基准局面该单位在补给内")
	var supplied: Dictionary = Barrage.apply(in_trace, "axis", _barrage_allocation(), bundle)
	expect.call(supplied.ok, "08 轰炸 VP · 在补给内轰炸损失落地")
	if supplied.ok:
		expect.call(int(supplied.value.arrival.get("sovietVp", 0)) == 0,
			"08 轰炸 VP · 在补给内损失不记苏军 VP")
	var cut := _barrage_pending((scenarios[0].get("base", {}) as Dictionary).duplicate(true), hex)
	for id: String in cut.units.keys():
		if str(cut.units[id].get("side", "")) == "axis" and id.find(":hq:") != -1:
			cut.units.erase(id)
	expect.call(CombatLosses.axis_out_of_trace(cut, cut.units.get(BARRAGE_VP_UNIT, {}), bundle),
		"08 轰炸 VP · 撤掉轴心司令部后该单位断补")
	var starved: Dictionary = Barrage.apply(cut, "axis", _barrage_allocation(), bundle)
	expect.call(starved.ok, "08 轰炸 VP · 断补轰炸损失落地")
	if starved.ok:
		expect.call(int(starved.value.arrival.get("sovietVp", 0)) == 1,
			"08 轰炸 VP · 断补轰炸打光一步记 1 VP")
		expect.call(not starved.value.units.has(BARRAGE_VP_UNIT),
			"08 轰炸 VP · 一步单位被轰炸打光离场")
		expect.call(starved.value.get("barrage", {}) == null, "08 轰炸 VP · 结算后清空待决轰炸")


static func _barrage_pending(state: Dictionary, hex: String) -> Dictionary:
	state["barrage"] = {"target": hex, "defender": "axis", "batteries": [], "strength": 10.0,
		"initialColumn": 0, "cost": 0, "hedgehog": 0, "roll": {"loss": 1}, "lossesDue": 1}
	return state


static func _barrage_allocation() -> Dictionary:
	return {"type": "assign-barrage-loss", "allocation": [{"unitId": BARRAGE_VP_UNIT, "steps": 1}]}


static func _document(rel: String) -> Dictionary:
	var read: Dictionary = JsonFile.read("res://" + rel)
	if not read.get("ok", false):
		return {}
	return read.value.document


static func _test_overlay(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S08)])
	expect.call(compiled.ok, "08 剧本覆盖层可编译")
	if not compiled.ok:
		return
	var turn := CompiledRuleset.constant(compiled.value, "ttw.s08.barrageMarkerLastTurn")
	expect.call(turn.ok and int(turn.value.value) == 1, "08 覆盖层登记弹幕标记仅第 1 回合")
	var rolls := CompiledRuleset.constant(compiled.value, "ttw.s08.randomEventRolls")
	expect.call(rolls.ok and rolls.value.value == [41, 42], "08 覆盖层登记普通事件 41–42")
	var reroll := CompiledRuleset.constant(compiled.value, "ttw.s08.sovietRerollCounter")
	expect.call(reroll.ok and reroll.value.value == true, "08 覆盖层登记苏军开局重掷计数器")
	var denied: Dictionary = CompiledRuleset.veto(compiled.value, "barrageMarker", {"turn": 2})
	expect.call(denied.ok and denied.value != null
		and str(denied.value.get("code", "")) == "s08:barrage-turn"
		and str(denied.value.get("layer", "")) == "scenario"
		and str(denied.value.get("rule", "")) == "TTW S08 p.53",
		"08 弹幕时点否决带剧本层来源")


static func _code(refusal: Variant) -> String:
	if refusal is Dictionary:
		return str(refusal.get("code", ""))
	return ""
