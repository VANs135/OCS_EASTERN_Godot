extends RefCounted

## L3（东线联动层）：§19.0a–e 港口容量随轰炸伤害折档。
##
## 判据全在 L1 `scripts/rules/series/naval/ports.gd`（印值 SP × 4T × 降档比例，取整到最近 T；
## 专属伤害轨按轨道值），本模块只把合并盘面的印面港口列、`game.portDamage` 台账与
## `game.date` 的年代档位装配成 L1 认的港口字典，**只读 game，不产生新状态**。
##
## 数据来源（#211 起）：封版库格内 `port_hex`/`port_capacity_t`/`port_capacity_sp`、
## `port_capacity_t_by_era`/`port_capacity_sp_by_era`（键 `1941-42`/`1943-44`），
## 以及将来可选的 `port_damage_track`（有专属轨的港口，如塞瓦斯托波尔印面「3 命中 4、4 命中 2」）。
##
## 印值同源约定（#213）：SP 是唯一真源，T 一律由 SP × 4 派生（§4.7a 1SP = 4T），
## 免得某格只带 T 表、只带 SP 表或两表不一致时，`printedT` 与 L1 实算的 `capacityT` 互相矛盾。
##
## 性能约定（#213）：每格控制方要走一次全单位普查（`merged_control.gd::_census`），
## 逐港单独查会让 `ports_of` 变成 N 次全盘普查——批量装配时改用 `control_map` 一次算完。

const Ports := preload("res://scripts/rules/series/naval/ports.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")

const ERA_1941 := "1941-42"
const ERA_1943 := "1943-44"
const SP_T := 4.0
## §19.0c/d：港口作业回合台账（`hex → {repairedTurn?, reducedTurn?}`）。
## 「每港口每回合只能修/降一次」的判据在 L1 `naval_actions.gd::plan_port_work`，
## 这里只留台账键名与视图取用口，免得命中台账（`portDamage`）与作业台账混写。
const OPS_KEY := "portOps"


## 作战日期 → 印面容量年代档（只认印面上出现过的两档；空日期返回空串，表示不分档）。
static func era_key(date: String) -> String:
	var year := int(date.substr(0, 4))
	if year <= 0:
		return ""
	if year <= 1942:
		return ERA_1941
	return ERA_1943


static func _board(game: Dictionary) -> Dictionary:
	return game.get("board", {}) if game.get("board") is Dictionary else {}


static func _hexes(game: Dictionary) -> Dictionary:
	var board := _board(game)
	return board.get("hexes", {}) if board.get("hexes") is Dictionary else {}


## 逐港命中（`game.portDamage`），缺键按 0。
static func hits(game: Dictionary, hex: String) -> int:
	var ledger: Dictionary = game.get("portDamage", {}) if game.get("portDamage") is Dictionary else {}
	return clampi(int(ledger.get(hex, 0)), 0, Ports.port_max_hits())


## 印面容量（SP）：年代档 → 总容量 → 由 T 表换算；SP 是唯一真源。
static func printed_capacity_sp(row: Dictionary, era: String) -> float:
	if era != "" and row.get("port_capacity_sp_by_era") is Dictionary:
		var sp_by_era: Dictionary = row.get("port_capacity_sp_by_era")
		if sp_by_era.has(era):
			return float(sp_by_era[era])
	if era != "" and row.get("port_capacity_t_by_era") is Dictionary:
		var t_by_era: Dictionary = row.get("port_capacity_t_by_era")
		if t_by_era.has(era):
			return float(t_by_era[era]) / SP_T
	if row.get("port_capacity_sp") != null:
		return float(row.get("port_capacity_sp"))
	if row.get("port_capacity_t") != null:
		return float(row.get("port_capacity_t")) / SP_T
	return 0.0


## 印面容量（T）：由 SP 派生，保证 `printedT == printedSp × 4`。
static func printed_capacity_t(row: Dictionary, era: String) -> float:
	return printed_capacity_sp(row, era) * SP_T


## 专属伤害轨（印面有轨的港口）；缺键返回空数组，表示走通用比例表。
static func damage_track(row: Dictionary) -> Array:
	for key: String in ["port_damage_track", "portDamageTrack", "damage_track"]:
		var raw: Variant = row.get(key)
		if raw is Array and not (raw as Array).is_empty():
			return (raw as Array).duplicate()
	return []


## L1 认的港口字典：`printedCapacitySp` + `hits`（+ 可选 `damageTrack`）。
## `control_override` 非空时直接用（批量装配时由 `control_map` 一次算好，免得再走全盘普查）。
static func port_input(game: Dictionary, hex: String, control_override: String = "") -> Dictionary:
	var row: Variant = _hexes(game).get(hex)
	if not row is Dictionary:
		return {}
	var cell: Dictionary = row
	var era := era_key(str(game.get("date", "")))
	var control := control_override if control_override != "" else MergedControl.control_of(game, hex)
	return _port_from(game, hex, cell, era, control)


## 由已取好的格行装港口字典（批量路径复用，避免每格重取 `board`/`date`）。
static func _port_from(game: Dictionary, hex: String, cell: Dictionary, era: String,
		control: String) -> Dictionary:
	var printed_sp := printed_capacity_sp(cell, era)
	if not bool(cell.get("port_hex", false)) and printed_sp <= 0.0:
		return {}
	var port := {
		"hex": hex,
		"printedCapacitySp": printed_sp,
		"hits": hits(game, hex),
		"control": control,
	}
	var track := damage_track(cell)
	if not track.is_empty():
		port["damageTrack"] = track
	if cell.get("lstPort") != null:
		port["lstPort"] = cell.get("lstPort")
	return port


## §19.0a：当前可用容量（T）；非港口格返回 0。
static func capacity_t(game: Dictionary, hex: String) -> float:
	var port := port_input(game, hex)
	if port.is_empty():
		return 0.0
	return Ports.port_capacity_t(port)


static func capacity_sp(game: Dictionary, hex: String) -> float:
	return capacity_t(game, hex) / SP_T


## 单港台账行：印值、命中、当前容量、是否仍可被轰炸（18.4f）、是否有专属轨。
static func port_row(game: Dictionary, hex: String, control_override: String = "") -> Dictionary:
	var port := port_input(game, hex, control_override)
	if port.is_empty():
		return {}
	var row: Variant = _hexes(game).get(hex)
	if not row is Dictionary:
		return {}
	return _row_from(port, row, era_key(str(game.get("date", ""))))


## §4.5a 港口可用性的事实表：原始敌方 ZOC 格集 + 本方战斗单位所在格集。
## 由视图侧提供（那里已有归一后的单位表），rules 层不再自己走一次全单位普查。
static func zoc_facts(units: Dictionary, side: String, neighbors: Dictionary) -> Dictionary:
	var friendly := {}
	for raw_id: Variant in units.keys():
		var unit: Variant = units[raw_id]
		if not unit is Dictionary:
			continue
		if str((unit as Dictionary).get("side", "")) != side:
			continue
		var hex := str((unit as Dictionary).get("hex", ""))
		if hex != "" and bool((unit as Dictionary).get("combat", false)):
			friendly[hex] = true
	return {"zoc": Zoc.enemy_zoc(units, side, neighbors), "friendly": friendly}


## 由已装好的港口字典与格行出台账行（`ports_of` 批量路径复用）。
## `side` 非空时按 §19.0a/§4.5a 补「谁控制、谁能用」四档：本方控制、原始敌方 ZOC、
## 抵消情形、海运/港口补给两条容量（海运即使被友军抵消也归零，港口补给抵消后恢复）。
static func _row_from(port: Dictionary, cell: Dictionary, era: String, side: String = "",
		facts: Dictionary = {}) -> Dictionary:
	var printed_sp := float(port.get("printedCapacitySp", 0.0))
	var capacity := Ports.port_capacity_t(port)
	var row := {
		"hex": str(port.get("hex", "")),
		"control": str(port.get("control", "")),
		"city": str(cell.get("city_name", "")),
		"era": era,
		"printedT": printed_sp * SP_T,
		"printedSp": printed_sp,
		"hits": int(port.get("hits", 0)),
		"maxHits": Ports.port_max_hits(),
		"capacityT": capacity,
		"capacitySp": capacity / SP_T,
		"track": damage_track(cell),
		"bombardable": Ports.port_is_bombardable(port),
	}
	if side == "":
		return row
	var hex := str(port.get("hex", ""))
	var raw_zoc: Array = facts.get("zoc", []) if facts.get("zoc") is Array else []
	var friendly: Dictionary = facts.get("friendly", {}) if facts.get("friendly") is Dictionary else {}
	var enemy_zoc := raw_zoc.has(hex)
	var negated := bool(friendly.get(hex, false))
	var sealift := Ports.port_capacity_for_action({
		"port": port, "enemyZoc": enemy_zoc, "zocNegatedByFriendly": negated,
		"action": "sealift",
	})
	var supply := Ports.port_capacity_for_action({
		"port": port, "enemyZoc": enemy_zoc, "zocNegatedByFriendly": negated,
		"action": "portSupply",
	})
	var mine := str(port.get("control", "")) == side
	row["mine"] = mine
	row["enemyZoc"] = enemy_zoc
	row["zocNegated"] = negated
	row["sealiftT"] = sealift
	row["portSupplyT"] = supply
	# §19.0a 海运装卸与海运同走 L1 的 `shipping` 策略（`naval_actions` 的 sealift 起讫港都传
	# `action="sealift"`），海运即使在敌 ZOC 被友军抵消后仍归零；港口补给另有一档可抵消（`portSupplyT`）。
	# 故「可用」按最严档取：本方控制且海运容量 > 0。
	# 注意边界：两栖卸载（`naval_actions:214`）与登陆船装卸（`naval_actions:581`）属 §18.5/§18.6 链，
	# L1 传 `sealift_direction=false`，抵消后仍可恢复容量；那不是 §19.0a 港口容量主体，本层不表达。
	row["usable"] = mine and sealift > 0.0
	row["shutdown"] = enemy_zoc and not negated
	row["sealiftUsable"] = mine and sealift > 0.0
	row["portSupplyUsable"] = mine and supply > 0.0
	var reason := ""
	if not mine:
		reason = "link:port-owner"
	elif sealift <= 0.0:
		reason = "naval:19.0a"
	row["usageReason"] = reason
	return row


## 全部港口格（按格号排序）。供视图/投影与将来的海运、装卸、补给源消费者取表。
## `side` 与 `facts`（`zoc_facts` 的产物）非空时，每行额外带可用性四档。
static func ports_of(game: Dictionary, side: String = "", facts: Dictionary = {}) -> Array:
	var hexes := _hexes(game)
	var era := era_key(str(game.get("date", "")))
	var candidates: Array = []
	# 快筛：全盘上万格只留带港口列的行（`port_hex` 或任一容量列），别在视图里逐格装字典。
	for raw_hex: Variant in hexes:
		var row: Variant = hexes[raw_hex]
		if not row is Dictionary:
			continue
		var cell: Dictionary = row
		if not bool(cell.get("on_map", false)):
			continue
		if not bool(cell.get("port_hex", false)) and cell.get("port_capacity_t") == null \
				and cell.get("port_capacity_sp") == null:
			continue
		candidates.append(str(raw_hex))
	candidates.sort()
	# 控制方一次批量算：逐港单独 `control_of` 会把全单位普查跑成 N 遍。
	var controls := MergedControl.control_map(game, candidates)
	var ops: Dictionary = game.get(OPS_KEY, {}) if game.get(OPS_KEY) is Dictionary else {}
	var out: Array = []
	for hex: String in candidates:
		var cell: Variant = hexes.get(hex)
		if not cell is Dictionary:
			continue
		var owner := str(controls[hex]) if controls.get(hex) != null else ""
		var port := _port_from(game, hex, cell, era, owner)
		if port.is_empty():
			continue
		var row := _row_from(port, cell, era, side, facts)
		# §19.0c/d 本回合已降容/已修理（共享 UI 据此置灰按钮，判据仍归 L1）。
		var marks: Variant = ops.get(hex)
		if marks is Dictionary:
			for key: String in ["repairedTurn", "reducedTurn"]:
				row[key] = str((marks as Dictionary).get(key, ""))
		out.append(row)
	return out
