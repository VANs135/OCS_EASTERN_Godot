extends RefCounted

## 斯摩棱斯克 §§1.6b/1.6c/3.3c/3.6：增援阶段可变增援编排。
## 通规表由 rules/reinforcements.gd 判定，本模块只把作品文档整理成该模块的输入形状。

const Result := preload("res://scripts/core/result.gd")
const Reinforcements := preload("res://works/smolensk/rules/reinforcements.gd")


static func context(game: RefCounted) -> Dictionary:
	var data: Dictionary = game.rule_data().get("reinforcement", {}).duplicate(true)
	var docs: Dictionary = game.catalog.get("documents", {})
	var constants: Dictionary = docs.get("rulesConstants", {}).get("smolensk", {})
	var axis_arrivals: Dictionary = docs.get("arrivalsAxis", {})
	data["lateFrom"] = str(data.get("lateFrom", constants.get("variableExitStart", "1941-08-19")))
	data["specialUntil"] = str(data.get("specialUntil", constants.get("specialReplEndDate", "1941-08-19")))
	data["variableExitFrom"] = str(constants.get("variableExitStart", "1941-08-19"))
	data["randomEventFrom"] = str(constants.get("randomEventFrom", "1941-07-19"))
	data["randomEventTo"] = str(constants.get("randomEventTo", "1941-08-15"))
	var random_events: Dictionary = axis_arrivals.get("randomEvents", {})
	data["moreSupplyDates"] = random_events.get("option4_1bDates", [])
	data["supplyTrainSp"] = 2
	data["randomEvents"] = _event_rows(random_events.get("table", {}))
	var exit_rows: Dictionary = constants.get("variableExitTable", {})
	var by_roll := {}
	for key: String in exit_rows:
		var text := str(exit_rows[key])
		if text.find("roll again") >= 0:
			continue
		var formation := ""
		if text.find("SS Reich") >= 0:
			formation = "SS Reich"
		elif text.find("14 Mtr") >= 0:
			formation = "14 Mtr"
		if formation.is_empty():
			continue
		for face: String in key.split("-"):
			if face.is_valid_int():
				by_roll[int(face)] = formation
	data["variableExitByRoll"] = by_roll
	return data


static func _event_rows(table: Dictionary) -> Array:
	var rows: Array = []
	for label: String in table:
		var value := str(table[label])
		var bounds := label.split("-")
		var lo := int(bounds[0])
		var hi := int(bounds[bounds.size() - 1])
		var row := {"min": lo, "max": hi}
		if value.find("Supply Train") >= 0:
			row["kind"] = "supply_train"
		else:
			row["kind"] = "aircraft"
			row["aircraft"] = value
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.min) < int(b.min))
	return rows


## 一次增援阶段的主掷：1.6b 补给/补员表，轴方另掷 3.3c/3.6。
static func plan(game: RefCounted, side: String, date: String, rolls: Dictionary) -> Dictionary:
	var data := context(game)
	var supply_die := int(rolls.get("supply", 0))
	var repl_die := int(rolls.get("repl", 0))
	var arrival := Reinforcements.variable_arrivals(data, side, date, supply_die, repl_die)
	if not arrival.ok:
		return arrival
	var value: Dictionary = arrival.value.duplicate(true)
	value["supplyDice"] = supply_die
	value["replDice"] = repl_die
	value["randomEvent"] = null
	value["variableExit"] = null
	var late: bool = date >= str(data.lateFrom)
	value["late"] = late
	var exit_rule := Reinforcements.variable_exit(data, side, date,
		bool(game.state.get("variableExitResolved", false)), int(rolls.get("exit", 0)))
	if not exit_rule.ok:
		return exit_rule
	value["variableExit"] = exit_rule.value
	var random_rule := Reinforcements.random_event(data, side, date,
		bool(game.state.get("option4_1b", false)), int(rolls.get("random", 0)))
	if not random_rule.ok:
		return random_rule
	value["randomEvent"] = random_rule.value
	value["detail"] = describe(side, date, value)
	return Result.success(value)


static func describe(side: String, date: String, value: Dictionary) -> String:
	var repl: Dictionary = value.get("replacements", {})
	var parts: Array = []
	parts.append("%s 补给表 %d ⇒ %d SP" % ["Late" if bool(value.get("late", false)) else "Early", int(value.get("supplyDice", 0)), int(value.get("sp", 0))])
	parts.append("补员表 %d ⇒ Ftr %d / Tac %d / Pax %d / Eq %d" % [int(value.get("effectiveReplacementRoll", 0)),
		int(repl.get("ftr", 0)), int(repl.get("tac", 0)), int(repl.get("pax", 0)), int(repl.get("eq", 0))])
	var exit: Variant = value.get("variableExit")
	if exit is Dictionary and not exit.is_empty():
		parts.append("可变撤离 3.3c：%s" % ("移除 %s" % str(exit.get("formation", "")) if bool(exit.get("resolved", false)) else "下回合再掷"))
	var event: Variant = value.get("randomEvent")
	if event is Dictionary and not event.is_empty():
		if str(event.get("kind", "")) == "supply_train":
			parts.append("随机事件 3.6：Supply Train +%d SP（不用铁路容量）" % int(event.get("sp", 2)))
		else:
			parts.append("随机事件 3.6：%s 全部转非激活" % str(event.get("aircraft", "")))
	return "%s %s 可变增援：%s" % ["轴心" if side == "axis" else "苏联", date, "；".join(parts)]