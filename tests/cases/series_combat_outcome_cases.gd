extends RefCounted

## 条款：§9.10、§9.10a、§9.10d、§9.13b（结果义务与进击资格）
##
## 01 原来在 `campaign_combat` 里自带一份"o 一律按额外步损"的算法，与通规 `combat_outcome`
## 重复；B3 改为一律委托通规后，这里钉住通规自己的口径：o 可拆成"步损 + 撤退格"、
## 兵尽时不再折算撤退、守方可忽略选项、进击必须把选项全吃成步损。

const SeriesOutcome := preload("res://scripts/rules/series/combat_outcome.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_obligation_cases(expect)
	_exploit_cases(expect)


static func _obligation_cases(expect: Callable) -> void:
	# 9.10a：o2 可以整笔折成撤退两格（一步不损）。
	var all_retreat: Dictionary = SeriesOutcome.obligations(
		{"loss": 1, "option": 2}, 3, {"optionLosses": 0})
	expect.call(all_retreat.ok, "o2 可整笔折成撤退")
	expect.call(int(all_retreat.value.totalLosses) == 1, "强制损失仍要付")
	expect.call(int(all_retreat.value.unmetOptions) == 2, "未吃满的两点记为待结算选项")
	expect.call(int(all_retreat.value.retreatDistance) == 2, "未吃满选项折算两格撤退")

	# 9.10a：o2 = 损失一点 + 撤退一格。
	var mixed: Dictionary = SeriesOutcome.obligations(
		{"loss": 1, "option": 2}, 4, {"optionLosses": 1})
	expect.call(mixed.ok and int(mixed.value.totalLosses) == 2, "o2 吃成步损后总损失 2")
	expect.call(int(mixed.value.retreatDistance) == 1, "剩下一点折成一格撤退")

	# 兵已损尽：没有单位可撤，撤退距离归零（9.11b 的截断口径）。
	var wiped: Dictionary = SeriesOutcome.obligations(
		{"loss": 1, "option": 2}, 1, {"optionLosses": 0})
	expect.call(int(wiped.value.totalLosses) == 1, "只剩一步时强制损失吃光")
	expect.call(int(wiped.value.retreatDistance) == 0, "没有剩余步数就不折算撤退")

	# 强损超过兵力：按剩余截断，不报错。
	var over: Dictionary = SeriesOutcome.obligations({"loss": 5, "option": 0}, 2, {})
	expect.call(over.ok and int(over.value.mandatoryLosses) == 2, "强制损失截断到剩余步数")

	# 守方忽略选项（9.10c）：可用选项直接记 0，未吃满也归 0。
	var ignored: Dictionary = SeriesOutcome.obligations(
		{"loss": 1, "option": 2}, 4, {"ignoreOption": true, "optionLosses": 0})
	expect.call(ignored.ok and int(ignored.value.availableOptions) == 0, "忽略选项后没有待结算项")
	expect.call(int(ignored.value.unmetOptions) == 0 and int(ignored.value.retreatDistance) == 0,
		"忽略选项不产生撤退")

	# 选项损失越界：不得多于 min(选项数, 剩余−强制)。
	var too_many: Dictionary = SeriesOutcome.obligations(
		{"loss": 1, "option": 2}, 3, {"optionLosses": 3})
	expect.call(not too_many.ok and str(too_many.get("errorCode", "")) == "combat_option_losses",
		"选项损失超过可用步数即拒绝")
	var negative: Dictionary = SeriesOutcome.obligations({"option": 1}, 2, {"optionLosses": -1})
	expect.call(not negative.ok, "选项损失为负即拒绝")


static func _exploit_cases(expect: Callable) -> void:
	var attackers := [
		{"id": "a", "rating": 4, "disorganized": false},
		{"id": "b", "rating": 3, "disorganized": false},
		{"id": "c", "rating": 4, "disorganized": true},
	]
	var base := {"threshold": 4, "combatPhase": true, "origins": ["h1"],
		"attackers": attackers, "unmetOptions": 0}
	var granted: Array = SeriesOutcome.exploit_eligibility(base)
	expect.call(granted == ["a"], "AR ≥ 阈值且非 DG 才拿进击")

	# 9.10d：选项没全吃成步损就不给进击。
	var unmet: Dictionary = base.duplicate(true)
	unmet.unmetOptions = 1
	expect.call(SeriesOutcome.exploit_eligibility(unmet).is_empty(), "选项没吃满不给进击")
	# 8.1e：突袭不给进击。
	var overrun: Dictionary = base.duplicate(true)
	overrun.overrun = true
	expect.call(SeriesOutcome.exploit_eligibility(overrun).is_empty(), "突袭不给进击")
	# 只有战斗阶段给进击。
	var other_phase: Dictionary = base.duplicate(true)
	other_phase.combatPhase = false
	expect.call(SeriesOutcome.exploit_eligibility(other_phase).is_empty(), "非战斗阶段不给进击")
	# 9.13b：集结原点至多两个且必须相邻。
	var three: Dictionary = base.duplicate(true)
	three.origins = ["h1", "h2", "h3"]
	expect.call(SeriesOutcome.exploit_eligibility(three).is_empty(), "三个原点不给进击")
	var far := base.duplicate(true)
	far.origins = ["h1", "h9"]
	var adjacent := func(a: String, b: String) -> bool: return a == "h1" and b == "h2"
	expect.call(SeriesOutcome.exploit_eligibility(far, adjacent).is_empty(), "两个原点不相邻不给进击")
	var close := base.duplicate(true)
	close.origins = ["h1", "h2"]
	expect.call(SeriesOutcome.exploit_eligibility(close, adjacent) == ["a"], "相邻两原点可给进击")
	var no_threshold := base.duplicate(true)
	no_threshold.threshold = null
	expect.call(SeriesOutcome.exploit_eligibility(no_threshold).is_empty(), "CRT 没给 e# 就不给进击")
