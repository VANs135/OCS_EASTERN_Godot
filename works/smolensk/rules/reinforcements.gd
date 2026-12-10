extends RefCounted

const Result := preload("res://scripts/core/result.gd")


## §1.6b：19 Aug 起改用 Late 补给列，并对补员骰使用表中的 DRM。
static func variable_arrivals(data: Dictionary, side: String, date: String,
		supply_roll: int, replacement_roll: int) -> Dictionary:
	var charts: Dictionary = data.charts[side]
	if supply_roll < 2 or supply_roll > 12 or replacement_roll < 2 or replacement_roll > 12:
		return Result.failure("smolensk:arrival-dice", "补给表和补员表各用两颗六面骰")
	var late: bool = date >= data.lateFrom
	var effective: int = replacement_roll + (int(charts.lateReplacementDrm) if late else 0)
	var supply := _roll_row(charts.supply, supply_roll)
	var replacement := _roll_row(charts.replacement, effective)
	if supply.is_empty() or replacement.is_empty():
		return Result.failure("smolensk:arrival-chart", "补给或补员表缺少该骰面")
	return Result.success({"sp": supply.lateSp if late else supply.earlySp,
		"replacements": replacement.result.duplicate(), "effectiveReplacementRoll": effective})


## §1.6a：日程与替代单位由到达卡提供。撤收免移动和油料，未补内储从下一笔补给扣除。
static func removal_plan(unit_id: String, restock_tokens: int) -> Dictionary:
	return {"removeUnitId": unit_id, "needsMovement": false, "fuelTokens": 0,
		"deductFromNextSupplyArrivalTokens": restock_tokens}


## §1.6b、§2.1、§3.1：地面增援按到达卡入场，以下三类补给/补员落点另判。
## 通规计算 trace、direct draw 和可卸货铁路路径。
static func arrival_placement(data: Dictionary, side: String, kind: String, facts: Dictionary) -> bool:
	match kind:
		"aircraft":
			return facts.friendlyAirfield and facts.traceSupply
		"extra-supply":
			return facts.byAirTransport
		"scheduled-ground":
			return facts.allowedByArrivalCard
		"supply":
			return facts.openEdgeSource or (
				facts.city and facts.canDetrain and facts.validRailRoute
				and facts.railGauge == data.railGauge.usableBySide[side]
				and int(facts.spAtCityAfter) <= 1)
		"replacement", "breakout-return":
			return facts.openEdgeSource or (facts.friendlyHq and facts.directDraw)
	return false


## §1.6b：Pax/Eq 可留存，Ftr/Tac 只补一步。飞机从死亡堆回来时以激活状态进场。
static func aircraft_replacement(resource: String, aircraft_class: String, steps: int,
		max_steps: int) -> Dictionary:
	var allowed := (resource == "ftr" and aircraft_class == "F"
		or resource == "tac" and aircraft_class in ["T", "S", "Tpt"])
	if not allowed or steps >= max_steps:
		return Result.failure("smolensk:aircraft-replacement", "该补员类别不能为此飞机恢复一步")
	return Result.success({"stepsAfter": steps + 1, "activateOnArrival": steps == 0, "canSave": false})


static func retained_replacements(holdings: Dictionary) -> Dictionary:
	return {"pax": holdings.get("pax", 0), "eq": holdings.get("eq", 0)}


## §1.6c：免费步兵师从匹配印值的死亡堆师中随机抽；候选按 ID 排序，供重放使用。
## division 和印刷的 attack、ar、ma 由单位数据库适配器给出。
static func special_division_candidates(data: Dictionary, dead_units: Array) -> Array:
	var ids: Array = []
	for unit: Dictionary in dead_units:
		if not unit.division or unit.side != "soviet":
			continue
		for row: Dictionary in data.freeSpecialFactors:
			if unit.attack == row.attack and unit.ar == row.ar and unit.ma == row.ma:
				ids.append(unit.id)
				break
	ids.sort()
	return ids


## 独立掷 1d6，苏方师的随机选择由通用 RNG 和候选池处理。
static func special_replacement(data: Dictionary, side: String, date: String, die: int) -> Dictionary:
	if date >= data.specialUntil:
		return Result.success(null)
	var row := _roll_row(data.charts[side].specialReplacement, die)
	if row.is_empty():
		return Result.failure("smolensk:special-repl-die", "特殊补员须使用一颗六面骰")
	return Result.success({"kind": row.kind, "canSave": false,
		"divisionStepsLostOnReturn": 1 if side == "soviet" else 0})


## §2.3a、§3.3a：作品表给出免费、常规及限专用补员的重建类别和成本。
static func rebuild_row(data: Dictionary, side: String, unit_type: String) -> Dictionary:
	var table: Dictionary = data.charts[side].rebuild
	var row: Dictionary = table.get(unit_type, {})
	return row.duplicate(true)


## §3.3c：19 Aug 起，每个轴方增援相位试掷，直至移除一个指定编队。
static func variable_exit(data: Dictionary, side: String, date: String, resolved: bool, die: int) -> Dictionary:
	if side != "axis" or resolved or date < data.variableExitFrom:
		return Result.success(null)
	if die < 1 or die > 6:
		return Result.failure("smolensk:variable-exit-die", "可变撤离须使用一颗六面骰")
	var formation: Variant = data.variableExitByRoll.get(str(die))
	return Result.success({"formation": formation, "resolved": formation != null})


## §3.6、§4.1b：正常窗口必须掷骰，额外轴方补给选项按到达卡自动生效。
static func random_event(data: Dictionary, side: String, date: String, more_supply: bool, roll: int) -> Dictionary:
	if side != "axis":
		return Result.success(null)
	if more_supply and data.moreSupplyDates.has(date):
		return Result.success(_supply_train(data, true))
	if date < data.randomEventFrom or date > data.randomEventTo:
		return Result.success(null)
	var row := _roll_row(data.randomEvents, roll)
	if row.is_empty():
		return Result.failure("smolensk:random-event-dice", "轴方随机事件须使用两颗六面骰")
	if row.kind == "supply_train":
		return Result.success(_supply_train(data, false))
	return Result.success({"kind": "aircraft", "aircraft": row.aircraft, "deactivateAllOfType": true})


static func _supply_train(data: Dictionary, automatic: bool) -> Dictionary:
	return {"kind": "supply_train", "sp": data.supplyTrainSp, "automatic": automatic,
		"useRailCapacity": false, "detrainableHexRequired": true}


static func _roll_row(rows: Array, die: int) -> Dictionary:
	for row: Dictionary in rows:
		if die >= int(row.min) and die <= int(row.max):
			return row
	return {}
