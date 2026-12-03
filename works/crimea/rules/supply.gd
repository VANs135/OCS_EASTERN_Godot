extends RefCounted

## Crimea v1.1 §1.2a、§1.3a–e、§2.1a、§3.1a：固定来源、港口另行按 §1.1d 判定。
const MapData := preload("res://works/crimea/data/map_data.gd")
const Kerch := preload("res://works/crimea/rules/kerch.gd")
const NOVOROSSIYSK := "novorossiysk"
const NOVOROSSIYSK_GATES := ["58.00", "59.01"]


## 返回具备专规资格的图上格。格边追溯、敌控等仍按当下局面和通规检查。
## 剧本若以第四乌克兰方面军到达启用苏方北线，设置 northByFrontArrival。
static func fixed_sources(calendar: Dictionary, facts: Dictionary) -> Array:
	var date := str(facts.get("date", ""))
	var front_arrived: bool = facts.get("fourthUkrainianFrontArrived") == true
	var sources := []
	match facts.get("side"):
		"axis":
			if date >= calendar.axisNovobogdanovkaStart and date <= calendar.axisNovobogdanovkaEnd:
				sources.append("36.35")
			if date >= calendar.axisTsyurupinskStart and not front_arrived:
				sources.append("7.34")
			if facts.get("controlsSevastopol") == true:
				sources.append("10.04")
			if Kerch.rail_trace_open(facts.get("straitFrozen") == true,
					facts.get("tamanRailConnected") == true):
				sources.append(Kerch.TAMAN)
		"soviet":
			sources.append_array(["59.01", "62.02"])
			var north_active: bool = front_arrived if facts.get("northByFrontArrival") == true else date >= calendar.sovietNorthStart
			if north_active:
				sources.append_array(["36.35", "10.31"])
	return sources


## §1.3a：箱内提供追溯；地图上的单位不能从盒中取补给点或追溯。
static func off_map_supply_refusal(facts: Dictionary) -> Variant:
	if facts.get("unitOnMap") == true and facts.get("sourceOffMap") == true:
		return {"code": "crimea:off-map-supply", "message": "图上单位无法从地图外盒取用具象补给或取得抽象补给"}
	return null


static func off_map_attack_refusal(facts: Dictionary) -> Variant:
	if facts.get("offMapBox") == true or facts.get("targetOffMap") == true or facts.get("originOffMap") == true:
		return {"code": "crimea:off-map-attack", "message": "地图外盒内不得战斗或轰炸"}
	return null


## §1.2a、§1.3c：只在苏方可用的新罗西斯克箱入口容许铁路出入。
static func off_map_rail_refusal(facts: Dictionary) -> Variant:
	if facts.get("offMap") != true:
		return null
	var origin := str(facts.get("from", ""))
	var destination := str(facts.get("to", ""))
	var gate := MapData.normalize_hex(destination) if origin == NOVOROSSIYSK else MapData.normalize_hex(origin)
	if facts.get("side") == "soviet" and (origin == NOVOROSSIYSK or destination == NOVOROSSIYSK) \
			and NOVOROSSIYSK_GATES.has(gate):
		return null
	return {"code": "crimea:off-map-rail", "message": "仅苏方可用铁路往返新罗西斯克箱"}
