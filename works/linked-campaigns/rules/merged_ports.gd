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


## §19.0e「港口和追溯补给」的专规裁定（#220）。通规原文：**游戏专属规则规定哪些港口
## 是补给源；港口的容量降到小于 1SP 的水平时，本可作为补给源的港口失去该能力。**
## 三作专规逐条核过：
##   - TFB 2.1a / 3.1a 与 TTW 2.1a / 3.1a 只把「地图边沿带道路或铁轨的格」定为补给源
##     （按 AGS/AGN 标记与日期分方），**没有把任何港口列为补给源**；
##   - CRM 1.1d 才把港口定为补给源，并分方给档位：轴心——容量跌破 1SP 即不再是补给源；
##     苏联——仍是「有限补给源」，每 1T 当前容量可供 2RE 单位追溯（2T 港 → 4RE）。
##     1.1d 另有两条子条：黑海港口「轴心须控制塞瓦斯托波尔才可用」、亚述海港口「须控制
##     刻赤海峡两岸且状态非 Ice，德方还须控塞港」，苏军侧「随时可用」。
## 故本层按格的工作归属判：只有 crimea 属的港口参与港口补给源，其余作品的港口如实不作源
## （不把 CRM 专规外推到 TFB/TTW，也不因此把它们的港口踢出 §19.0a 装卸容量）。
const WORK_CRIMEA := "crimea"
## CRM 1.1d：苏联方有限档的换算率——每 1T 当前容量供 2RE。
const SOVIET_RE_PER_T := 2.0
## §19.0e 的失效门槛：1SP = 4T（§4.7a）。
const MIN_SOURCE_T := 4.0


## 塞瓦斯托波尔在 CRM 地图库里的城名（1.1d 的港口可用门按此派生两城格）。
const SEVASTOPOL_CITY := "Sevastopol"


## CRM 1.1d 两条子条里轴心共用的前提：**轴心必须控制塞瓦斯托波尔**——黑海港口才可用，
## 亚述海港口德方也「还要」控塞港；苏军侧不受此门（`Russians can always use them`）。
## 塞港两城格由地图库 `city_name` 派生，与到达结算、胜负结算同一口径；两格须都归轴心。
static func _sevastopol_held(game: Dictionary) -> bool:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes := MergedControl.city_hexes(board, WORK_CRIMEA, SEVASTOPOL_CITY)
	if hexes.is_empty():
		# 该拓扑下没有塞港城格（如 TFB＋第三冬封版）：按未控处理，不静默放宽。
		return false
	var controls := MergedControl.control_map(game, hexes)
	for raw: Variant in hexes:
		if str(controls.get(str(raw), "")) != "axis":
			return false
	return true


static func _crimea_cell(cell: Dictionary) -> bool:
	var sources: Variant = cell.get("sources", [])
	if not sources is Array:
		return false
	for raw: Variant in sources:
		if raw is Dictionary and str((raw as Dictionary).get("work", "")) == WORK_CRIMEA:
			return true
	return false


## §19.0e 逐港判定（只读）。`facts` 形状与 `ports_of` 一致（`zoc` / `friendly`）。
## 判序按规则原文：① 港口须本方控制（控制方才有补给源）；② 未抵消的敌方 ZOC 使港口停运
## （§19.0a，追溯补给可用己方单位抵消，故这里取抵消后的 `portSupplyT`）；③ 只有专规
## 指定的港口才是源；④ 轴心侧先过塞港门（CRM 1.1d）、再按容量档分方。
## 每行给 `supplySource`（能否作源）、`limited`（苏军低容量有限档）、`reLimit`（有限档
## 可供给的 RE 上限，非有限档为 0）、`supplyT`（抵消后港口补给容量）、`reason`、
## `sevGate`（轴心侧塞港门判果 `held`/`lost`，苏军与非克里米亚港口为 `n/a`）。
## `seaScope` 恒为 `"azov-not-wired"`：黑海/亚述海的分组需要格级海域归属（三库无该字段），
## 亚述海的「控刻赤海峡两岸 + 非 Ice」也未判；已判的只有两类港口共有的塞港门（见上）。
static func supply_source_rows(game: Dictionary, side: String, facts: Dictionary = {}) -> Array:
	var out: Array = []
	var sev_held: Variant = null
	for raw: Variant in ports_of(game, side, facts):
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		var cell: Variant = _hexes(game).get(hex)
		var is_crimea := _crimea_cell(cell) if cell is Dictionary else false
		var cap_t := float(row.get("capacityT", 0.0))
		var supply_t := float(row.get("portSupplyT", 0.0))
		var entry := {
			"hex": hex, "city": str(row.get("city", "")), "control": str(row.get("control", "")),
			"capacityT": cap_t, "supplyT": supply_t, "supplySp": supply_t / SP_T,
			"mine": bool(row.get("mine", false)), "shutdown": bool(row.get("shutdown", false)),
			"crimeaPort": is_crimea,
			"supplySource": false, "limited": false, "reLimit": 0.0, "reason": "",
			"sevGate": "n/a",
			"seaScope": "azov-not-wired",
		}
		if not bool(entry["mine"]):
			entry["reason"] = "link:port-owner"
		elif bool(entry["shutdown"]):
			entry["reason"] = "naval:19.0a-zoc"
		elif not is_crimea:
			entry["reason"] = "spec:port-not-source"
		elif side == "axis":
			# 塞港门排在容量档之前：塞港失守时轴心全部 CRM 港口都不可用，与容量无关。
			if sev_held == null:
				sev_held = _sevastopol_held(game)
			entry["sevGate"] = "held" if bool(sev_held) else "lost"
			if not bool(sev_held):
				entry["reason"] = "spec:19.0e-no-sevastopol"
			elif cap_t < MIN_SOURCE_T:
				entry["reason"] = "spec:19.0e-capacity"
			else:
				entry["supplySource"] = true
		elif supply_t <= 0.0:
			entry["reason"] = "spec:19.0e-capacity"
		elif cap_t < MIN_SOURCE_T:
			entry["supplySource"] = true
			entry["limited"] = true
			entry["reLimit"] = supply_t * SOVIET_RE_PER_T
		else:
			entry["supplySource"] = true
		out.append(entry)
	return out


## 只读：能作补给源的港口格（按格号排序），供 `supply_network.gd` 的 `sources` 直接消费。
static func supply_source_hexes(game: Dictionary, side: String, facts: Dictionary = {}) -> Array:
	var out: Array = []
	for raw: Variant in supply_source_rows(game, side, facts):
		if bool((raw as Dictionary).get("supplySource", false)):
			out.append(str((raw as Dictionary).get("hex", "")))
	out.sort()
	return out
