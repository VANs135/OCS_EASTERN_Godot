extends RefCounted

## L3（联动层）：正式合并初设的共享动作链 —— 普通地面移动子链。
## 条款：§3.1/§4.5/§4.5b/§4.8c-A/§5.7/§5.8a/§6.1d/§6.2/§12.5/§13.3h。
##
## 本文件只做四件事，规则判定全部转交通规（`scripts/rules/series/`）与已注入的表：
##   1. 把合并封版盘面装成通规 `ground_movement.gd::plan` 要的 board
##      （`inPlay`/`settlement`/`cost`/`neighbors`）；取费走 `rules/merged_tec.gd`
##      （表值仍由会话层注入的 `mergedTec` 提供，按印面归属取表），天气按格所属地图组取；
##   2. 把合并单位按两套印面方言归一成通规盘面字段（`scripts/data/counter_movement.gd`
##      的 VASSAL 方言 + 第三冬的平字段方言），只补通规字段，不改印值；
##   3. 接 `actions/ground_move_actions.gd::plan_move` 并把 patch 写回合并状态
##      （`units[].hex` / `groundActivity` / `groundMoves` / `hexControl` / `airBases` / `historyLog`）；
##   4. 移动阶段末交回合机（`merged_campaign.gd::end_phase`）：既有超堆叠先收集、推进成功才记日志，
##      §4.8a 的消灭窗口由 `runtime/merged_overstack.gd` 提供（本文件只转发，不代玩家选择）。
##
## 尚未接线、按拒绝码显式挡住的部分（不在本链里猜规则）：
##   `link:move-strategic`  战略模式（§5.8a 的入口 ZOC 之外还要 12.6e 的追溯补给落点，合并层补给网未建）；
##   `link:unit-mobility`   印面无机动类型（第三冬 4 个 combat 件、TFB/CRM 印刷白码缺色）；
##   `link:move-fuel`       机械/履带战斗单位未供油（§12.5）；供油动作走 `runtime/merged_fuel.gd`
##                          （`fuel-unit` 单枚 1T 直接拖取；`fuel-headquarters` + `fuel-headquarters-deliver`
##                          为 12.5c-B 司令部批量油与投送），12.5c-A 的编队油与 12.6 追溯网未接。

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundMove := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Activity := preload("res://scripts/rules/series/ground_activity.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const Counter := preload("res://scripts/data/counter_movement.gd")
const MergedTec := preload("res://works/linked-campaigns/rules/merged_tec.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedOverstack := preload("res://works/linked-campaigns/runtime/merged_overstack.gd")
const MergedFuel := preload("res://works/linked-campaigns/runtime/merged_fuel.gd")
const MergedBarrage := preload("res://works/linked-campaigns/runtime/merged_barrage.gd")
const MergedPorts := preload("res://works/linked-campaigns/rules/merged_ports.gd")
const MergedPortOps := preload("res://works/linked-campaigns/runtime/merged_port_ops.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const MOVE_ACTIONS := ["move-ground", "ground-move"]
const OVERSTACK_ACTIONS := ["resolve-overstack", "overstack-resolve"]
const FUEL_ACTIONS := ["fuel-unit", "fuel"]
const PORT_ACTIONS := ["port-work", "port-repair", "port-reduce"]
const BARRAGE_PREVIEW := "barrage-preview"
const BARRAGE_FIRE := "barrage-fire"
# §10.0a 目标方选损窗：`barrage-losses` 只读列候选，`barrage-resolve` 提交分配（转 L1 `allocate_losses`）。
const BARRAGE_LOSSES := "barrage-losses"
const BARRAGE_RESOLVE := "barrage-resolve"
const CITY_LEVELS := ["Village", "Minor City", "Major City"]


## 合并状态 → 通规盘面。`board` 取 `game.board`（`prepare` 装配的封版拓扑），
## 取费按「进入格」所属作品的表与地图组天气；`settlement` 只认图库的聚落级（§13.3h）。
static func board(game: Dictionary) -> Dictionary:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var neighbors: Dictionary = raw.get("neighbors", {}) if raw.get("neighbors") is Dictionary else {}
	# 表只归一一次：一次可达搜索会对同一批格边调用 step_cost 成千上万次。
	var tables: Dictionary = MergedTec.charts(
		game.get("mergedTec", {}) if game.get("mergedTec") is Dictionary else {})
	return {
		"neighbors": neighbors,
		"inPlay": func(hex: String) -> bool: return _on_map(hexes, hex),
		"settlement": func(hex: String) -> bool: return _settlement_hex(hexes, hex),
		"cost": func(_state: Dictionary, unit: Dictionary, from: String, to: String) -> Variant:
			return _cost(game, tables, raw, hexes, unit, from, to),
		"arena": raw,
	}


## L1 步行判据专用的盘面形状：`hedgehog_actions.gd::walking_distance` 读 `board.cost(from,to,mobility)`
## （三参）、`board.area`（字典 has）与 `board.distance`——而本层 `board()` 的 `cost` 是
## `(state, unit, from, to)` 四参（L1 地面移动用）。这里只换形状：取费仍走 `step_cost`
## （印面归属 + 地图组天气），不另写一份费用逻辑。
static func walk_board(game: Dictionary) -> Dictionary:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var plain := board(game)
	return {
		"neighbors": plain.get("neighbors", {}),
		"area": hexes,
		"distance": func(a: String, b: String) -> int: return HexGrid.distance(a, b),
		"cost": func(from: String, to: String, mobility: String) -> Variant:
			return _walk_cost(game, from, to, mobility),
	}


static func _walk_cost(game: Dictionary, from: String, to: String, mobility: String) -> Variant:
	return step_cost(game, {"mobility": mobility, "moveMode": mobility != "leg"}, from, to)


## 邻接表直取（封版库已装好 `game.board.neighbors`）：只要邻接、不要 cost 闭包时用它，
## 免得为了 ZOC 事实重建一份盘面。
static func _board_neighbors(game: Dictionary) -> Dictionary:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	return raw.get("neighbors", {}) if raw.get("neighbors") is Dictionary else {}


## 单步取费（一次成型，供用例/调试直调）：进入 `to` 用**该格**印面归属的行表
## （`merged_tec.gd::work_of`），天气取该格所属地图组的当前地面天气（三组天气独立）。
static func step_cost(game: Dictionary, unit: Dictionary, from: String, to: String) -> Variant:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var tables: Dictionary = MergedTec.charts(
		game.get("mergedTec", {}) if game.get("mergedTec") is Dictionary else {})
	return _cost(game, tables, raw, hexes, unit, from, to)


static func _cost(game: Dictionary, tables: Dictionary, raw: Dictionary, hexes: Dictionary,
		unit: Dictionary, from: String, to: String) -> Variant:
	var mobility := UnitModel.normalize_mobility(unit.get("mobility", ""))
	if not (UnitModel.MOBILITIES as Array).has(mobility):
		return null
	var cell: Variant = hexes.get(to, null)
	if not cell is Dictionary:
		return null
	var work := MergedTec.work_of(cell)
	if work == "":
		return null
	return MergedTec.step_cost(raw, tables, from, to, mobility, _ground_weather(game, work), {})


static func _ground_weather(game: Dictionary, group: String) -> String:
	var rows: Variant = game.get("weatherByGroup", {})
	if not rows is Dictionary:
		return "dry"
	var row: Variant = (rows as Dictionary).get(group, {})
	if not row is Dictionary:
		return "dry"
	var ground := str((row as Dictionary).get("ground", ""))
	return ground if ground in ["dry", "mud", "freeze", "ice"] else "dry"


## 印面字段可能是数字、数字串或缺省 null（第三冬的 HQ/空军件就有 null），统一成浮点。
static func _num(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return float(value)
	return 0.0


static func _on_map(hexes: Dictionary, hex: String) -> bool:
	var cell: Variant = hexes.get(hex, null)
	return cell is Dictionary and bool((cell as Dictionary).get("on_map", false))


## §13.3h：聚落格（村/小城/大城）进格换手；图库没有聚落级字段的格不算。
static func _settlement_hex(hexes: Dictionary, hex: String) -> bool:
	var cell: Variant = hexes.get(hex, null)
	if not cell is Dictionary or not bool((cell as Dictionary).get("on_map", false)):
		return false
	return CITY_LEVELS.has(str((cell as Dictionary).get("city_level", "")))


## 合并单位 → 通规盘面单位。印面两套方言：
##   `stats.front/back`（TFB 与克里米亚的 VASSAL 印面）→ 走 `counter_movement.gd::ground`，
##     机动类型由 MA 底色（白/黑/红/黄）折算，MA 取当前面；合并快照丢了底色，
##     由会话层注入的 `mergedUnitColors`（按 `stats.id` 索引）补回，补不回就让 `mobility` 留空；
##   平字段（第三冬的生成方言：`attack/move/mobility/allowance`）→ 直接落同名字段。
static func unit_view(piece: Dictionary, definition: Dictionary = {},
		colors: Dictionary = {}) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	var stats: Variant = definition.get("stats", piece.get("stats", {}))
	# 视图是只读契约（`state_view` 本身不回灌）：`openingUnitDefinitions[*].stats` 与
	# `openingData` 里的同一批 stats 是共享引用，而 `openingData` 会随存档落盘
	# （`merged_save.gd::SKIP_KEYS` 只剔 `openingUnitDefinitions`），所以补 `ma_color` 必须在副本上做。
	# 直接写共享字典会把注入色写进存档（实测 1293 面、+56 KB），并把 `mergedUnitColors`
	# 变成「先到先得」——注入表日后修正色值也不再生效。
	var profile: Dictionary = (stats as Dictionary).duplicate(true) if stats is Dictionary else {}
	if not unit.get("stats") is Dictionary:
		unit["stats"] = profile
	if profile.has("front") or profile.has("back"):
		var def_id := str(profile.get("id", ""))
		var colored: Variant = colors.get(def_id, null)
		if colored is Dictionary:
			for face_name: String in ["front", "back"]:
				var face: Variant = profile.get(face_name, null)
				if not face is Dictionary or str((face as Dictionary).get("ma_color", "")) != "":
					continue
				var color := str((colored as Dictionary).get(face_name, ""))
				if color != "":
					(face as Dictionary)["ma_color"] = color
		var merged := Counter.ground(unit, profile)
		unit = merged
		unit["mobility"] = str(unit.get("mobility", ""))
	else:
		unit["combat"] = bool(unit.get("combat", false))
		unit["attackCapable"] = _num(profile.get("attack", 0)) > 0.0 and bool(unit.get("combat", false))
		unit["mode"] = str(unit.get("mode", "combat"))
		unit["moveMode"] = unit.get("mode") == "move"
		unit["mobility"] = str(profile.get("mobility", ""))
		unit["allowance"] = _num(profile.get("allowance", 0.0))
		var printed := _num(unit.get("re", profile.get("RE", 0.0)))
		if printed <= 0.0:
			printed = _num(unit.get("printedRe", 1.0))
		unit["printedRe"] = printed
	unit["id"] = str(unit.get("id", ""))
	unit["name"] = str(definition.get("name", unit.get("name", "")))
	unit["side"] = str(unit.get("side", ""))
	unit["hex"] = str(unit.get("hex", ""))
	unit["kind"] = str(unit.get("kind", "ground"))
	unit["movementSupported"] = unit.get("movementSupported", true)
	# §12.5c-A：编队归属是印面事实，`Counter.ground` 归一后仍按 piece 原值带回（不用 ref 前缀猜）。
	unit["formationLabel"] = str(piece.get("formationLabel", unit.get("formationLabel", "")))
	# §13.1b / §12.5c-B：司令部的投送距离是印刷值（战斗面 `dropRange`、移动面 `moveDropRange`）。
	# 这里只把印面事实归一成通规形状 `headquarters.throwRange/mobility`，判定仍归 L1 `hq.gd`/`fuel.gd`。
	# 司令部与该作印值同口径，不能只看 `kind`：合并件里第三冬写 `kind`，TFB/克里米亚只带 `combatCategory=="hq"`。
	var is_hq := str(profile.get("kind", "")) == "hq" or str(profile.get("combatCategory", "")) == "hq"
	if is_hq and str(profile.get("kind", "")) != "air-army-hq" and str(profile.get("kind", "")) != "luftflotte-hq":
		var throw_v: Variant = _drop_range(profile, str(unit.get("mode", "combat")))
		if throw_v != null:
			var kessel := str(profile.get("hqKind", "")) == "kessel"
			unit["headquarters"] = {"throwRange": float(throw_v),
				"mobility": "leg" if kessel else "wheel", "kessel": kessel}
	return unit


## 印面投送距离按当前面取：移动面优先 `moveDropRange`，战斗面优先 `dropRange`；
## 该面缺值时回落到另一面（只有一面有印值的司令部照样能投），两面都缺返回 null。
static func _drop_range(profile: Dictionary, mode: String) -> Variant:
	var combat_v: Variant = profile.get("dropRange")
	var move_v: Variant = profile.get("moveDropRange")
	var first: Variant = move_v if mode == "move" else combat_v
	var second: Variant = combat_v if mode == "move" else move_v
	if first is float or first is int:
		return float(first)
	if second is float or second is int:
		return float(second)
	return null


## 通规盘面状态视图（只读快照）：单位归一、`kind=playing`、游标原样、补给点/空军基地转通规形状。
## 写回只认 `apply_patch` 的字段，视图本身不回灌。
static func state_view(game: Dictionary, side: String) -> Dictionary:
	var units := {}
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) \
		if game.get("openingUnitDefinitions") is Dictionary else {}
	var colors: Dictionary = game.get("mergedUnitColors", {}) \
		if game.get("mergedUnitColors") is Dictionary else {}
	for raw_id: Variant in (game.get("units", {}) if game.get("units") is Dictionary else {}).keys():
		var piece: Variant = (game.get("units") as Dictionary)[raw_id]
		if not piece is Dictionary:
			continue
		var definition: Variant = defs.get(str((piece as Dictionary).get("definitionId", "")), {})
		var unit := unit_view(piece, definition if definition is Dictionary else {}, colors)
		unit["id"] = str(raw_id)
		units[str(raw_id)] = unit
	var view := {
		"kind": "over" if bool(game.get("over", false)) else "playing",
		"side": side,
		"turn": int(game.get("turn", 1)),
		"date": str(game.get("date", "")),
		"cursor": (game.get("cursor", {}) as Dictionary).duplicate(true) \
			if game.get("cursor") is Dictionary else {},
		"units": units,
		"dumps": game.get("dumps", {}) if game.get("dumps") is Dictionary else {},
		"airBases": _airbase_rows(game, side),
		"openingAirbases": _opening_airbases(game),
		"groundMoves": (game.get("groundMoves", []) as Array).duplicate(true) \
			if game.get("groundMoves") is Array else [],
		"movementFreeFuel": bool(game.get("movementFreeFuel", false)),
		# §12.5c-B：司令部批量油台账（`{side, id, used?}`），付款枚举与投送待选都读它。
		"headquartersFuel": (game.get("headquartersFuel", []) as Array).duplicate(true) \
			if game.get("headquartersFuel") is Array else [],
		# §12.5c-A：编队油台账（`{side, formation, recipients, source|headquartersId}`）。
		"formationFuel": (game.get("formationFuel", []) as Array).duplicate(true) \
			if game.get("formationFuel") is Array else [],
		# §10.0a/§10.1b：本阶段已轰炸格（共享 UI 据此置灰炮兵与目标格，口径由 L1 `hex_key` 反解）。
		"barraged": MergedBarrage.barraged_hexes(game),
		# §10.0：环形工事台账 `hex → level`（来自盘面 `Hedgehog N` 标记），偏移表与界面提示共读。
		"hedgehogs": (game.get("hedgehogs", {}) as Dictionary).duplicate(true) \
			if game.get("hedgehogs") is Dictionary else {},
		# §19.0a：港口台账（印值、命中、折档后容量、年代档），炮击台账与将来的海运/装卸/补给源共读。
		# `side` + ZOC 事实带出「谁控制、谁能用」（本方控制 / 敌方 ZOC / 抵消 / 海运与补给两条容量）。
		"ports": MergedPorts.ports_of(game, side, MergedPorts.zoc_facts(
			units, side, _board_neighbors(game))),
		# §19.0c/d：港口作业台账（本回合已降容/已修理），按钮置灰与 L1「每港每回合一次」同源。
		"portOps": (game.get(MergedPorts.OPS_KEY, {}) as Dictionary).duplicate(true) \
			if game.get(MergedPorts.OPS_KEY) is Dictionary else {},
	}
	if game.get("pending") is Dictionary and not (game.get("pending") as Dictionary).is_empty():
		# 须玩家作答的结算（`barrage-losses` 等）：窗口据此开目标方分配，不让阶段硬过。
		view["pending"] = (game.get("pending") as Dictionary).duplicate(true)
	if game.get("groundActivity") is Dictionary:
		view["groundActivity"] = (game.get("groundActivity") as Dictionary).duplicate(true)
	if game.get("barrageHistory") is Array:
		view["barrageHistory"] = (game.get("barrageHistory") as Array).duplicate(true)
	if game.get("airHistory") is Array:
		view["airHistory"] = (game.get("airHistory") as Array).duplicate(true)
	return view


## 通规移动判据只从 `state.openingAirbases` 建「敌方基地格」初表，`state.airBases` 数组
## 仅更新初表里已存在的键（`ground_movement.gd:68–83`）；合并层基地归属是可变索引，
## 这里按**当前**归属整表补进去，空归属（无主）不阻挡，交给 L1 统一判。
static func _opening_airbases(game: Dictionary) -> Dictionary:
	var rows: Dictionary = {}
	var bases: Variant = game.get("airBases", {})
	if not bases is Dictionary:
		return rows
	for raw_hex: Variant in (bases as Dictionary).keys():
		var row: Variant = (bases as Dictionary)[raw_hex]
		if not row is Dictionary:
			continue
		var owner := str((row as Dictionary).get("side", ""))
		if owner == "":
			continue
		rows[str(raw_hex)] = {"side": owner}
	return rows


## 合并层空军基地是 `hex → {side, level}` 索引（由盘面 “Airbase Strength N” 标记装配）；
## 通规移动判据按数组逐条读，这里只换形状，不改归属。
static func _airbase_rows(game: Dictionary, side: String) -> Array:
	var rows: Array = []
	var bases: Variant = game.get("airBases", {})
	if not bases is Dictionary:
		return rows
	for raw_hex: Variant in (bases as Dictionary).keys():
		var row: Variant = (bases as Dictionary)[raw_hex]
		if not row is Dictionary:
			continue
		var owner := str((row as Dictionary).get("side", ""))
		if owner == "":
			owner = side
		rows.append({"hex": str(raw_hex), "side": owner,
			"level": maxi(1, int((row as Dictionary).get("level", 1)))})
	return rows


## 规划一次普通地面移动（只读）：返回 `{ok, value: {from, paths, costs, blockedReason}}`，
## 供共享 UI 画可达格（与提交走同一套 L1 判据）。
static func plan_movement(game: Dictionary, side: String, unit_id: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var view := state_view(game, side)
	var unit: Dictionary = (view.units as Dictionary).get(unit_id, {})
	if Modes.is_strategic(unit):
		return Result.failure("link:move-strategic", "合并层补给网未建，战略模式移动暂不接受")
	var reach := Movement.plan(view, side, unit_id, board(game), str(view.cursor.get("phase", "")))
	if not reach.ok:
		return reach
	if Fuel.needs_fuel(unit, side, view) and not bool(view.get("movementFreeFuel", false)):
		return Result.failure("link:move-fuel", "该机动单位须先供油（§12.5）")
	return reach


## 提交一次普通地面移动：先拦本层未接项，再走 L1 `ground_move_actions.gd::plan_move`，
## 成功后把 patch 写回合并状态（失败不改写任何状态）。
static func apply_move(game: Dictionary, side: String, action: Dictionary) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var cursor: Dictionary = game.get("cursor", {}) if game.get("cursor") is Dictionary else {}
	var actor := MergedCampaign.phase_actor(game)
	if actor == "" or actor != side:
		return Result.failure("link:action-actor", "当前阶段须由 %s 行动" % (actor if actor != "" else "行动方"))
	var unit_id := str(action.get("unitId", action.get("unit_id", "")))
	if unit_id == "":
		return Result.failure("link:action-unit", "请选择要移动的算子")
	var target := str(action.get("target", action.get("hex", "")))
	if target == "":
		return Result.failure("link:action-target", "请选择目标格")
	var view := state_view(game, side)
	var units: Dictionary = view.units
	if not units.has(unit_id):
		return Result.failure("link:action-unit", "合并盘面上没有该算子：%s" % unit_id)
	var unit: Dictionary = units[unit_id]
	if str(unit.get("hex", "")) == "":
		return Result.failure("link:action-unit", "该算子不在盘面格上")
	var mobility := UnitModel.normalize_mobility(unit.get("mobility", ""))
	if not (UnitModel.MOBILITIES as Array).has(mobility):
		return Result.failure("link:unit-mobility", "该算子印面缺机动类型，无法判定移动取费")
	if Modes.is_strategic(unit):
		return Result.failure("link:move-strategic", "合并层补给网未建，战略模式移动暂不接受")
	if Fuel.needs_fuel(unit, side, view) and not bool(view.get("movementFreeFuel", false)):
		return Result.failure("link:move-fuel", "该机动单位须先供油（§12.5）")
	var phase := str(cursor.get("phase", ""))
	if phase != Phase.MOVEMENT:
		return Result.failure("link:move-phase", "普通地面移动只在移动阶段")
	var over := stacking_refusal(view, side, unit_id, target)
	if not over.ok:
		return over
	var planned := GroundMove.plan_move(view, side, unit_id, target, board(game), phase)
	if not planned.ok:
		return planned
	var value: Dictionary = planned.value
	var patch: Dictionary = value.get("patch", {}) if value.get("patch") is Dictionary else {}
	_write_back(game, side, unit_id, value, patch)
	return Result.success({"unitId": unit_id, "target": target,
		"path": (value.get("path", []) as Array).duplicate(), "cost": float(value.get("cost", 0.0)),
		"state": game})


static func _write_back(game: Dictionary, side: String, unit_id: String, value: Dictionary,
		patch: Dictionary) -> void:
	var target := str(value.get("target", ""))
	var path: Array = value.get("path", []) if value.get("path") is Array else []
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	if units.has(unit_id) and units[unit_id] is Dictionary:
		var piece: Dictionary = units[unit_id]
		piece["hex"] = target
		piece["status"] = "on-map"
		piece.erase("rvgkBox")
	var sets: Dictionary = patch.get("stateSets", {}) if patch.get("stateSets") is Dictionary else {}
	if sets.get("groundActivity") is Dictionary:
		game["groundActivity"] = (sets.get("groundActivity") as Dictionary).duplicate(true)
	if sets.get("groundMoves") is Array:
		game["groundMoves"] = (sets.get("groundMoves") as Array).duplicate(true)
	if sets.get("control") is Dictionary:
		var control: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
		for raw_hex: Variant in (sets.get("control") as Dictionary).keys():
			var changed: Variant = (sets.get("control") as Dictionary)[raw_hex]
			if str(changed) == side:
				control[str(raw_hex)] = side
		game["hexControl"] = control
	if sets.get("airBases") is Array:
		var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
		for raw_base: Variant in (sets.get("airBases") as Array):
			if not raw_base is Dictionary:
				continue
			var row: Dictionary = raw_base
			var hex := str(row.get("hex", ""))
			if hex == "" or not bases.has(hex) or not bases[hex] is Dictionary:
				continue
			if str((bases[hex] as Dictionary).get("side", "")) != str(row.get("side", "")):
				(bases[hex] as Dictionary)["side"] = str(row.get("side", ""))
		game["airBases"] = bases
	_log(game, "move", {"side": side, "unitId": unit_id, "target": target,
		"cost": float(value.get("cost", 0.0)), "path": path.duplicate()})


## §4.8a：移动不得把本方战斗单位堆到目标格上限之上（RE 口径与上限都取通规 `stacking.gd`）。
## 只拦「这一步造成的超堆叠」：初设里本来就超限的格由 `overstacked` 单独报出，
## 本子链不改写初设数据，也不替玩家决定消灭哪枚算子（超堆叠消灭窗属后续批次）。
static func stacking_refusal(view: Dictionary, side: String, unit_id: String, target: String) -> Dictionary:
	var unit: Dictionary = (view.units as Dictionary).get(unit_id, {})
	if not bool(unit.get("combat", false)):
		return Result.success({})
	var limit := Stacking.limit()
	var total := Stacking.unit_re(unit)
	for raw_id: Variant in (view.units as Dictionary).keys():
		if str(raw_id) == unit_id:
			continue
		var other: Dictionary = (view.units as Dictionary)[raw_id]
		if str(other.get("side", "")) != side or not bool(other.get("combat", false)):
			continue
		if str(other.get("hex", "")) != target:
			continue
		total += Stacking.unit_re(other)
	if total > float(limit):
		return Result.failure("link:move-stacking",
			"目标格 %s 堆叠将达 %s RE，超过上限 %d RE" % [target, _re_label(total), limit])
	return Result.success({})


## 本方可动名单之外，还供共享 UI 报初设/盘面既有的超堆叠格（只读，不改状态）。
## `view` 可选：调用方已建好归一视图时直接复用，省一次 `state_view`。
static func overstacked(game: Dictionary, side: String, view: Dictionary = {}) -> Array:
	var pool: Dictionary = view if not view.is_empty() else state_view(game, side)
	return Stacking.overstacked_hexes(pool, side)


static func _re_label(re_value: float) -> String:
	return str(int(re_value)) if re_value == floorf(re_value) else str(re_value)


## 阶段收口：§4.8a 段/阶段末超堆叠闸门在 `merged_campaign.gd::_advance_phase` 内（本层与
## `end_player_turn` 共用同一条判据，见 `overstack_gate`），这里只把「移动阶段末盘面既有的超堆叠」
## 记进日志与返回体（初设数据问题的可见化，含被基线宽免的初设格）。
## 日志只在推进成功后写：`end_phase` 的拒绝路径（非行动方 / 游标 / 天气回调 / 堆叠闸门）不改状态，
## 提前落日志会在 `historyLog` 里留下一条永远不会兑现的超堆叠事件。
static func complete_phase(game: Dictionary, side: String,
		next_weather: Callable = Callable()) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	# §10.0a 的挂起结算（`pending.kind == "barrage-losses"`）未作答前不得推进阶段：
	# 否则步损永不落地，窗口也再没机会打开。
	var waiting: Variant = game.get("pending", {})
	if waiting is Dictionary and not (waiting as Dictionary).is_empty():
		return Result.failure("link:pending",
			"先完成待作答结算（%s）" % str((waiting as Dictionary).get("kind", "")))
	var cursor: Dictionary = game.get("cursor", {}) if game.get("cursor") is Dictionary else {}
	var phase_name := str(cursor.get("phase", ""))
	# 视图只在该阶段真要判堆叠时建：移动阶段末（记日志）或非增援阶段（闸门要归一 RE）。
	# 增援阶段既不记日志也不查堆叠，省一次 `state_view`。
	var view: Dictionary = {}
	if phase_name == Phase.MOVEMENT \
			or (phase_name != Phase.REINFORCEMENT and MergedCampaign.phase_actor(game) == side):
		view = state_view(game, side)
	var overstack: Array = []
	if phase_name == Phase.MOVEMENT:
		var rows := overstacked(game, side, view)
		for raw: Variant in rows:
			if raw is Dictionary:
				overstack.append({"hex": str((raw as Dictionary).get("hex", "")),
					"re": float((raw as Dictionary).get("re", 0.0))})
	var view_units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	var advanced := MergedCampaign.end_phase(game, side, next_weather, view_units)
	if advanced.ok and advanced.value is Dictionary:
		# §12.5c(A–B)：批量油（这里只有司令部批量油）持续到本方清理阶段末；行动方走完清理阶段
		# 才收回标记，下一回合重新买。带阶段戳的单枚油由 `fuel.gd::has_phase_fuel` 自动失效。
		if phase_name == Phase.CLEANUP:
			MergedFuel.release_bulk_fuel(game, side)
		if not overstack.is_empty():
			_log(game, "overstack", {"side": side, "hexes": overstack.duplicate(true)})
		(advanced.value as Dictionary)["overstack"] = overstack
	return advanced


## 共享动作入口：只接本子链，其余动作按拒绝码显式回绝（不静默落到别的窗口）。
static func apply_action(game: Dictionary, side: String, action: Dictionary,
		next_weather: Callable = Callable()) -> Dictionary:
	var kind := str(action.get("type", ""))
	if MOVE_ACTIONS.has(kind):
		return apply_move(game, side, action)
	if kind == "complete-phase":
		return complete_phase(game, side, next_weather)
	if OVERSTACK_ACTIONS.has(kind):
		return resolve_overstack(game, side, str(action.get("hex", "")),
			action.get("unitIds", []) if action.get("unitIds") is Array else [])
	if kind == MergedFuel.HQ_BUY:
		return MergedFuel.apply_hq_buy(game, state_view(game, side), side, action)
	if kind == MergedFuel.HQ_DELIVER:
		return MergedFuel.apply_hq_deliver(game, state_view(game, side), side, action)
	if kind == MergedFuel.FORMATION_BUY:
		return MergedFuel.apply_formation_buy(game, state_view(game, side), side, action)
	if FUEL_ACTIONS.has(kind):
		return MergedFuel.apply(game, state_view(game, side), side, action)
	if kind == BARRAGE_PREVIEW:
		return MergedBarrage.preview(game, state_view(game, side), side, action)
	if kind == BARRAGE_FIRE:
		return MergedBarrage.fire(game, state_view(game, side), side, action)
	if kind == BARRAGE_LOSSES:
		return MergedBarrage.losses_preview(game, state_view(game, side), side)
	if kind == BARRAGE_RESOLVE:
		var raw_alloc: Variant = action.get("allocations", action.get("losses", []))
		return MergedBarrage.losses_resolve(game, state_view(game, side), side,
			raw_alloc if raw_alloc is Array else [])
	if PORT_ACTIONS.has(kind):
		return MergedPortOps.apply(game, state_view(game, side), side, action, walk_board(game))
	return Result.failure("link:action", "合并层尚未接入该动作：%s" % kind)


## §19.0c/d 港口作业候选（只读）：该港此刻可降容/可修理的单位与可付账的补给堆。
## 判据逐单位走 L1 `plan_port_work` 试算，本层不复制规则；点开港口才调，别在整表视图里扫。
static func port_options(game: Dictionary, side: String, hex: String) -> Dictionary:
	return MergedPortOps.options(game, state_view(game, side), side, hex, walk_board(game))


## §12.5c-C 待付款清单（只读）：该单位此刻可支取的补给站与单价（1T）。
static func fuel_pending(game: Dictionary, side: String, unit_id: String) -> Dictionary:
	return MergedFuel.pending(game, state_view(game, side), side, unit_id)


## §4.8a 待裁决清单（只读）：初设既有超堆叠格与移动后新造成的超堆叠格都在这里报出（全量诊断口径），
## 供核对「盘面此刻有多少格超限」。**画消灭窗不要用这个**——它含被基线宽免的初设格；
## 用下面的 `overstack_window`（与阶段闸门同口径）。
static func overstack_pending(game: Dictionary, side: String) -> Array:
	return MergedOverstack.pending(state_view(game, side), side)


## §4.8a 消灭窗候选（只读）：与 `MergedCampaign.overstack_gate` 同一份口径——排除初设基线
## `openingOverstack[side]` 内的格，每格附本方战斗单位明细（按 RE 降序）。
## 与阶段闸门拒绝体里的 `window`/`hexes` 完全同源，两处可以互相替代。
static func overstack_window(game: Dictionary, side: String, view: Dictionary = {}) -> Array:
	var pool: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	if pool.is_empty():
		pool = state_view(game, side).get("units", {})
	var baseline := {}
	var raw_all: Variant = game.get("openingOverstack", {})
	if raw_all is Dictionary and (raw_all as Dictionary).get(side) is Dictionary:
		baseline = (raw_all as Dictionary)[side]
	return MergedOverstack.window({"units": pool}, side, baseline)


## §4.8a 玩家选择消灭：由**拥有方**指定该格要消灭的算子，校验与落盘在 `merged_overstack.gd`。
static func resolve_overstack(game: Dictionary, side: String, hex: String,
		unit_ids: Array) -> Dictionary:
	if hex == "":
		return Result.failure("link:overstack-hex", "未指定超堆叠格")
	return MergedOverstack.resolve(game, state_view(game, side), side, hex, unit_ids)


## 当前阶段该方可动算子名单（只读）：口径与通规 `available` 对齐——对局未结束、本阶段由本方行动、
## 只在移动阶段、算子在盘面、印面有可用机动类型、本阶段还有剩余 MP；**不做逐格可达搜索**
## （合并盘面 1.7 万格，逐算子 BFS 会拖死界面），可达格由点选后的 `plan_movement` 现算。
## 名单同时把「在盘面、有 MP，但本层现有条件还不能动」的件按拒绝码列出来（`ready=false` + `reason`），
## 供共享 UI 直接显示断油/战略/缺机动色三张名单，不在界面层重复推断同一批判据：
##   `link:move-fuel` 须先供油（§12.5；`fuelSources` = 可拖取的补给站数、`hqFuel` = 可投送的司令部数）；
##   `link:move-strategic` 战略模式待补给网；`link:unit-mobility` 印面缺机动类型（快照丢了 MA 底色且注入表也补不回）。
static func movable_units(game: Dictionary, side: String) -> Array:
	if bool(game.get("over", false)):
		return []
	var actor := MergedCampaign.phase_actor(game)
	if actor == "" or actor != side:
		return []
	var view := state_view(game, side)
	var phase := str(view.cursor.get("phase", ""))
	if phase != Phase.MOVEMENT:
		return []
	var spent: Dictionary = Activity.activity(view).spent as Dictionary
	var free_fuel := bool(view.get("movementFreeFuel", false))
	var rows: Array = []
	for raw_id: Variant in (view.units as Dictionary).keys():
		var unit: Dictionary = (view.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		if not bool(unit.get("combat", false)):
			continue
		if float(Activity.allowance(unit, phase)) <= 0.0:
			continue
		if spent.has(str(raw_id)):
			continue
		var mobility := UnitModel.normalize_mobility(unit.get("mobility", ""))
		var reason := ""
		if not (UnitModel.MOBILITIES as Array).has(mobility):
			reason = "link:unit-mobility"
		elif Modes.is_strategic(unit):
			reason = "link:move-strategic"
		elif Fuel.needs_fuel(unit, side, view) and not free_fuel:
			reason = "link:move-fuel"
		rows.append({"unitId": str(raw_id), "hex": str(unit.get("hex", "")),
			"mobility": str(unit.get("mobility", "")), "ready": reason == "", "reason": reason,
			# §12.5c-A：印面编队归属（可空＝独立/无归属，只能走单枚法）。
			"formation": str(unit.get("formationLabel", ""))})
	# 断油件再标一次「本格能否就近取到 SP」（§12.5c-C 直接拖取），共享 UI 直接显示可加油件；
	# 判据仍是同一个 `merged_fuel.gd` 环境，界面层不重复推断。
	var fuel_ids: Array = []
	for raw_row: Variant in rows:
		if str((raw_row as Dictionary).get("reason", "")) == "link:move-fuel":
			fuel_ids.append(str((raw_row as Dictionary).get("unitId", "")))
	if not fuel_ids.is_empty():
		var counts := MergedFuel.source_counts(game, view, side, fuel_ids)
		# §12.5c-B：同一批断油件再标一次「本阶段能接受哪些司令部投送」。
		var hq_counts := MergedFuel.hq_source_counts(game, view, side, fuel_ids)
		for raw_row: Variant in rows:
			if str((raw_row as Dictionary).get("reason", "")) != "link:move-fuel":
				continue
			var row_id := str((raw_row as Dictionary).get("unitId", ""))
			(raw_row as Dictionary)["fuelSources"] = int(counts.get(row_id, 0))
			(raw_row as Dictionary)["hqFuel"] = int(hq_counts.get(row_id, 0))
	return rows


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game["historyLog"] as Array).append({"turn": int(game.get("turn", 1)), "event": event,
		"data": data})
