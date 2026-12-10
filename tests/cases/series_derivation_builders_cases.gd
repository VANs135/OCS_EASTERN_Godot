extends RefCounted

## 条款：无（损耗/天气/奇袭三支结算摊开的用例；等价性核对 §12.8b、§17.0、§9.8）

const Derivation := preload("res://scripts/rules/series/derivation.gd")
const Attrition := preload("res://scripts/rules/series/attrition.gd")
const Weather := preload("res://scripts/rules/series/weather.gd")
const Outcome := preload("res://scripts/rules/series/combat_outcome.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_attrition(expect)
	_test_attrition_equivalence(expect)
	_test_weather(expect)
	_test_surprise(expect)
	_test_surprise_equivalence(expect)


static func _test_attrition(expect: Callable) -> void:
	var steps: Array = Derivation.attrition({"steps": 6, "rating": 2, "dice": [3, 5],
		"loss": Attrition.loss(6, 2, [3, 5])})
	expect.call(Derivation.validate(steps).ok, "损耗摊开通过校验")
	var subtotal_step: Dictionary = steps.filter(func(s): return str(s.label) == "修正后骰值")[0]
	expect.call(int(subtotal_step.value) == 8 + 3, "5 步以上加 3")
	var short_steps: Array = Derivation.attrition({"steps": 2, "rating": 2, "dice": [3, 5], "loss": 1})
	var short_total: Dictionary = short_steps.filter(func(s): return str(s.label) == "修正后骰值")[0]
	expect.call(int(short_total.value) == 8, "未达 5 步不加")
	var bonus_step: Dictionary = steps.filter(func(s): return str(s.label) == "堆叠步数修正")[0]
	expect.call(int(bonus_step.value) == 3, "修正项显式列出 +3")
	expect.call(not str(bonus_step.source).contains("12.8b"),
		"+3 的来源不写成 12.8b 正文")
	var result_step: Dictionary = steps.filter(func(s): return str(s.label) == "损失点数")[0]
	expect.call(int(result_step.text) == Attrition.loss(6, 2, [3, 5]), "结果码沿用损耗表的损失点数")
	expect.call(str(result_step.rule) == "§12.8b", "损失点数归 12.8b")


static func _test_attrition_equivalence(expect: Callable) -> void:
	var mismatches: Array = []
	for rating in 6:
		for steps in [1, 2, 3, 4, 5, 6, 8]:
			for dice in [[1, 1], [3, 4], [5, 6], [6, 6]]:
				var want := Attrition.loss(steps, rating, dice)
				var steps_out: Array = Derivation.attrition({"steps": steps, "rating": rating,
					"dice": dice, "loss": want})
				var got: int = int(steps_out.filter(func(s): return str(s.label) == "损失点数")[0].text)
				if got != want:
					mismatches.append("%d/%d/%s" % [steps, rating, str(dice)])
	expect.call(mismatches.is_empty(), "168 组损耗摊开与 attrition.loss 一致：%s" % str(mismatches))


static func _test_weather(expect: Callable) -> void:
	var rolled: Array = Derivation.weather({"date": {"month": 1, "day": 12}, "groundDie": 4,
		"flightDice": [4, 5], "ground": "freeze", "air": "limited"})
	expect.call(Derivation.validate(rolled).ok, "掷骰天气摊开通过校验")
	expect.call(rolled.any(func(s): return str(s.label) == "地面天气 1d6" and s.rolls == [4]),
		"地面天气是一枚骰")
	expect.call(rolled.any(func(s): return str(s.label) == "飞行天气 2d6"),
		"飞行天气是两枚骰")
	var ground_out: Dictionary = rolled.filter(func(s): return str(s.label) == "地面天气")[0]
	expect.call(str(ground_out.text) == "封冻", "地面天气转中文")
	var air_out: Dictionary = rolled.filter(func(s): return str(s.label) == "飞行天气")[0]
	expect.call(str(air_out.text) == "受限飞行", "飞行天气转中文")
	var prescribed: Array = Derivation.weather({"date": {"month": 3, "day": 2},
		"prescribed": {"ground": "mud", "air": "normal"}, "ground": "mud", "air": "normal"})
	expect.call(Derivation.validate(prescribed).ok, "剧本指定天气通过校验")
	expect.call(not prescribed.any(func(s): return str(s.label).contains("1d6")),
		"剧本指定时不掷骰")
	expect.call(prescribed.size() == 4, "指定分支四条：地空各一事实、各一结果")


static func _test_surprise(expect: Callable) -> void:
	var steps: Array = Derivation.surprise({"surpriseDice": [4, 5], "ratingDifference": 2,
		"hedgehog": 3, "shift": 2, "band": "high"})
	expect.call(Derivation.validate(steps).ok, "奇袭摊开通过校验")
	var total_step: Dictionary = steps.filter(func(s): return str(s.label) == "奇袭掷骰修正后")[0]
	expect.call(int(total_step.value) == 9 + 2 - 1, "奇袭只减 1，不按环形工事等级")
	var hedgehog_step: Dictionary = steps.filter(func(s): return str(s.label) == "环形工事（奇袭）")[0]
	expect.call(int(hedgehog_step.value) == -1 and str(hedgehog_step.rule) == "§9.8",
		"3 级环形工事在奇袭上仍是 −1，归 9.8")
	var no_hedgehog: Array = Derivation.surprise({"surpriseDice": [4, 5], "ratingDifference": 0,
		"shift": 0, "band": "none"})
	expect.call(not no_hedgehog.any(func(s): return str(s.label).begins_with("环形工事")),
		"无环形工事不列环形工事项")
	expect.call(not no_hedgehog.any(func(s): return str(s.label) == "横移 1d6"),
		"未横移不列横移骰")
	expect.call(no_hedgehog.any(func(s): return str(s.label) == "奇袭阈值" and str(s.rule) == "§9.8"),
		"阈值归 9.8")
	var overrun_steps: Array = Derivation.surprise({"surpriseDice": [3, 3], "ratingDifference": 0,
		"overrun": true, "band": "low"})
	expect.call(overrun_steps.any(func(s): return str(s.label) == "奇袭阈值" and str(s.key) == "overrun"),
		"突袭取 9/6 阈值")


static func _test_surprise_equivalence(expect: Callable) -> void:
	var mismatches: Array = []
	for overrun in [false, true]:
		for hedgehog in [0, 1, 2, 3]:
			for dice in [[2, 3], [3, 4], [4, 4], [5, 5], [6, 6]]:
				for rating in [-3, 0, 4]:
					var total: int = int(dice[0]) + int(dice[1]) + rating - (1 if hedgehog > 0 else 0)
					var want := Outcome.surprise_band(total, overrun)
					var steps: Array = Derivation.surprise({"surpriseDice": dice,
						"ratingDifference": rating, "hedgehog": hedgehog,
						"overrun": overrun, "band": want})
					var got_band: String = ""
					var result_step: Dictionary = steps.filter(func(s): return str(s.label) == "奇袭判定")[0]
					match str(result_step.text):
						"加移（奇袭方获益）":
							got_band = "high"
						"减移（奇袭方受损）":
							got_band = "low"
						"无横移":
							got_band = "none"
					var subtotal_step: Dictionary = steps.filter(func(s): return str(s.label) == "奇袭掷骰修正后")[0]
					if got_band != want or int(subtotal_step.value) != total:
						mismatches.append("%s/%d/%s/%d" % [str(overrun), hedgehog, str(dice), rating])
	expect.call(mismatches.is_empty(), "120 组奇袭摊开与 surprise_band 一致：%s" % str(mismatches))
