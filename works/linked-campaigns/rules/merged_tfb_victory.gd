extends RefCounted

## L3（联动层）：TFB §5.0 战役终局计分在合并盘面上的接线。
## 作品之间不直接 preload（`tools/check-scenarios.ps1` R8）：11 城表由会话层
## （`scripts/session/linked_campaigns.gd::tfb_scoring_data`，读 `works/tfb/data/rules.json`）
## 随 `prepare` 注入成 `game.tfbScoring`，本层只做盘面折算与 TFB §5.0 的加总/定档。
## 口径（TFB 规则书 §5.0）：控制明斯克 4 格 +3、维尔纽斯/维捷布斯克 +2、其余 8 城各 +1；
## 每消灭轴心集团军/坦克集团军 HQ +1、中央集团军群 HQ +2；≥4RE 坦克/机械化/骑兵军退出
## 地图西缘 +1；紧急增援/STAVKA 按事件表加减；苏胜 ≥6、轴胜 ≤3、其余平局。
## - 城控：合并盘面 `hexControl` 优先（动作链接入后由战斗/进驻写入），否则按初设在场单位取控制方；
##   仍无单位的城格按 TFB 地图集初设归属轴心（Gomel 在 TFB 02 由苏军占，故 02 开局即 1 VP，
##   与 `objectives.tfb.vp.start:1` 一致，不重复累加）。
## - 消灭 HQ、西缘退出、特别事件三类加减项走 `tfbScoringInputs` 台账，
##   动作链接入前保持 0——初设死堆与撤编不算战果（它们发生在剧本开始之前）。
const Result := preload("res://scripts/core/result.gd")
const LinkMap := preload("res://works/linked-campaigns/data/board.gd")

const WORK := "tfb"
const SOVIET_WIN_AT_OR_ABOVE := 6
const AXIS_WIN_AT_OR_BELOW := 3
const HQ_LEVELS := ["army", "army-group"]
const WEST_EXIT_MIN_RE := 4.0


## 会话层注入的 TFB 5.0 城市表（`works/tfb/data/rules.json` 的 `cities` 段）。
static func city_rules(game: Dictionary) -> Array:
	var scoring: Variant = game.get("tfbScoring", {})
	if not scoring is Dictionary:
		return []
	var rows: Variant = (scoring as Dictionary).get("cities", [])
	return (rows as Array).duplicate(true) if rows is Array else []


## 城市表 → 世界格：印刷格经联动盘面别名投影；明斯克按 TFB 地图集上全部 `city_name=Minsk` 的格。
static func city_hexes(board: Dictionary, rules: Array) -> Dictionary:
	var out := {}
	var rows: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var regions: Dictionary = board.get("regions", {}) if board.get("regions") is Dictionary else {}
	for raw: Variant in rules:
		if not raw is Dictionary:
			continue
		var rule: Dictionary = raw
		var label := str(rule.get("name", ""))
		var hexes: Array = []
		if rule.get("allMappedCityHexes") == true:
			for hex: String in rows:
				if not ((regions.get(hex, []) as Array) as Array).has(WORK):
					continue
				if str((rows[hex] as Dictionary).get("city_name", "")).nocasecmp_to(label) == 0:
					hexes.append(hex)
			hexes.sort()
		else:
			for raw_printed: Variant in (rule.get("hexes", []) as Array):
				var world := LinkMap.to_world(board, WORK, str(raw_printed))
				if world != "" and not hexes.has(world):
					hexes.append(world)
			hexes.sort()
		out[label] = {"points": int(rule.get("points", 0)), "hexes": hexes,
			"allMapped": rule.get("allMappedCityHexes") == true}
	return out


## 逐格控制方：`hexControl` 已有记录优先；否则按在场单位；双方同在记 `contested`；
## 无单位的城格按 TFB 地图集初设归属轴心。
static func control(game: Dictionary, tracked: Array) -> Dictionary:
	var out := {}
	var explicit: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
	var census := {}
	for raw: Variant in (game.get("units", {}) as Dictionary).values():
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if hex == "" or str(unit.get("status", "")) != "on-map":
			continue
		if not census.has(hex):
			census[hex] = {}
		(census[hex] as Dictionary)[str(unit.get("side", ""))] = true
	for raw_hex: Variant in tracked:
		var hex := str(raw_hex)
		if hex == "":
			continue
		if explicit.has(hex):
			out[hex] = str(explicit[hex])
			continue
		var sides: Dictionary = census.get(hex, {}) if census.get(hex) is Dictionary else {}
		if sides.size() == 1:
			out[hex] = str(sides.keys()[0])
		elif sides.size() > 1:
			out[hex] = "contested"
		else:
			out[hex] = "axis"
	return out


## 城控折算：`cityVP` 与逐城 `held`（苏军须控制该城全部印刷格）。
static func breakdown(game: Dictionary) -> Dictionary:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	if board.is_empty():
		return Result.failure("link:tfb-victory", "合并盘面缺失，无法折算 TFB 5.0 城控")
	var rules := city_rules(game)
	if rules.is_empty():
		return Result.failure("link:tfb-victory", "缺 TFB 5.0 城市表（会话层未注入 tfbScoring）")
	var resolved := city_hexes(board, rules)
	var tracked: Array = []
	for label: Variant in resolved:
		tracked.append_array((resolved[label] as Dictionary).hexes)
	var by_hex := control(game, tracked)
	var cities := {}
	var city_vp := 0
	for raw: Variant in rules:
		var label := str((raw as Dictionary).get("name", ""))
		var row: Dictionary = resolved.get(label, {}) if resolved.get(label) is Dictionary else {}
		var hexes: Array = row.get("hexes", [])
		if row.get("allMapped", false) == true and hexes.size() != 4:
			return Result.failure("link:tfb-victory", "须核对明斯克全部四个城市格")
		if hexes.is_empty():
			return Result.failure("link:tfb-victory", "地图缺少 %s 的印刷格号" % label)
		var held := hexes.all(func(hex: String) -> bool: return str(by_hex.get(hex, "")) == "soviet")
		if held:
			city_vp += int(row.get("points", 0))
		cities[label] = {"points": int(row.get("points", 0)), "held": held, "hexes": hexes}
	return Result.success({"cityVP": city_vp, "cities": cities, "control": by_hex, "hexes": resolved})


## TFB §5.0 加总与定档（同一口径见作品层 `works/tfb/rules/victory.gd::campaign`）。
static func score(city_vp: int, event_vp: int, army_hq: int, army_group_hq: int, west_exit: int) -> Dictionary:
	var vp := city_vp + event_vp + army_hq + 2 * army_group_hq + west_exit
	var winner := "draw"
	var label := "平局：净 VP %d（4–5）" % vp
	if vp >= SOVIET_WIN_AT_OR_ABOVE:
		winner = "soviet"
		label = "苏联胜利：净 VP %d ≥ %d" % [vp, SOVIET_WIN_AT_OR_ABOVE]
	elif vp <= AXIS_WIN_AT_OR_BELOW:
		winner = "axis"
		label = "轴心胜利：净 VP %d ≤ %d" % [vp, AXIS_WIN_AT_OR_BELOW]
	return {"vp": vp, "winner": winner, "level": winner, "label": label}


## `tfbScoringInputs` 台账读数（缺项按 0）。
static func inputs(game: Dictionary) -> Dictionary:
	var raw: Variant = game.get("tfbScoringInputs", {})
	var row: Dictionary = raw if raw is Dictionary else {}
	var refs: Variant = row.get("westExitRefs", [])
	return {"eventVP": int(row.get("eventVP", 0)),
		"armyHqLosses": int(row.get("armyHqLosses", 0)),
		"armyGroupHqLosses": int(row.get("armyGroupHqLosses", 0)),
		"westExitCorps": int(row.get("westExitCorps", 0)),
		"westExitRefs": (refs as Array).duplicate() if refs is Array else []}


static func _ledger(game: Dictionary) -> Dictionary:
	var raw: Variant = game.get("tfbScoringInputs", null)
	if not raw is Dictionary:
		var fresh := {"eventVP": 0, "armyHqLosses": 0, "armyGroupHqLosses": 0,
			"westExitRefs": [], "westExitCorps": 0}
		game["tfbScoringInputs"] = fresh
		return fresh
	var row: Dictionary = raw
	for key: String in ["eventVP", "armyHqLosses", "armyGroupHqLosses", "westExitCorps"]:
		if not row.get(key) is int and not row.get(key) is float:
			row[key] = 0
	if not row.get("westExitRefs") is Array:
		row["westExitRefs"] = []
	return row


## 记一次轴心 HQ 消灭：集团军/坦克集团军级 +1，中央集团军群级 +2（计分时 ×2）。
static func record_hq_loss(game: Dictionary, ref: String, hq_level: String) -> Dictionary:
	if str(hq_level) not in HQ_LEVELS:
		return Result.failure("link:tfb-hq-loss", "HQ 级别只能是 army / army-group：%s" % str(hq_level))
	var ledger := _ledger(game)
	var key := "armyHqLosses" if str(hq_level) == "army" else "armyGroupHqLosses"
	ledger[key] = int(ledger.get(key, 0)) + 1
	return Result.success({"ref": ref, "level": str(hq_level), "count": int(ledger[key])})


## 记一次 ≥4RE 坦克/机械化/骑兵军退出地图西缘（同 ref 只记一次）。
static func record_west_exit(game: Dictionary, ref: String, re: float) -> Dictionary:
	if re < WEST_EXIT_MIN_RE:
		return Result.failure("link:tfb-west-exit", "退出西缘的军须 ≥%d RE（%s 为 %.1f）" % [
			int(WEST_EXIT_MIN_RE), ref, re])
	var ledger := _ledger(game)
	var refs: Array = ledger["westExitRefs"]
	if refs.has(ref):
		return Result.success({"ref": ref, "counted": false, "count": int(ledger["westExitCorps"])})
	refs.append(ref)
	ledger["westExitRefs"] = refs
	ledger["westExitCorps"] = int(ledger["westExitCorps"]) + 1
	return Result.success({"ref": ref, "counted": true, "count": int(ledger["westExitCorps"])})


## 紧急增援/STAVKA 呼吁等事件表加减 VP。
static func add_event_vp(game: Dictionary, delta: int) -> Dictionary:
	var ledger := _ledger(game)
	ledger["eventVP"] = int(ledger["eventVP"]) + int(delta)
	return Result.success({"eventVP": int(ledger["eventVP"])})


## `outcome.components.tfb`：获胜方与档位按 TFB §5.0 定档。
static func component(game: Dictionary) -> Dictionary:
	var built := breakdown(game)
	if not built.ok:
		return {"status": "unavailable", "note": str(built.get("errorMessage", ""))}
	var city: Dictionary = built.value
	var ledger := inputs(game)
	var scored := score(int(city.get("cityVP", 0)), int(ledger.get("eventVP", 0)),
		int(ledger.get("armyHqLosses", 0)), int(ledger.get("armyGroupHqLosses", 0)),
		int(ledger.get("westExitCorps", 0)))
	return {"status": "scored", "vp": int(scored.get("vp", 0)),
		"cityVP": int(city.get("cityVP", 0)), "cities": city.get("cities", {}),
		"eventVP": int(ledger.get("eventVP", 0)),
		"armyHqLosses": int(ledger.get("armyHqLosses", 0)),
		"armyGroupHqLosses": int(ledger.get("armyGroupHqLosses", 0)),
		"westExitCorps": int(ledger.get("westExitCorps", 0)),
		"winner": str(scored.get("winner", "")), "level": scored.get("level", null),
		"label": str(scored.get("label", "")), "reason": "final",
		"early": bool(game.get("endedEarly", false))}
