extends RefCounted

## TFB 剧本 4 专规：苏军图外空军基地（距剧本东界 40 格、免费整备、无限容量、无空战）。
## 只回答“这架飞机能否整备/转场、转场后是否保持激活”；盘面状态写入由运行层负责。
const Result := preload("res://scripts/core/result.gd")
const Aircraft := preload("res://scripts/rules/series/aircraft.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")


## 剧本配置的图外空军基地归属哪一方；未配置或阵营不符时返回空串（该方没有图外基地）。
static func box_of(config: Dictionary, side: String) -> String:
	if config.is_empty() or str(config.get("side", "")) != side:
		return ""
	return str(config.get("box", ""))


## 剧本 4：“It can refit air units at no cost and has unlimited capacity.”
## facts：{inOffMapBox, side, cfgSide, phase, active, freeRefit, unlimited}
static func refit_verdict(facts: Dictionary) -> Dictionary:
	if facts.get("inOffMapBox") != true or str(facts.get("side", "")) != str(facts.get("cfgSide", "")):
		return Result.failure("tfb:offmap-refit-place", "只能整备停在本方图外空军基地盒内的飞机")
	if facts.get("phase") != Phase.AIRCRAFT_REFIT:
		return Result.failure("tfb:offmap-refit-phase", "整备只在飞机整备阶段进行（15.1A）")
	if facts.get("freeRefit") != true:
		return Result.failure("tfb:offmap-refit-cost", "该剧本图外空军基地未声明免费整备")
	if facts.get("active") == true:
		return Result.failure("tfb:offmap-refit-active", "该机已处于激活状态")
	return Result.success({"costT": 0, "unlimited": facts.get("unlimited") == true})


## §14.11 基地转移：图外基地与地图基地之间同样按两倍印刷航程；战斗机在正常航程内保持激活，其余转成非激活。
## facts：{distance, printedRange, airType}
static func transfer_verdict(facts: Dictionary) -> Dictionary:
	var distance := int(facts.get("distance", -1))
	var printed := int(facts.get("printedRange", 0))
	if printed <= 0:
		return Result.failure("tfb:air-transfer-range", "该机没有印刷航程，不能转场")
	if distance < 0 or not Aircraft.transfer_range_ok(distance, printed):
		return Result.failure("tfb:air-transfer-range", "超出两倍航程（%d / %d）" % [
			distance, Aircraft.transfer_range(printed)])
	var fighter := str(facts.get("airType", "")).contains("F")
	return Result.success({"distance": distance, "maximum": Aircraft.transfer_range(printed),
		"keepsActive": Aircraft.transfer_keeps_active(fighter, distance <= printed)})