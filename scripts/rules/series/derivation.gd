extends RefCounted

## 条款：无（结算摊开服务 §9.6–§9.9、§9.10、§16.0d 等"结果要能复核"的条款）
## 一次结算摊开成"骰点 → 修正（值＋来源＋规则号）→ 合计 → 查表 → 结果"，
## 供回执、日志与界面逐项复核；本模块不重算规则，只把调用方已算出的数摆成有出处的步骤。
## 每步的 `rule` 必须带 `§` 前缀，可直接回查规则书。

## 步骤类别；与斯摩棱斯克 `src/engine/derivation.ts` 的 DerivationStepKind 对齐。
const KINDS := ["dice", "modifier", "subtotal", "fact", "lookup", "result"]


static func dice(label: String, rule: String, rolls: Array, source: String) -> Dictionary:
	return {"kind": "dice", "label": label, "rule": rule, "rolls": rolls.duplicate(), "source": source}


## 作用于骰值的一项加减：值、来源、规则号三样缺一不可。
static func modifier(label: String, rule: String, value: int, source: String) -> Dictionary:
	return {"kind": "modifier", "label": label, "rule": rule, "value": value, "source": source}


static func subtotal(label: String, rule: String, value: int, formula: String) -> Dictionary:
	return {"kind": "subtotal", "label": label, "rule": rule, "value": value, "formula": formula}


static func fact(label: String, rule: String, value: String) -> Dictionary:
	return {"kind": "fact", "label": label, "rule": rule, "text": value}


static func lookup(label: String, rule: String, table: String, key: String, value: String) -> Dictionary:
	return {"kind": "lookup", "label": label, "rule": rule, "table": table, "key": key, "text": value}


static func result(label: String, rule: String, value: String) -> Dictionary:
	return {"kind": "result", "label": label, "rule": rule, "text": value}


## 全部修正项之和：与结算函数实际用的那个数逐项对得上才可信。
static func modifier_total(steps: Array) -> int:
	var total := 0
	for step: Variant in steps:
		if step is Dictionary and str(step.get("kind", "")) == "modifier":
			total += int(step.get("value", 0))
	return total


## 按规则号反查步骤（复核界面的"依据这一条"入口）。
static func steps_for_rule(steps: Array, rule: String) -> Array:
	var out: Array = []
	for step: Variant in steps:
		if step is Dictionary and str(step.get("rule", "")) == rule:
			out.append(step)
	return out


## 单行文字：`骰点 奇袭(2d6)=7 → 修正 行动值差 +2 → 合计 9 → …`
static func format_step(step: Dictionary) -> String:
	var kind := str(step.get("kind", ""))
	var label := str(step.get("label", ""))
	var rule := str(step.get("rule", ""))
	match kind:
		"dice":
			return "%s %s=%s（%s）" % ["骰点", label, str(dice_total(step.get("rolls", []))), rule]
		"modifier":
			var sign := "+" if int(step.get("value", 0)) >= 0 else ""
			return "%s %s %s%d（%s，%s）" % ["修正", label, sign, int(step.get("value", 0)),
				str(step.get("source", "")), rule]
		"subtotal":
			return "%s %s=%d（%s，%s）" % ["合计", label, int(step.get("value", 0)),
				str(step.get("formula", "")), rule]
		"lookup":
			return "%s %s=%s（%s，%s）" % ["查表", label, str(step.get("text", "")),
				str(step.get("table", "")), rule]
		"fact":
			return "%s %s=%s（%s）" % ["事实", label, str(step.get("text", "")), rule]
		"result":
			return "%s %s=%s（%s）" % ["结果", label, str(step.get("text", "")), rule]
	return "%s %s（%s）" % [kind, label, rule]


static func format(steps: Array) -> String:
	var parts: Array = []
	for step: Variant in steps:
		if step is Dictionary:
			parts.append(format_step(step))
	return " → ".join(parts)


## 校验：只查形状（类别有效、label/rule 齐全、修正项带值与来源、骰点带骰面）。
## 返回 {ok, violations:[{index, path, rule, detail}]}；rule 取值见 KINDS 或 "shape"。
static func validate(steps: Variant) -> Dictionary:
	var violations: Array = []
	if not steps is Array:
		return {"ok": false, "violations": [{"index": -1, "path": "steps", "rule": "shape",
			"detail": "结算步骤必须是数组"}]}
	for index: int in steps.size():
		var step: Variant = steps[index]
		var at := "steps[%d]" % index
		if not step is Dictionary:
			violations.append({"index": index, "path": at, "rule": "shape", "detail": "步骤必须是字典"})
			continue
		var kind := str(step.get("kind", ""))
		if not KINDS.has(kind):
			violations.append({"index": index, "path": at + ".kind", "rule": "shape",
				"detail": "未知步骤类别 %s" % kind})
			continue
		for key: String in ["label", "rule"]:
			if str(step.get(key, "")).is_empty():
				violations.append({"index": index, "path": at + "." + key, "rule": "shape",
					"detail": "步骤缺少 %s" % key})
		if not str(step.get("rule", "")).begins_with("§"):
			violations.append({"index": index, "path": at + ".rule", "rule": "shape",
				"detail": "规则号必须带 § 前缀"})
		if kind == "modifier":
			if not step.has("value") or not (step["value"] is int or step["value"] is float):
				violations.append({"index": index, "path": at + ".value", "rule": "modifier",
					"detail": "修正项缺少数值"})
			if str(step.get("source", "")).is_empty():
				violations.append({"index": index, "path": at + ".source", "rule": "modifier",
					"detail": "修正项缺少来源"})
		if kind == "dice" and not step.get("rolls", []) is Array:
			violations.append({"index": index, "path": at + ".rolls", "rule": "dice",
				"detail": "骰点步骤的 rolls 必须是数组"})
	return {"ok": violations.is_empty(), "violations": violations}


## §9.6–§9.10、§16.0d — 正规战斗的结算摊开。
## input 里的数由 roll_combat 已经算出（原样传入，不在这里重算）：
##   attack/defend（战斗强度）、initialColumn/column/row、surpriseDice/shift/combatDice、
##   ratingDifference（攻守行动值差）、hedgehog（环形工事等级）、code（结果码）、
##   overrun、terrain、columnLabels（CRT 列标数组，可选）。
## 合计与查表步骤的数值是"把已算出的数摆出来"，等价性由用例拿 roll_combat 的返回核对。
static func combat(input: Dictionary) -> Array:
	var attack := float(input.get("attack", 0.0))
	var defend := float(input.get("defend", 0.0))
	var rating := int(input.get("ratingDifference", 0))
	var hedgehog := int(input.get("hedgehog", 0))
	var overrun: bool = input.get("overrun", false) == true
	var surprise: Array = input.get("surpriseDice", [])
	var combat_dice: Array = input.get("combatDice", [])
	var steps: Array = [
		fact("攻方战斗强度", "§9.5", _num(attack)),
		fact("守方战斗强度", "§9.5", _num(defend)),
		fact("原始比值（不先取整）", "§9.7", "%s:%s" % [_num(attack), _num(defend)]),
		lookup("初始列", "§9.7", "crt", "odds", str(int(input.get("initialColumn", 0)))),
		dice("奇袭 2d6", "§9.7", surprise, "攻方奇袭掷骰"),
		modifier("行动值差", "§9.6", rating, "攻方 AR − 守方 AR"),
	]
	if hedgehog > 0:
		steps.append(modifier("环形工事", "§16.0d", -hedgehog, "守方环形工事等级 %d" % hedgehog))
	var surprise_value: int = dice_total(surprise) + rating - (1 if hedgehog > 0 else 0)
	steps.append(subtotal("奇袭掷骰修正后", "§9.7", surprise_value,
		"2d6 %d %+d%s" % [dice_total(surprise), rating, (" −%d" % hedgehog) if hedgehog > 0 else ""]))
	steps.append(lookup("奇袭阈值", "§9.8", "surprise", "overrun" if overrun else "action",
		("≤6 减移 / ≥9 加移" if overrun else "≤5 减移 / ≥10 加移")))
	var shift := int(input.get("shift", 0))
	if shift != 0:
		steps.append(dice("移位 1d6", "§9.8", [absi(shift)],
			("加移" if shift > 0 else "减移") + "（按奇袭阈值判定）"))
	steps.append(subtotal("战斗列", "§9.8", int(input.get("column", 0)),
		"初始列 %d %+d" % [int(input.get("initialColumn", 0)), shift]))
	steps.append(dice("战斗 2d6", "§9.9", combat_dice, "攻方战斗掷骰"))
	steps.append(subtotal("掷骰行值", "§9.9", dice_total(combat_dice) + rating - hedgehog,
		"2d6 %d %+d%s" % [dice_total(combat_dice), rating, (" −%d" % hedgehog) if hedgehog > 0 else ""]))
	steps.append(lookup("行", "§9.9", "crt", "diceRows", str(int(input.get("row", 0)))))
	steps.append(result("结果码", "§9.10", str(input.get("code", ""))))
	return steps


## 骰面合计：数组里只取数值项，非数值一律忽略。供摊开与外部复核共用。
static func dice_total(rolls: Variant) -> int:
	var total := 0
	if rolls is Array:
		for die: Variant in rolls:
			if die is int or die is float:
				total += int(die)
	return total


## 强度按整数输出、带小数时保留一位（比原值四舍五入更贴近印刷表）。
static func _num(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value
