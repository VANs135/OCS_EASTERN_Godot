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
		dice("奇袭 2d6", "§9.8", surprise, "攻方奇袭掷骰"),
		modifier("行动值差", "§9.6", rating, "攻方 AR − 守方 AR（9.6 判定的 DRM）"),
	]
	if hedgehog > 0:
		steps.append(modifier("环形工事（奇袭）", "§9.8", -1, "守方在环形工事内，任意等级均 −1"))
	var surprise_value: int = dice_total(surprise) + rating - (1 if hedgehog > 0 else 0)
	steps.append(subtotal("奇袭掷骰修正后", "§9.8", surprise_value,
		"2d6 %d %+d%s" % [dice_total(surprise), rating, " −1" if hedgehog > 0 else ""]))
	steps.append(lookup("奇袭阈值", "§9.8", "surprise", "overrun" if overrun else "action",
		("≤6 减移 / ≥9 加移" if overrun else "≤5 减移 / ≥10 加移")))
	var shift := int(input.get("shift", 0))
	if shift != 0:
		steps.append(dice("移位 1d6", "§9.8", [absi(shift)],
			("加移" if shift > 0 else "减移") + "（按奇袭阈值判定）"))
	steps.append(subtotal("战斗列", "§9.8", int(input.get("column", 0)),
		"初始列 %d %+d" % [int(input.get("initialColumn", 0)), shift]))
	if hedgehog > 0:
		steps.append(modifier("环形工事（战斗）", "§9.9", -hedgehog,
			"守方环形工事完整等级 %d（奇袭只减 1，战斗减满级）" % hedgehog))
	steps.append(dice("战斗 2d6", "§9.9", combat_dice, "攻方战斗掷骰"))
	steps.append(subtotal("掷骰行值", "§9.9", dice_total(combat_dice) + rating - hedgehog,
		"2d6 %d %+d%s" % [dice_total(combat_dice), rating, (" −%d" % hedgehog) if hedgehog > 0 else ""]))
	steps.append(lookup("行", "§9.9", "crt", "diceRows", str(int(input.get("row", 0)))))
	steps.append(result("结果码", "§9.10", str(input.get("code", ""))))
	return steps


## §12.8a–§12.8d — 断补损耗的结算摊开。
## input：steps（该格断补军力步数）、rating（格内最高行动值 0–5）、dice（2d6）、
##   loss（`attrition.loss` 已算出的损失点数）。
## 修正只有一条：堆叠步数 ≥5 时 +3，出自损耗表步数列而非 12.8b 正文；取列按格内最高 AR（12.8c：DG 不修正 AR）。
static func attrition(input: Dictionary) -> Array:
	var steps_count := int(input.get("steps", 0))
	var rating := int(input.get("rating", 0))
	var dice_values: Array = input.get("dice", [])
	var bonus := 3 if steps_count >= 5 else 0
	var total := dice_total(dice_values) + bonus
	var source := "损耗表步数列：堆叠 %d 步，达 +3 档" % steps_count if bonus > 0 else "损耗表步数列：堆叠 %d 步，未达 +3 档" % steps_count
	var loss_value := int(input.get("loss", 0))
	return [
		dice("损耗掷骰 2d6", "§12.8b", dice_values, "每格断补单位各掷两枚骰"),
		modifier("堆叠步数修正", "§12.8b", bonus, source),
		subtotal("修正后骰值", "§12.8b", total, "2d6 %d %+d" % [dice_total(dice_values), bonus]),
		fact("取列（格内最高行动值）", "§12.8b", str(rating)),
		lookup("查损耗表", "§12.8b", "attrition", "rating", str(rating)),
		result("损失点数", "§12.8b", str(loss_value)),
	]


## §17.0 — 天气判定的结算摊开。
## input：date（含 month/day）、prescribed（剧本指定值，非空表示本回合不掷骰）、
##   groundDie/flightDice（实掷骰面）、ground（地面天气）、air（飞行天气）。
## 表在 `weather.gd` 与作品层，这里只把"这一回合是哪一支、掷了什么、得出什么"摆清楚。
static func weather(input: Dictionary) -> Array:
	var date: Dictionary = input.get("date", {})
	var prescribed: Dictionary = input.get("prescribed", {})
	var steps: Array = []
	if not prescribed.is_empty():
		steps.append(fact("剧本指定地面天气", "§17.0", str(prescribed.get("ground", "dry"))))
		steps.append(fact("剧本指定飞行天气", "§17.0", str(prescribed.get("air", "normal"))))
	else:
		steps.append(fact("取地面天气行", "§17.0", "%s 月 %s 日" % [str(date.get("month", "")),
			str(date.get("day", ""))]))
		steps.append(dice("地面天气 1d6", "§17.0", [int(input.get("groundDie", 0))],
			"按日期行查地面天气表"))
		steps.append(dice("飞行天气 2d6", "§17.0", input.get("flightDice", []), "每回合两枚骰查飞行表"))
		steps.append(lookup("查地面天气表", "§17.0", "weather", "ground",
			str(input.get("ground", "dry"))))
		steps.append(lookup("查飞行天气表", "§17.0", "weather", "flight",
			str(input.get("air", "normal"))))
	steps.append(result("地面天气", "§17.0", _weather_label(str(input.get("ground", "dry")))))
	steps.append(result("飞行天气", "§17.0", _air_label(str(input.get("air", "normal")))))
	return steps


## §9.8 — 奇袭判定的结算摊开（§9.7 只到攻防比，横移在 9.8 内）。
## input：surpriseDice（2d6）、ratingDifference（攻方 AR − 守方 AR）、hedgehog（守方环形工事等级，>0 时 −1）、
##   overrun（突袭阈值 9/6）、shift（横移列数，0 表示未横移）、band（`combat_outcome.surprise_band` 的结论）。
static func surprise(input: Dictionary) -> Array:
	var dice_values: Array = input.get("surpriseDice", [])
	var rating := int(input.get("ratingDifference", 0))
	var hedgehog := int(input.get("hedgehog", 0))
	var overrun: bool = input.get("overrun", false) == true
	var band := str(input.get("band", "none"))
	var total := dice_total(dice_values) + rating - (1 if hedgehog > 0 else 0)
	var steps: Array = [
		dice("奇袭 2d6", "§9.8", dice_values, "攻方奇袭掷骰"),
		modifier("行动值差", "§9.6", rating, "攻方 AR − 守方 AR"),
	]
	if hedgehog > 0:
		steps.append(modifier("环形工事（奇袭）", "§9.8", -1, "守方环形工事内，任意等级均 −1"))
	steps.append(subtotal("奇袭掷骰修正后", "§9.8", total,
		"2d6 %d %+d%s" % [dice_total(dice_values), rating, " −1" if hedgehog > 0 else ""]))
	steps.append(lookup("奇袭阈值", "§9.8", "surprise", "overrun" if overrun else "action",
		("≤6 减移 / ≥9 加移" if overrun else "≤5 减移 / ≥10 加移")))
	var shift := int(input.get("shift", 0))
	if shift != 0:
		steps.append(dice("横移 1d6", "§9.8", [absi(shift)], "加移" if shift > 0 else "减移"))
	steps.append(result("奇袭判定", "§9.8", _band_label(band)))
	return steps


static func _band_label(band: String) -> String:
	if band == "high":
		return "加移（奇袭方获益）"
	if band == "low":
		return "减移（奇袭方受损）"
	return "无横移"


static func _weather_label(ground: String) -> String:
	match ground:
		"dry":
			return "干燥"
		"mud":
			return "泥泞"
		"freeze":
			return "封冻"
		"thaw":
			return "融雪"
	return ground


static func _air_label(air: String) -> String:
	if air == "limited":
		return "受限飞行"
	return "正常飞行"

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
