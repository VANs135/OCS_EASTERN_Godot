extends RefCounted

## TFB §§1.7、2.1、3.1、3.11。补员表和 OOA 条目由相应开局的数据包提供。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const SOVIET_SPECIAL := ["arty", "at", "assault", "aa", "hog", "hq", "partisan", "pontoon"]
const AXIS_SPECIAL := ["alert", "arty", "hog", "tiger"]


static func rebuild(facts: Dictionary) -> Dictionary:
	var side: Variant = facts.get("side")
	var kind: Variant = facts.get("kind")
	var location: Variant = facts.get("location")
	var eligible := false
	if facts.get("phase") != Phase.REINFORCEMENT or side not in ["axis", "soviet"]:
		return Result.failure("tfb:rebuild-phase", "在本方增援阶段结算补员")
	if kind == "air":
		eligible = facts.get("aircraft") == true \
			and (facts.get("depletedOnMap") == true or facts.get("deadPile") == true)
	elif kind == "eq":
		eligible = facts.get("aircraft") != true and facts.get("axisTiger") != true \
			and int(facts.get("unitAr", 99)) <= int(facts.get("maxAr", -1)) \
			and (facts.get("deadPile") == true or facts.get("sovietMufArtilleryRebuild") == true)
	elif kind == "pax":
		eligible = facts.get("paxEligible") == true
	elif kind == "ally":
		eligible = side == "axis" and facts.get("nation") == "hungarian"
	if not eligible:
		return Result.failure("tfb:rebuild-unit", "所选单位不符合该补员种类")
	if kind == "air":
		if facts.get("deadPile") != true or (location == "airbase" and facts.get("inTrace") == true):
			return Result.success({"mayBank": false, "restoreFullStrength": true})
	elif side == "soviet":
		if location == "rvgk":
			return Result.success({"mayBank": kind == "pax", "restoreFullStrength": false})
	elif facts.get("inTrace") == true and facts.get("nationalityMatchesHq") == true \
			and facts.get("kessel") != true and facts.get("hqCombatFace") == true \
			and float(facts.get("distanceToHq", INF)) <= (2 if facts.get("depletedOnMap") == true else 0):
		return Result.success({"mayBank": kind in ["pax", "ally"], "restoreFullStrength": false})
	return Result.failure("tfb:rebuild-location", "重建必须在合格 HQ、空军基地或 RVGK 的指定位置进行")


static func special(facts: Dictionary) -> Dictionary:
	var kind: Variant = facts.get("kind")
	var axis: bool = facts.get("side") == "axis"
	if kind not in (AXIS_SPECIAL if axis else SOVIET_SPECIAL):
		return Result.failure("tfb:special-replacement", "特别补员种类不适用于该阵营")
	if kind == "hog" and (facts.get("inTrace") != true or facts.get("garrisonHedgehog") == true \
			or int(facts.get("hedgehogLevel", 0)) >= 2):
		return Result.failure("tfb:special-hedgehog", "用特别补员设置环形工事须在可追溯格进行，且不得升级守备队自带的环形工事")
	return Result.success({"costT": 0, "mayBank": kind == "tiger" and facts.get("tigerInDeadPile") != true,
		"expiresThisTurn": not (kind == "tiger" and facts.get("tigerInDeadPile") != true)})


static func stavka(facts: Dictionary, calendar: Dictionary) -> Dictionary:
	var date := str(facts.get("date", ""))
	if facts.get("phase") != Phase.REINFORCEMENT or facts.get("side") != "soviet" \
			or date < str(calendar.from) or date >= str(calendar.withdraw) or facts.get("alreadyRequested") == true:
		return Result.failure("tfb:stavka-window", "最高统帅部储备只能在指定日历窗口内每回合申请一次")
	return Result.success({"sovietVP": -1, "withdraw": calendar.withdraw})


## 剧本到达表渠道。OCS 13.6b：可在敌方 ZOC 到达，但不得落在敌方战斗单位所在格。
## 04“Any detrainable hex”：剧本范围内可卸车格（城市或方面军 HQ）；
## 02“Any Front HQ”：方面军 HQ 所在格；“Any Army or Army Group HQ”：集团军/坦克集团军/集团军群 HQ 所在格；
## “At any Air Base”：本方地图空军基地格；“A1.10 or A9.01”：点名印刷格（或关系）；
## 01“Place with any unit of their formation in Trace supply”：同编制单位所在且 Trace 的格；
## “Any north map-edge road hex west of the AGN marker”：北缘道路格中位于当前 AGN 标记以西者。
## facts：inPlay（剧本范围内）、detrainable、enemyCombat、frontHq、armyHq、airBase、named（印刷格号规范形）、
## formationUnit、inTrace、northEdgeRoadWestOfAgn。
static func arrival_hex_allowed(channel: String, facts: Dictionary) -> bool:
	var lowered := channel.strip_edges().to_lower()
	if lowered == "any detrainable hex":
		return facts.get("inPlay") == true and facts.get("detrainable") == true \
			and facts.get("enemyCombat") != true
	if facts.get("inPlay") != true or facts.get("enemyCombat") == true:
		return false
	if lowered == "any front hq":
		return facts.get("frontHq") == true
	if lowered == "any army or army group hq":
		return facts.get("armyHq") == true
	if lowered == "at any air base":
		return facts.get("airBase") == true
	if lowered == "place with any unit of their formation in trace supply":
		return facts.get("formationUnit") == true and facts.get("inTrace") == true
	if lowered == "any north map-edge road hex west of the agn marker":
		return facts.get("northEdgeRoadWestOfAgn") == true
	var tokens := named_hex_tokens(channel)
	if not tokens.is_empty():
		return tokens.has(str(facts.get("named", "")))
	return false


## 点名印刷格渠道（如 “A1.10 or A9.01”）：拆出全部形如 字母+列.行 的格号并规范为“B18.18”形。
static func named_hex_tokens(channel: String) -> Array:
	var out: Array = []
	for raw: Variant in channel.split(" or ", false):
		var token := canonical_printed(str(raw))
		if token != "" and not out.has(token):
			out.append(token)
	return out


static func canonical_printed(text: String) -> String:
	var parts := text.strip_edges().split(".")
	if parts.size() != 2 or parts[0].length() < 2 or parts[1].is_empty():
		return ""
	var head := parts[0]
	var map := head.substr(0, 1).to_upper()
	if map < "A" or map > "Z" or not head.substr(1).is_valid_int() or not parts[1].is_valid_int():
		return ""
	return "%s%d.%d" % [map, int(head.substr(1)), int(parts[1])]
