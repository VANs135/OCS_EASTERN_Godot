extends RefCounted

## Crimea v1.1 §4.1：第 17 集团军边界、乌克兰南缘接缝、撤运、塞瓦斯托波尔计分。
const Result := preload("res://scripts/core/result.gd")
const TRANSFER_DIVISIONS := ["73", "111", "336"]
const KHERSON_NEAR := ["D9.3", "D10.3", "D11.3", "D12.3", "D13.3"]
const KHERSON_FAR := ["D9.2", "D10.2", "D11.2", "D12.2", "D13.2", "D14.2",
	"D10.1", "D11.1", "D12.1", "D13.1", "D14.1"]


static func transfer_refusal(facts: Dictionary) -> Variant:
	if facts.get("action") in ["reinforce", "place-replacement"] and facts.get("allocatedGroup") == "crimea":
		if facts.get("toGroup") != "crimea" and facts.get("destination") != "constanta":
			return {"code": "link:crimea-allocation", "message": "克里米亚增援和补员须在克里米亚或由康斯坦察进入"}
	if facts.get("side") == "axis" and facts.get("army") == "17" and facts.get("era") == "1943-44" \
		and facts.get("scenarioAllows") != true and facts.get("action") != "evacuate" \
		and (facts.get("toGroup") != "crimea" or facts.get("inCrimea17thArea") != true) \
		and facts.get("destination") != "constanta":
		return {"code": "link:army-17-area", "message": "第 17 集团军须留在地图 F 的指定区域内"}
	return null


static func edge_effect(exterior: bool, south_of_fourth_front: bool) -> bool:
	return exterior and not south_of_fourth_front


static func mandatory_transfer(facts: Dictionary) -> Dictionary:
	if str(facts.get("division", "")) not in TRANSFER_DIVISIONS or facts.get("scheduled") != true \
		or facts.get("fromGroup") != "third-winter" or facts.get("toGroup") != "crimea":
		return Result.failure("link:crimea-transfer", "仅限计划中的三个转隶师进入克里米亚")
	return Result.success({"mandatory": true, "movementCost": 0})


static func kherson_source(control: Dictionary) -> bool:
	return not (_any_soviet(control, KHERSON_NEAR) and _any_soviet(control, KHERSON_FAR))


static func _any_soviet(control: Dictionary, hexes: Array) -> bool:
	for hex: String in hexes:
		if control.get(hex) == "soviet":
			return true
	return false


## §19.0f 海运力（Sea Cap）底值：按成员作品剧本印值，`{side: SP}`。
## 本联动包的克里米亚档固定映射到 05「铁十字」剧本（映射归联动包数据，代码里不比较剧本号，
## 母版纪律 R7b）；该剧本 `meta.sea_cap_values` = 苏军 1943 年 2 SP / 1944 年 3 SP、轴心 2 SP
## （`works/crimea/scenarios/05-cross-of-iron/data.json`，Crimea v1.1 §1.1d）；用例与该文件逐项对表。
const SEA_CAP_05 := {"soviet1943": 2.0, "soviet1944": 3.0, "axis": 2.0}


static func sea_cap_values(date: String) -> Dictionary:
	var year := int(date.substr(0, 4)) if date.length() >= 4 and date.substr(0, 4).is_valid_int() else 0
	var soviet := float(SEA_CAP_05["soviet1944"] if year >= 1944 else SEA_CAP_05["soviet1943"])
	return {"soviet": soviet, "axis": float(SEA_CAP_05["axis"])}


static func port_available(port: String, group: String) -> bool:
	return port != "odessa-box" and (group != "third-winter" or port not in ["odessa", "kherson"])


static func sevastopol_supply(control: String, isolated: bool) -> Dictionary:
	return {"axisTrace": control == "axis",
		"isolatedReplacementStepsPerTurn": 1 if control == "axis" and isolated else 0}


static func evacuate(facts: Dictionary, ledger: Dictionary, roll: Callable) -> Dictionary:
	var re := float(facts.get("re", 0))
	var turn := int(facts.get("turn", 0))
	var id := str(facts.get("unitId", ""))
	if turn < 1 or id.is_empty() or not is_finite(re) or re <= 0 or facts.get("side") != "axis" \
		or facts.get("odessaControl") != "axis" or facts.get("fromSevastopol") != true \
		or facts.get("mobility") != "leg" or facts.get("mode") != "combat" \
		or float(facts.get("nearestSoviet", INF)) > 15 or int(ledger.get("turn", 0)) > turn:
		return Result.failure("link:crimea-evacuation", "该单位或局势不符合经塞瓦斯托波尔撤往敖德萨的条件")
	var current := ledger if int(ledger.get("turn", 0)) == turn else {}
	var units: Array = current.get("units", []).duplicate()
	var total := float(current.get("usedRE", 0)) + re
	if total > 2 or id in units:
		return Result.failure("link:crimea-evacuation-cap", "该单位已尝试撤运或已用完 2 RE 撤运配额")
	var die := int(roll.call("crimea-evacuation"))
	if die < 1 or die > 6:
		return Result.failure("link:crimea-evacuation-die", "撤运骰须在 1 至 6")
	units.append(id)
	return Result.success({"ledger": {"turn": turn, "usedRE": total, "units": units},
		"arrives": die <= 4, "eliminated": die >= 5})


static func air_command_in_range(facts: Dictionary) -> bool:
	for hq: Dictionary in facts.get("luftflotte", []):
		if hq.get("group") == facts.get("missionGroup") and float(hq.get("distance", INF)) <= 60:
			return true
	return false


static func coastal_front(facts: Dictionary) -> Dictionary:
	return {"independentPosture": true, "maySimulcastInRegroup": true,
		"meetsMinimum": int(facts.get("armyHQs", 0)) >= 1 and float(facts.get("artilleryRE", 0)) >= 1}


static func victory(third_winter_vp: int, soviet_controlled_sevastopol_hexes: int) -> Dictionary:
	var bonus := 2 if soviet_controlled_sevastopol_hexes == 2 else 0
	return {"vp": third_winter_vp + bonus, "sevastopolVP": bonus}
