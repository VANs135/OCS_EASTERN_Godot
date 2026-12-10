extends RefCounted

## 条款：无（结算摊开用例；等价性核对 §9.7–§9.10 的掷骰、修正与取表）

const Derivation := preload("res://scripts/rules/series/derivation.gd")
const Outcome := preload("res://scripts/rules/series/combat_outcome.gd")
const Rolls := preload("res://scripts/rules/series/combat_rolls.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_shape(expect)
	_test_format(expect)
	_test_combat(expect)
	_test_equivalence(expect)


static func _test_shape(expect: Callable) -> void:
	var steps: Array = [
		Derivation.fact("攻方强度", "§9.5", "6"),
		Derivation.dice("奇袭 2d6", "§9.7", [3, 4], "攻方奇袭"),
		Derivation.modifier("行动值差", "§9.6", 2, "攻方 AR − 守方 AR"),
		Derivation.subtotal("奇袭修正后", "§9.7", 9, "7 +2"),
		Derivation.lookup("初始列", "§9.7", "crt", "odds", "2"),
		Derivation.result("结果码", "§9.10", "AL1o1"),
	]
	expect.call(Derivation.validate(steps).ok, "完整步骤通过校验")
	expect.call(Derivation.modifier_total(steps) == 2, "修正项求和")
	expect.call(Derivation.steps_for_rule(steps, "§9.7").size() == 3, "按规则号反查到三条")
	expect.call(not Derivation.validate("x").ok, "步骤必须是数组")
	expect.call(not Derivation.validate([{"kind": "bogus", "label": "x", "rule": "§9.9"}]).ok, "未知类别被拒")
	expect.call(not Derivation.validate([{"kind": "fact", "label": "x"}]).ok, "缺 rule 被拒")
	var bad_prefix: Dictionary = Derivation.validate([{"kind": "fact", "label": "x", "rule": "9.5"}])
	expect.call(not bad_prefix.ok and str(bad_prefix.violations[0].rule) == "shape", "规则号必须带 §")
	var no_source := Derivation.validate([Derivation.modifier("行动值差", "§9.6", 2, "")])
	expect.call(not no_source.ok and str(no_source.violations[0].rule) == "modifier", "修正项必须有来源")
	var no_value := Derivation.validate([{"kind": "modifier", "label": "x", "rule": "§9.6", "source": "y"}])
	expect.call(not no_value.ok, "修正项必须有数值")


static func _test_format(expect: Callable) -> void:
	var steps: Array = [
		Derivation.dice("奇袭 2d6", "§9.7", [3, 4], "攻方"),
		Derivation.modifier("行动值差", "§9.6", 2, "AR 差"),
		Derivation.subtotal("奇袭修正后", "§9.7", 9, "7 +2"),
		Derivation.result("结果码", "§9.10", "AL1o1"),
	]
	var text: String = Derivation.format(steps)
	expect.call(text.contains("§9.7") and text.contains("§9.6") and text.contains("§9.10"),
		"摊开文字里带全部规则号")
	expect.call(text.contains("+2"), "修正带符号")
	expect.call(Derivation.format_step(Derivation.modifier("x", "§9.6", -1, "s")).contains("-1"),
		"负修正也写得出来")


static func _test_combat(expect: Callable) -> void:
	var input := {"attack": 6.0, "defend": 3.0, "initialColumn": 2, "column": 2,
		"surpriseDice": [3, 4], "shift": 0, "combatDice": [5, 6], "ratingDifference": 2,
		"hedgehog": 0, "row": 9, "code": "AL1o1"}
	var steps: Array = Derivation.combat(input)
	expect.call(Derivation.validate(steps).ok, "战斗摊开通过校验")
	var rules: Array = []
	for step: Dictionary in steps:
		rules.append(str(step.get("rule", "")))
	for wanted: String in ["§9.5", "§9.6", "§9.7", "§9.8", "§9.9", "§9.10"]:
		expect.call(rules.has(wanted), "战斗摊开覆盖 %s" % wanted)
	var row_step: Dictionary = steps.filter(func(s): return str(s.label) == "掷骰行值")[0]
	expect.call(int(row_step.value) == 11 + 2, "行值＝2d6 合计＋行动值差")
	var surprise_step: Dictionary = steps.filter(func(s): return str(s.label) == "奇袭掷骰修正后")[0]
	expect.call(int(surprise_step.value) == 7 + 2, "奇袭值＝2d6 合计＋行动值差")
	var plain_rules: Array = steps.map(func(s): return str(s.rule))
	expect.call(not steps.any(func(s): return str(s.label).begins_with("环形工事")), "没有环形工事就没有环形工事修正项")
	var with_hedgehog: Array = Derivation.combat({"attack": 6.0, "defend": 3.0, "initialColumn": 2,
		"column": 1, "surpriseDice": [3, 4], "shift": -1, "combatDice": [5, 6],
		"ratingDifference": 0, "hedgehog": 2, "row": 9, "code": "AL1o1"})
	# 规则书 9.8/9.9：奇袭掷骰只减 1（与等级无关），战斗掷骰减完整等级。
	expect.call(with_hedgehog.any(func(s): return str(s.label) == "环形工事（奇袭）" and int(s.value) == -1),
		"奇袭只减 1，压成 2 级环形工事")
	expect.call(with_hedgehog.any(func(s): return str(s.label) == "环形工事（战斗）" and int(s.value) == -2),
		"战斗减完整等级")
	var surprise_h: Dictionary = with_hedgehog.filter(func(s): return str(s.label) == "奇袭掷骰修正后")[0]
	expect.call(int(surprise_h.value) == 7 - 1, "奇袭值只扣 1")
	var row_h: Dictionary = with_hedgehog.filter(func(s): return str(s.label) == "掷骰行值")[0]
	expect.call(int(row_h.value) == 11 - 2, "行值扣环形工事等级")
	expect.call(not plain_rules.is_empty(), "规则号取自步骤")


static func _test_equivalence(expect: Callable) -> void:
	var table := {"terrainColumns": {"open": ["1:2", "1:1", "2:1"]},
		"diceRows": ["2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12"],
		"matrix": [["AL2", "AL1", "AL1"], ["AL1", "AL1", "AL1o1"], ["AL1", "AL1o1", "AL1o1"],
			["AL1", "AL1o1", "A1"], ["A1", "A1", "A1"], ["A1", "A1", "DL1"], ["A1", "DL1", "DL1"],
			["DL1", "DL1", "DL1"], ["DL1", "DL1", "DL1o1"], ["DL1o1", "DL1o1", "AL1"],
			["DL1o1", "AL1", "AL1o1"]]}
	var rolls := Rolls.new({}, {"surprise": [3, 4], "combat": [5, 6]})
	var rolled: Dictionary = Outcome.roll_combat(table, "open", 6.0, 3.0, 0, 0, rolls, false)
	expect.call(rolled.ok, "对照用的这一掷能算出结果")
	var value: Dictionary = rolled.value
	var steps: Array = Derivation.combat({"attack": 6.0, "defend": 3.0,
		"initialColumn": value.initialColumn, "column": value.column,
		"surpriseDice": value.surpriseDice, "shift": value.shift,
		"combatDice": value.combatDice, "ratingDifference": 0, "hedgehog": 0,
		"row": value.row, "code": value.code})
	var row_step: Dictionary = steps.filter(func(s): return str(s.label) == "掷骰行值")[0]
	expect.call(int(row_step.value) == int(value.combatDice[0]) + int(value.combatDice[1]),
		"摊开的行值与结算函数一致")
	var col_step: Dictionary = steps.filter(func(s): return str(s.label) == "战斗列")[0]
	expect.call(int(col_step.value) == int(value.column), "摊开的列与结算函数一致")
	var code_step: Dictionary = steps.filter(func(s): return str(s.label) == "结果码")[0]
	expect.call(str(code_step.text) == str(value.code), "摊开的结果码与结算函数一致")
	expect.call(Derivation.format(steps).contains(str(value.code)), "文字里能读到结果码")
